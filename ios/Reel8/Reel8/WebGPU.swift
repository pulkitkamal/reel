import Metal
import MetalKit
import QuartzCore

/// A small copy of the web app's WebGL helpers (makeProg, target, bind, use, draw), on Metal.
/// The shaders are the web app's own, converted unchanged (GLSL -> SPIR-V -> Metal by glslang and SPIRV-Cross, see port/conv.py),
/// so the frame code in WebFilm.swift can follow the web's develop() line for line.
///
/// Pictures are kept the way WebGL keeps them: row 0 at the bottom. Every pass is drawn upside down (flip -1), so a point at vUv
/// is written where vUv reads it back. Only the last pass (draw(nil)) is drawn the right way up, into the picture shown on screen.
final class WebGPU {
    /// The chip's normal quick maths (3 Dec). Full precision ("safe") made every film frame take ~70 ms of a 55 ms budget,
    /// which starved the screen and made the whole app lag; quick maths takes ~16 ms. Checked on the phone: the finished
    /// picture is at most 1/255 different in 0.04% of values, less than one step of brightness, far under the grain.
    static let quickMaths = true
    struct Uniform { let offset: Int; let count: Int; let stride: Int; let type: String }
    final class Prog {
        let name: String
        let fn: MTLFunction
        var uniforms: [String: Uniform] = [:]
        var samplers: [String] = []
        var units: [String: Int] = [:]        // which texture unit each sampler reads (WebGL's sampler uniform value; 0 if never set)
        var bytes: [UInt8]                     // the program's uniform values: kept from one use to the next, as WebGL keeps them
        var pso: [MTLPixelFormat: MTLRenderPipelineState] = [:]
        var safeFn: MTLFunction?                               // the same shader with full-precision maths (for the check)
        var safePso: [MTLPixelFormat: MTLRenderPipelineState] = [:]
        init(name: String, fn: MTLFunction, size: Int) { self.name = name; self.fn = fn; bytes = [UInt8](repeating: 0, count: (size + 15) / 16 * 16 + 16) }   // Metal rounds a block up to 16 bytes
    }
    final class Target {
        let tex: MTLTexture; let w: Int; let h: Int; let half: Bool
        init(tex: MTLTexture, w: Int, h: Int, half: Bool) { self.tex = tex; self.w = w; self.h = h; self.half = half }
    }
    /// A uniform value, as the web passes it to use(): a number, a list of numbers, or {tex: unit}.
    enum V { case f(Float), v([Float]), tex(Int) }

    let device: MTLDevice
    private let vs: MTLFunction
    private var progs: [String: Prog] = [:]
    /// (13 Dec night, the record-button hang) each picture kept in its last two sizes: the screen draws at three quarters and a
    /// clip at full size, and with one size kept every clip's start and end made all of them again. The newest is first.
    private var T: [String: [Target]] = [:]
    private var units: [Int: MTLTexture] = [:]
    private var samplerFor: [ObjectIdentifier: MTLSamplerState] = [:]
    private let clampS: MTLSamplerState, repeatS: MTLSamplerState, mipS: MTLSamplerState
    var cb: MTLCommandBuffer?
    var screen: MTLTexture?                    // what draw(nil) draws into

