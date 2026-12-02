import Metal
import MetalPerformanceShaders
import CoreVideo
import CoreMedia
import QuartzCore
import UIKit
import MetalKit

private struct IngestP { var hlg, ev, jx, jy, mirror, srcAspect, dstAspect, hdrWhite: Float }
private struct BrightP { var threshold: Float; var pad0: Float = 0, pad1: Float = 0, pad2: Float = 0 }
private struct FilmP { var contrast, grain, halation, vignette, seed, bw, lutOn, flicker,
                       diffusion, bloom, temp, dust, smudge, leak, leakSide, pad,
                       split, splitLeft, lutOnB, bwB,
                       cyan, magenta, yellow, pad2: Float }
private struct GrainP { var rot: SIMD4<Float>; var offs: SIMD4<Float>; var misc: SIMD4<Float>; var misc2: SIMD4<Float> }
private struct PresentP { var sx, sy: Float; var pad0: Float = 0, pad1: Float = 0 }

/// Turns each camera frame into a film frame, shows it, and hands it to the recorder.
final class FilmRenderer {
    let W = 1080, H = 1440                       // 3:4, upright

    let device: MTLDevice
    private let queue: MTLCommandQueue
    private var cache: CVMetalTextureCache?
    private let ingestPSO, brightPSO, halfPSO, filmPSO: MTLComputePipelineState
    private let presentPSO: MTLRenderPipelineState
    private let lin, bright, glow1, glow2, halfT, softT, out: MTLTexture
    private let blur1, blur2, blur3: MPSImageGaussianBlur
    private var luts: [String: MTLTexture] = [:]
    private let blankLut: MTLTexture
    private let dustTex: MTLTexture, noiseTex: MTLTexture, grainTex: MTLTexture
    private var breath: Float = 0
    private static let rots: [SIMD4<Float>] = [[1,0,0,1],[0,1,-1,0],[-1,0,0,-1],[0,-1,1,0],[-1,0,0,1],[1,0,0,-1],[0,1,1,0],[0,-1,-1,0]]
    private let damage = Damage()

    weak var layer: CAMetalLayer?
    var recorder: Recorder?

    private let lock = NSLock()
    private var _look = Look()
    private var _film = Films.all[0]
    private var photoWanted: ((UIImage?) -> Void)?
    private var _preview: (film: Film, split: Float, left: Bool)?
    /// While choosing a film: the next film shown over part of the picture (split 0...1 across, left = it comes from the left).
    var preview: (film: Film, split: Float, left: Bool)? {
        get { lock.lock(); defer { lock.unlock() }; return _preview }
        set { lock.lock(); _preview = newValue; lock.unlock() }
    }
    var look: Look {
        get { lock.lock(); defer { lock.unlock() }; return _look }
        set { lock.lock(); _look = newValue; lock.unlock() }
    }
    var film: Film {
        get { lock.lock(); defer { lock.unlock() }; return _film }
        set { lock.lock(); _film = newValue; lock.unlock() }
    }
    /// The next frame is also made into a photo.
    func takePhoto(_ done: @escaping (UIImage?) -> Void) { lock.lock(); photoWanted = done; lock.unlock() }

    private var frameNo: Float = 0
    var mirror = false                            // front camera
    private var leakStart: CFTimeInterval = -10
    private var leakRight = true
    /// A light leak washes in now (called as a clip starts).
    func flashLeak() { lock.lock(); leakStart = CACurrentMediaTime(); leakRight.toggle(); lock.unlock() }
    private var wx: Float = 0, wy: Float = 0     // the gate's sway, wandering slowly
    private var wvS: [Float] = [0, 0], wvM: [Float] = [0, 0], wvK: Float = 0
    private func gauss() -> Float {                  // a bell-shaped random number, as the web's wvG
        (Float.random(in: 0..<1) + Float.random(in: 0..<1) + Float.random(in: 0..<1) - 1.5) * 2
    }