    // (12 Dec, heat: Pulkit "yes") a step-by-step chip timer, for measuring only: the chip's own clock at the start and end of
    // every step's drawing, summed by step name and printed every 4 s as the share of each step. Off in normal builds.
    static let stepTimes = true
    private var sampleBuf: MTLCounterSampleBuffer?
    private var sampleNext = 0
    private var pendingSteps: [ObjectIdentifier: [(Int, String)]] = [:]
    private let stepLock = NSLock()
    private var stepMs: [String: Double] = [:], stepN: [String: Int] = [:], stepT0 = CACurrentMediaTime(), stepFrames = 0
    private var tickMs: Double = 0                 // chip clock ticks to milliseconds
    private func setupSteps() {
        guard Self.stepTimes, device.supportsCounterSampling(.atStageBoundary),
              let set = device.counterSets?.first(where: { $0.name == MTLCommonCounterSet.timestamp.rawValue }) else { print("Reel8 steps: not available"); return }
        let d = MTLCounterSampleBufferDescriptor(); d.counterSet = set; d.sampleCount = 1024; d.storageMode = .shared
        sampleBuf = try? device.makeCounterSampleBuffer(descriptor: d)
        let (c0, g0) = device.sampleTimestamps(); usleep(20000); let (c1, g1) = device.sampleTimestamps()
        var tb = mach_timebase_info_data_t(); mach_timebase_info(&tb)
        let cpuNs = Double(c1 - c0) * Double(tb.numer) / Double(tb.denom)
        tickMs = g1 > g0 ? cpuNs / Double(g1 - g0) / 1e6 : 1e-6
    }
    private func noteStep(_ rp: MTLRenderPassDescriptor, _ cb: MTLCommandBuffer, _ name: String) {
        guard let sb = sampleBuf else { return }
        let i = sampleNext; sampleNext = (sampleNext + 2) % 1024
        let a = rp.sampleBufferAttachments[0]!
        a.sampleBuffer = sb
        a.startOfVertexSampleIndex = MTLCounterDontSample; a.endOfVertexSampleIndex = MTLCounterDontSample
        a.startOfFragmentSampleIndex = i; a.endOfFragmentSampleIndex = i + 1
        let key = ObjectIdentifier(cb)
        stepLock.lock(); let first = pendingSteps[key] == nil; pendingSteps[key, default: []].append((i, name)); stepLock.unlock()
        guard first else { return }
        cb.addCompletedHandler { [weak self] _ in
            guard let self, let sb = self.sampleBuf else { return }
            self.stepLock.lock(); defer { self.stepLock.unlock() }
            let list = self.pendingSteps.removeValue(forKey: key) ?? []
            for (j, n) in list {
                guard let d = try? sb.resolveCounterRange(j..<(j + 2)), d.count >= 16 else { continue }
                let t = d.withUnsafeBytes { $0.bindMemory(to: UInt64.self) }
                if t[1] > t[0], t[0] != UInt64.max { self.stepMs[n, default: 0] += Double(t[1] - t[0]) * self.tickMs; self.stepN[n, default: 0] += 1 }
            }
            self.stepFrames += 1
            let now = CACurrentMediaTime()
            if now - self.stepT0 > 4 {
                let el = now - self.stepT0, total = self.stepMs.values.reduce(0, +)
                let top = self.stepMs.sorted { $0.value > $1.value }.prefix(14)
                    .map { String(format: "%@ %.1fms/s (%.0f%%, x%.1f)", $0.key as NSString, $0.value / el, $0.value / max(total, 1e-6) * 100, Double(self.stepN[$0.key] ?? 0) / el) }
                print(String(format: "Reel8 steps: chip %.0f ms of every second on these steps | ", total / el) + top.joined(separator: " | "))
                self.stepMs = [:]; self.stepN = [:]; self.stepT0 = now
            }
        }
    }

    init?(device: MTLDevice, library: MTLLibrary) {
        self.device = device
        guard let v = library.makeFunction(name: "web_vs") else { return nil }
        vs = v
        func sampler(_ a: MTLSamplerAddressMode, mip: Bool) -> MTLSamplerState {
            let d = MTLSamplerDescriptor()
            d.minFilter = .linear; d.magFilter = .linear; d.mipFilter = mip ? .linear : .notMipmapped
            d.sAddressMode = a; d.tAddressMode = a
            return device.makeSamplerState(descriptor: d)!
        }
        clampS = sampler(.clampToEdge, mip: false); repeatS = sampler(.repeat, mip: false); mipS = sampler(.clampToEdge, mip: true)
        // the web's layout of each program's uniforms (port/layout.json, made with the shaders)
        guard let u = Bundle.main.url(forResource: "web_layout", withExtension: "json"), let data = try? Data(contentsOf: u),
              let lay = try? JSONSerialization.jsonObject(with: data) as? [String: [String: Any]] else { return nil }
        let safeOpts = MTLCompileOptions()
        if #available(iOS 18.0, *) { safeOpts.mathMode = .safe } else { safeOpts.fastMathEnabled = false }
        let opts = MTLCompileOptions()
        // speed test (3 Dec): the chip's quick maths instead of full precision
        if WebGPU.quickMaths { if #available(iOS 18.0, *) { opts.mathMode = .fast } else { opts.fastMathEnabled = true } }
        else { if #available(iOS 18.0, *) { opts.mathMode = .safe } else { opts.fastMathEnabled = false } }   // full-precision maths, as WebGL gets
        for (name, L) in lay {
            guard let fnName = L["fn"] as? String, let size = L["size"] as? Int,
                  let su = Bundle.main.url(forResource: "web_" + name, withExtension: "msl"), let src = try? String(contentsOf: su, encoding: .utf8),
                  let lib = try? device.makeLibrary(source: src, options: opts), let fn = lib.makeFunction(name: fnName) else {
                // (11 Dec) say why, so a shader that fails on the phone can be fixed without guessing
                var why = ""
                if let su = Bundle.main.url(forResource: "web_" + name, withExtension: "msl"), let src = try? String(contentsOf: su, encoding: .utf8) {
                    do { _ = try device.makeLibrary(source: src, options: opts) } catch { why = String(describing: error).replacingOccurrences(of: "\n", with: " ").prefix(400).description }
                }
                print("Reel8: web shader \(name) did not load \(why)"); continue
            }
            let p = Prog(name: name, fn: fn, size: size)
            if let sl = try? device.makeLibrary(source: src, options: safeOpts) { p.safeFn = sl.makeFunction(name: fnName) }
            for m in (L["uniforms"] as? [[String: Any]]) ?? [] {
                let n = m["name"] as! String
                p.uniforms[n] = Uniform(offset: m["offset"] as! Int, count: m["array"] as? Int ?? 0, stride: m["stride"] as? Int ?? 0, type: m["type"] as! String)
            }
            p.samplers = (L["samplers"] as? [String]) ?? []
            progs[name] = p
        }
        setupSteps()
    }

    func has(_ name: String) -> Bool { progs[name] != nil }

    /// a picture the shaders read: its wrap and filter go with it, as in WebGL
    enum Kind { case clamp, wrap, mip }
    func register(_ t: MTLTexture, _ k: Kind) { samplerFor[ObjectIdentifier(t)] = k == .wrap ? repeatS : k == .mip ? mipS : clampS }

    /// target(name, w, h, half): a picture to draw into, made again only when its size changes
    /// (14 Dec, the house lenses) a copy of a picture with all its smaller sizes (mip levels), made on the chip this frame:
    /// a lens tap that stands for a whole group of rays reads the picture at that group's own size
    private var mipCopies: [String: MTLTexture] = [:]
    func mipCopy(_ name: String, _ src: Target) -> MTLTexture? {
        guard let cb else { return nil }
        var t = mipCopies[name]
        if t == nil || t!.width != src.tex.width || t!.height != src.tex.height || t!.pixelFormat != src.tex.pixelFormat {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: src.tex.pixelFormat, width: src.tex.width, height: src.tex.height, mipmapped: true)
            d.usage = [.shaderRead, .renderTarget]; d.storageMode = .private
            t = device.makeTexture(descriptor: d); mipCopies[name] = t
            if let t { register(t, .mip) }
        }
        guard let t, let bl = cb.makeBlitCommandEncoder() else { return nil }
        bl.copy(from: src.tex, sourceSlice: 0, sourceLevel: 0, to: t, destinationSlice: 0, destinationLevel: 0, sliceCount: 1, levelCount: 1)
        bl.generateMipmaps(for: t); bl.endEncoding()
        return t
    }
    @discardableResult func target(_ name: String, _ w: Int, _ h: Int, _ half: Bool = false) -> Target {
        var list = T[name] ?? []
        if let i = list.firstIndex(where: { $0.w == w && $0.h == h && $0.half == half }) {
            let t = list.remove(at: i); list.insert(t, at: 0); T[name] = list
            return t
        }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: half ? .rgba16Float : .rgba8Unorm, width: max(1, w), height: max(1, h), mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]; d.storageMode = .private
        // (13 Dec night, audit) out of picture memory: the spare sizes are let go and it is tried again; if even that fails, a
        // one-pixel picture stands in for a frame instead of the app closing
        var made = device.makeTexture(descriptor: d)
        if made == nil { dropSpares(); made = device.makeTexture(descriptor: d) }
        if made == nil { let o = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: d.pixelFormat, width: 1, height: 1, mipmapped: false); o.usage = d.usage; made = device.makeTexture(descriptor: o) }
        guard let tex = made ?? list.first?.tex ?? screen else { fatalError("Reel8: no picture memory at all") }
        let t = Target(tex: tex, w: w, h: h, half: half)
        register(t.tex, .clamp)
        list.insert(t, at: 0)
        // only screen and clip sizes are kept as spares: a full-detail photo's pictures are let go as soon as another size is used
        let bigPx = 3_000_000
        list = list.enumerated().filter { i, o in
            let keep = i == 0 || (o.w * o.h <= bigPx && i < 2)
            if !keep { samplerFor[ObjectIdentifier(o.tex)] = nil }
            return keep
        }.map { $0.element }
        T[name] = list
        return t
    }
    /// every picture's spare size let go (low memory)
    func dropSpares() {
        for (k, list) in T where list.count > 1 { for old in list.dropFirst() { samplerFor[ObjectIdentifier(old.tex)] = nil }; T[k] = [list[0]] }
    }
    func existing(_ name: String) -> Target? { T[name]?.first }

    func bind(_ unit: Int, _ t: MTLTexture?) { units[unit] = t }

    func use(_ name: String, _ vals: [String: V]) -> Prog? {
        guard let p = progs[name] else { return nil }
        for (k, v) in vals {
            if case .tex(let u) = v { if p.samplers.contains(k) { p.units[k] = u }; continue }
            guard let u = p.uniforms[k] else { continue }
            let list: [Float]
            switch v { case .f(let x): list = [x]; case .v(let a): list = a; case .tex: continue }
            p.bytes.withUnsafeMutableBytes { raw in
                if u.count > 0 {                              // an array: each element at its own stride (std140)
                    let per = Self.width(u.type)
                    for i in 0..<u.count {
                        for j in 0..<per where i * per + j < list.count {
                            raw.storeBytes(of: list[i * per + j], toByteOffset: u.offset + i * u.stride + j * 4, as: Float.self)
                        }
                    }
                } else {
                    for j in 0..<min(list.count, Self.width(u.type)) { raw.storeBytes(of: list[j], toByteOffset: u.offset + j * 4, as: Float.self) }
                }
            }
        }
        current = p
        return p
    }
    private var current: Prog?
    private static func width(_ t: String) -> Int { t == "vec4" ? 4 : t == "vec3" ? 3 : t == "vec2" ? 2 : 1 }

    /// draw(t): the last used program, over the whole of t (nil: the screen picture)
    func draw(_ t: Target?) {
        guard let p = current, let cb, let dst = t?.tex ?? screen else { return }
        encode(p, cb, dst, t == nil, safe: false)
        // the check (3 Dec): the same pass again with full-precision maths into a spare picture; both copied out to compare
        if checking, p.safeFn != nil {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: dst.pixelFormat, width: dst.width, height: dst.height, mipmapped: false)
            d.usage = [.renderTarget, .shaderRead]; d.storageMode = .private
            let sd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: dst.pixelFormat, width: dst.width, height: dst.height, mipmapped: false)
            sd.storageMode = .shared
            if let alt = device.makeTexture(descriptor: d), let a = device.makeTexture(descriptor: sd), let b = device.makeTexture(descriptor: sd) {
                encode(p, cb, alt, t == nil, safe: true)
                if let bl = cb.makeBlitCommandEncoder() { bl.copy(from: dst, to: a); bl.copy(from: alt, to: b); bl.endEncoding() }
                checks.append((p.name + (t == nil ? " (final picture)" : ""), a, b))
            }
        }
    }
    /// (12 Dec, heat) a picture set to zero (black, no alpha) in the current frame's work, without drawing anything into it
    func clear(_ t: Target) {
        guard let cb else { return }
        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = t.tex
        rp.colorAttachments[0].loadAction = .clear
        rp.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        rp.colorAttachments[0].storeAction = .store
        cb.makeRenderCommandEncoder(descriptor: rp)?.endEncoding()
    }
    var checking = false
    var checks: [(String, MTLTexture, MTLTexture)] = []

    /// After the chip is done: the biggest difference between quick and full-precision maths, in steps of 1/255 of full brightness.
    static func compare(_ a: MTLTexture, _ b: MTLTexture) -> (maxSteps: Double, share: Double) {
        let w = a.width, h = a.height, r = MTLRegionMake2D(0, 0, w, h)
        var worst = 0.0, differ = 0
        if a.pixelFormat == .rgba16Float {
            var x = [Float16](repeating: 0, count: w * h * 4), y = x
            a.getBytes(&x, bytesPerRow: w * 8, from: r, mipmapLevel: 0); b.getBytes(&y, bytesPerRow: w * 8, from: r, mipmapLevel: 0)
            for i in 0..<x.count where i % 4 != 3 { let d = abs(Double(x[i]) - Double(y[i])) * 255; if d > worst { worst = d }; if d >= 1 { differ += 1 } }
        } else {
            var x = [UInt8](repeating: 0, count: w * h * 4), y = x
            a.getBytes(&x, bytesPerRow: w * 4, from: r, mipmapLevel: 0); b.getBytes(&y, bytesPerRow: w * 4, from: r, mipmapLevel: 0)
            for i in 0..<x.count where i % 4 != 3 { let d = Double(abs(Int(x[i]) - Int(y[i]))); if d > worst { worst = d }; if d >= 1 { differ += 1 } }
        }
        return (worst, Double(differ) / Double(w * h * 3))
    }

    private func encode(_ p: Prog, _ cb: MTLCommandBuffer, _ dst: MTLTexture, _ toScreen: Bool, safe: Bool) {
        let fmt = dst.pixelFormat
        let pso: MTLRenderPipelineState
        if let s = safe ? p.safePso[fmt] : p.pso[fmt] { pso = s } else {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = vs; d.fragmentFunction = safe ? p.safeFn : p.fn
            d.colorAttachments[0].pixelFormat = fmt
            guard let s = try? device.makeRenderPipelineState(descriptor: d) else { return }
            if safe { p.safePso[fmt] = s } else { p.pso[fmt] = s }
            pso = s
        }
        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = dst
        rp.colorAttachments[0].loadAction = .dontCare
        rp.colorAttachments[0].storeAction = .store
        if Self.stepTimes && !safe { noteStep(rp, cb, p.name + "@\(dst.width)") }
        guard let enc = cb.makeRenderCommandEncoder(descriptor: rp) else { return }
        enc.setRenderPipelineState(pso)
        var flip: Float = toScreen ? 1 : -1
        enc.setVertexBytes(&flip, length: 4, index: 0)
        p.bytes.withUnsafeBytes { enc.setFragmentBytes($0.baseAddress!, length: $0.count, index: 0) }
        for (i, s) in p.samplers.enumerated() {
            let tex = units[p.units[s] ?? 0]
            if let tex {
                enc.setFragmentTexture(tex, index: i + 1)
                enc.setFragmentSamplerState(samplerFor[ObjectIdentifier(tex)] ?? clampS, index: i + 1)
            }
        }
        enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        enc.endEncoding()
    }
}