    init?() {
        guard let dev = MTLCreateSystemDefaultDevice(), let q = dev.makeCommandQueue(),
              let lib = dev.makeDefaultLibrary() else { return nil }
        device = dev; queue = q
        CVMetalTextureCacheCreate(nil, nil, dev, nil, &cache)
        do {
            ingestPSO = try dev.makeComputePipelineState(function: lib.makeFunction(name: "ingest")!)
            brightPSO = try dev.makeComputePipelineState(function: lib.makeFunction(name: "bright")!)
            halfPSO = try dev.makeComputePipelineState(function: lib.makeFunction(name: "half_")!)
            filmPSO = try dev.makeComputePipelineState(function: lib.makeFunction(name: "film")!)
            let pd = MTLRenderPipelineDescriptor()
            pd.vertexFunction = lib.makeFunction(name: "presentVS")
            pd.fragmentFunction = lib.makeFunction(name: "presentFS")
            pd.colorAttachments[0].pixelFormat = .bgra8Unorm
            presentPSO = try dev.makeRenderPipelineState(descriptor: pd)
        } catch { print("Reel8 shaders:", error); return nil }

        func tex(_ w: Int, _ h: Int, _ f: MTLPixelFormat) -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: w, height: h, mipmapped: false)
            d.usage = [.shaderRead, .shaderWrite]
            d.storageMode = .private
            return dev.makeTexture(descriptor: d)!
        }
        lin = tex(W, H, .rgba16Float)
        bright = tex(W / 2, H / 2, .rgba16Float)
        glow1 = tex(W / 2, H / 2, .rgba16Float)
        glow2 = tex(W / 2, H / 2, .rgba16Float)
        halfT = tex(W / 2, H / 2, .rgba16Float)
        softT = tex(W / 2, H / 2, .rgba16Float)
        out = tex(W, H, .bgra8Unorm)
        blur1 = MPSImageGaussianBlur(device: dev, sigma: 5)
        blur2 = MPSImageGaussianBlur(device: dev, sigma: 22)
        blur3 = MPSImageGaussianBlur(device: dev, sigma: 7)
        blur1.edgeMode = .clamp; blur2.edgeMode = .clamp; blur3.edgeMode = .clamp

        let d3 = MTLTextureDescriptor()
        d3.textureType = .type3D; d3.pixelFormat = .rgba8Unorm
        d3.width = 2; d3.height = 2; d3.depth = 2; d3.usage = .shaderRead
        blankLut = dev.makeTexture(descriptor: d3)!
        // the web app's own dust sheet and noise, as pictures
        let loader = MTKTextureLoader(device: dev)
        func pic(_ n: String, mips: Bool) -> MTLTexture {
            if let u = Bundle.main.url(forResource: n, withExtension: "png"),
               let t = try? loader.newTexture(URL: u, options: [.SRGB: false, .generateMipmaps: mips, .textureUsage: MTLTextureUsage.shaderRead.rawValue]) { return t }
            print("Reel8: missing", n); return FilmRenderer.blankPic(dev)
        }
        dustTex = pic("dust_atlas", mips: true)
        noiseTex = pic("noise_512", mips: false)
        grainTex = pic("grain_1024", mips: false)
        for f in Films.all { if let n = f.lut, let t = loadLut(n) { luts[n] = t } }
    }

    private static func blankPic(_ dev: MTLDevice) -> MTLTexture {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: 2, height: 2, mipmapped: false)
        d.usage = .shaderRead
        return dev.makeTexture(descriptor: d)!
    }

    private func loadLut(_ name: String) -> MTLTexture? {
        let url = Bundle.main.url(forResource: name, withExtension: "bin")
            ?? Bundle.main.url(forResource: name, withExtension: "bin", subdirectory: "LUTs")
        guard let u = url, let data = try? Data(contentsOf: u), data.count == 33 * 33 * 33 * 4 else {
            print("Reel8: no colour table", name); return nil
        }
        let d = MTLTextureDescriptor()
        d.textureType = .type3D; d.pixelFormat = .rgba8Unorm
        d.width = 33; d.height = 33; d.depth = 33; d.usage = .shaderRead
        guard let t = device.makeTexture(descriptor: d) else { return nil }
        data.withUnsafeBytes { raw in
            t.replace(region: MTLRegionMake3D(0, 0, 0, 33, 33, 33), mipmapLevel: 0, slice: 0,
                      withBytes: raw.baseAddress!, bytesPerRow: 33 * 4, bytesPerImage: 33 * 33 * 4)
        }
        return t
    }

    private func dispatch(_ enc: MTLComputeCommandEncoder, _ pso: MTLComputePipelineState, _ w: Int, _ h: Int) {
        enc.setComputePipelineState(pso)
        let tw = pso.threadExecutionWidth, th = max(1, pso.maxTotalThreadsPerThreadgroup / tw)
        enc.dispatchThreads(MTLSize(width: w, height: h, depth: 1), threadsPerThreadgroup: MTLSize(width: tw, height: th, depth: 1))
    }

    private func planeTexture(_ pb: CVPixelBuffer, _ plane: Int, _ fmt: MTLPixelFormat) -> CVMetalTexture? {
        guard let cache else { return nil }
        var ref: CVMetalTexture?
        CVMetalTextureCacheCreateTextureFromImage(nil, cache, pb, nil, fmt,
                                                  CVPixelBufferGetWidthOfPlane(pb, plane),
                                                  CVPixelBufferGetHeightOfPlane(pb, plane), plane, &ref)
        return ref
    }

    /// Called on the camera's queue for every frame.
    func process(_ pb: CVPixelBuffer, time: CMTime, hlg: Bool) {
        let tenBit = CVPixelBufferGetPixelFormatType(pb) == kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
        guard let yRef = planeTexture(pb, 0, tenBit ? .r16Unorm : .r8Unorm),
              let cRef = planeTexture(pb, 1, tenBit ? .rg16Unorm : .rg8Unorm),
              let yT = CVMetalTextureGetTexture(yRef), let cT = CVMetalTextureGetTexture(cRef),
              let cb = queue.makeCommandBuffer() else { return }

        let lk = look, fm = film
        lock.lock(); let photo = photoWanted; photoWanted = nil; lock.unlock()
        let plain = lk.compare
        frameNo += 1

        // the gate's sway, as on the web (weaveStep): a slow drift, a quicker sway, and now and then a kick at a splice
        let wob: Float = plain ? 0 : max(0, 1 + lk.wobble)
        for i in 0..<2 {
            let up: Float = i == 1 ? 1.5 : 1
            wvS[i] = wvS[i] * 0.985 + gauss() * 0.000086 * up
            wvM[i] = wvM[i] * 0.8 + gauss() * 0.00021 * up
        }
        if Float.random(in: 0..<1) < 0.012 { wvK += gauss() * 0.0012 }
        wvK *= 0.6
        let m = Float(min(W, H))
        wx = (wvS[0] + wvM[0] + gauss() * 0.00022) * wob * m / Float(W)
        wy = (wvS[1] + wvM[1] + gauss() * 0.0003 + wvK) * wob * m / Float(H)

        breath += (Float.random(in: 0..<1) - 0.5) * 0.006; breath *= 0.94     // the web's slow flicker drift
        lock.lock(); let ls = leakStart, lr = leakRight; lock.unlock()
        let lt = Float(CACurrentMediaTime() - ls)
        let leak: Float = plain || !lk.leak ? 0 : (lt < 0.25 ? lt / 0.25 : max(0, 1 - (lt - 0.25) / 0.6)) * 0.9

        var ip = IngestP(hlg: hlg && tenBit ? 1 : 0, ev: lk.ev, jx: wx, jy: wy, mirror: mirror ? 1 : 0,
                         srcAspect: Float(yT.width) / Float(yT.height), dstAspect: Float(W) / Float(H),
                         hdrWhite: 0.265)
        var bp = BrightP(threshold: hlg && tenBit ? 0.9 : 0.8)
        let lut = fm.lut.flatMap { luts[$0] }
        var fp = FilmP(contrast: lk.contrast,
                       grain: plain ? 0 : 0.45 * (1 + lk.grain),
                       halation: plain ? 0 : lk.halation,
                       vignette: plain ? 0 : 0.58 * (1 + lk.corners),
                       seed: Float(Int(frameNo) % 997) * 1.618,
                       bw: !plain && fm.bw ? 1 : 0,
                       lutOn: !plain && lut != nil ? 1 : 0,
                       flicker: plain ? 1 : 1 + ((Float.random(in: 0..<1) - 0.5) * 0.03 + breath) * (1 + lk.flicker),
                       diffusion: plain ? 0 : lk.diffusion,
                       bloom: plain ? 0 : 0.2 * (1 + lk.bloom),
                       temp: plain ? 0 : lk.filter,
                       dust: plain ? 0 : 1 + lk.dust,
                       smudge: plain ? 0 : lk.smudge,
                       leak: leak, leakSide: lr ? 1 : 0, pad: hlg && tenBit ? 1 : 0,
                       split: 1, splitLeft: 0, lutOnB: 0, bwB: 0,
                       cyan: plain ? 0 : lk.cyan, magenta: plain ? 0 : lk.magenta, yellow: plain ? 0 : lk.yellow, pad2: 0)
        damage.roll(plain ? 0 : max(0, 1 + lk.dust))
        // the web's grain for this frame: turned or flipped at random, and moved
        let gpx = Float(min(W, H)) / 1080, gAmt = plain ? 0 : fm.grain * max(0, 1 + lk.grain)
        var gp = GrainP(rot: Self.rots[Int.random(in: 0..<8)],
                        offs: SIMD4(Float.random(in: 0..<1), Float.random(in: 0..<1), Float.random(in: 0..<1), Float.random(in: 0..<1)),
                        misc: SIMD4(0.5 * gAmt * 10.64 * gpx / Float(W), 0.5 * gAmt * 10.64 * gpx / Float(H), 0.85 * gpx, gAmt),
                        misc2: SIMD4(0.15, 0.35, 0.0685, 0))
        var dmg = damage.packed
        let pv = plain ? nil : preview
        let lutB = pv.flatMap { $0.film.lut }.flatMap { luts[$0] }
        if let pv {
            fp.split = pv.split; fp.splitLeft = pv.left ? 1 : 0
            fp.lutOnB = lutB != nil ? 1 : 0; fp.bwB = pv.film.bw ? 1 : 0
        }

        if let enc = cb.makeComputeCommandEncoder() {
            enc.setTexture(yT, index: 0); enc.setTexture(cT, index: 1); enc.setTexture(lin, index: 2)
            enc.setBytes(&ip, length: MemoryLayout<IngestP>.stride, index: 0)
            dispatch(enc, ingestPSO, W, H)
            enc.setTexture(lin, index: 0); enc.setTexture(bright, index: 1)
            enc.setBytes(&bp, length: MemoryLayout<BrightP>.stride, index: 0)
            dispatch(enc, brightPSO, W / 2, H / 2)
            enc.setTexture(lin, index: 0); enc.setTexture(halfT, index: 1)
            dispatch(enc, halfPSO, W / 2, H / 2)
            enc.endEncoding()
        }
        blur1.encode(commandBuffer: cb, sourceTexture: bright, destinationTexture: glow1)
        blur2.encode(commandBuffer: cb, sourceTexture: bright, destinationTexture: glow2)
        blur3.encode(commandBuffer: cb, sourceTexture: halfT, destinationTexture: softT)
        if let enc = cb.makeComputeCommandEncoder() {
            enc.setTexture(lin, index: 0); enc.setTexture(glow1, index: 1); enc.setTexture(glow2, index: 2)
            enc.setTexture(lut ?? blankLut, index: 3); enc.setTexture(out, index: 4); enc.setTexture(softT, index: 5); enc.setTexture(lutB ?? blankLut, index: 6); enc.setTexture(dustTex, index: 7); enc.setTexture(noiseTex, index: 8)
            enc.setBytes(&dmg, length: dmg.count * MemoryLayout<Float>.stride, index: 1)
            enc.setTexture(grainTex, index: 9); enc.setBytes(&gp, length: MemoryLayout<GrainP>.stride, index: 2)
            enc.setBytes(&fp, length: MemoryLayout<FilmP>.stride, index: 0)
            dispatch(enc, filmPSO, W, H)
            enc.endEncoding()
        }

        // on the screen
        if let layer, let drawable = layer.nextDrawable() {
            let rp = MTLRenderPassDescriptor()
            rp.colorAttachments[0].texture = drawable.texture
            rp.colorAttachments[0].loadAction = .dontCare
            rp.colorAttachments[0].storeAction = .store
            let ds = layer.drawableSize
            let da = Float(ds.width / max(ds.height, 1)), ta = Float(W) / Float(H)
            var pp = da > ta ? PresentP(sx: 1, sy: ta / da) : PresentP(sx: da / ta, sy: 1)
            if let enc = cb.makeRenderCommandEncoder(descriptor: rp) {
                enc.setRenderPipelineState(presentPSO)
                enc.setVertexBytes(&pp, length: MemoryLayout<PresentP>.stride, index: 0)
                enc.setFragmentTexture(out, index: 0)
                enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                enc.endEncoding()
            }
            cb.present(drawable)
        }

        // into the film being recorded
        var target0: (CVPixelBuffer, CVMetalTexture)?
        if let rec = recorder, rec.isRecording, let target = rec.makeTarget(cache: cache),
           let t = CVMetalTextureGetTexture(target.1), let blit = cb.makeBlitCommandEncoder() {
            blit.copy(from: out, to: t)
            blit.endEncoding()
            target0 = target
        }

        // a photo: a copy the CPU can read
        var snap: MTLTexture?
        if photo != nil {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: W, height: H, mipmapped: false)
            d.storageMode = .shared
            if let t = device.makeTexture(descriptor: d), let blit = cb.makeBlitCommandEncoder() {
                blit.copy(from: out, to: t); blit.endEncoding(); snap = t
            }
        }

        let w = W, h = H, recTarget = target0
        cb.addCompletedHandler { [weak self] _ in
            _ = yRef; _ = cRef                                     // keep the camera frame until the chip is done with it
            if let rt = recTarget { self?.recorder?.appendVideo(rt.0, time: time) }
            if let photo { photo(snap.flatMap { Self.image(from: $0, w, h) }) }
        }
        cb.commit()
    }

    private static func image(from t: MTLTexture, _ w: Int, _ h: Int) -> UIImage? {
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        t.getBytes(&bytes, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        guard let ctx = CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue),
              let cg = ctx.makeImage() else { return nil }
        return UIImage(cgImage: cg)
    }
}
