import AVFoundation
import Foundation

/// The sound of a Super 8 clip (3 Dec), the web app's sound graph (sndGraph) worked sample by sample:
/// "film sound" — the magnetic stripe: a narrow band (90 Hz to 6–7 kHz), pitch that sways (0.6/s) and trembles (6.3/s),
/// a gentle overload and a little hiss; and the camera's own "whirr" — a motor hum and a short tick as the claw pulls
/// each frame down, at the film speed. Made here, not recordings. The microphone's own buffers are changed in place.
final class SoundStripe {
    private let rate: Double
    private let film: Bool, whirr: Bool
    private let fps: Double

    private struct Biquad {
        var b0 = 0.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0, x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0
        /// as the Web Audio BiquadFilterNode: for low and high pass Q is in decibels, for band pass it is plain Q
        init(_ type: String, _ f: Double, _ q: Double, _ rate: Double) {
            let w0 = 2 * Double.pi * f / rate, c = cos(w0), s = sin(w0)
            var a0 = 1.0
            switch type {
            case "lowpass", "highpass":
                let ql = pow(10, q / 20), alpha = s / (2 * ql)
                a0 = 1 + alpha; a1 = -2 * c; a2 = 1 - alpha
                if type == "lowpass" { b0 = (1 - c) / 2; b1 = 1 - c; b2 = (1 - c) / 2 }
                else { b0 = (1 + c) / 2; b1 = -(1 + c); b2 = (1 + c) / 2 }
            default:                                     // bandpass, constant 0 dB peak gain
                let alpha = s / (2 * q)
                a0 = 1 + alpha; a1 = -2 * c; a2 = 1 - alpha
                b0 = alpha; b1 = 0; b2 = -alpha
            }
            b0 /= a0; b1 /= a0; b2 /= a0; a1 /= a0; a2 /= a0
        }
        mutating func run(_ x: Double) -> Double {
            let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
            x2 = x1; x1 = x; y2 = y1; y1 = y
            return y
        }
    }

    private var hp, lp1, lp2, hissF, wF, rF, humF: Biquad
    private var ring: [Double]
    private var w = 0
    private var t = 0.0, tickPhase = 0.0, humPhase = 0.0
    private var seed: UInt32 = 0x9E3779B9
    private let shapeNorm = tanh(1.6)

    init(rate: Double, film: Bool, whirr: Bool, fps: Int) {
        self.rate = rate; self.film = film; self.whirr = whirr; self.fps = Double(fps)
        hp = Biquad("highpass", 90, 0.7, rate); lp1 = Biquad("lowpass", 6000, 0.7, rate); lp2 = Biquad("lowpass", 7000, 0.7, rate)
        hissF = Biquad("bandpass", 3200, 0.5, rate)
        wF = Biquad("bandpass", 1700, 1.2, rate); rF = Biquad("bandpass", 520, 0.8, rate); humF = Biquad("lowpass", 420, 0.7, rate)
        ring = [Double](repeating: 0, count: Int(rate * 0.1) + 4)
    }

    private func noise() -> Double {
        seed = seed &* 1664525 &+ 1013904223
        return Double(seed) / Double(UInt32.max) * 2 - 1
    }

    /// one sample of the microphone in, one sample of the clip's sound out
    private func step(_ x: Double) -> Double {
        var out = x
        if film {
            var y = lp2.run(lp1.run(hp.run(x)))
            ring[w] = y
            let d = (0.02 + 0.0005 * sin(2 * .pi * 0.6 * t) + 0.00005 * sin(2 * .pi * 6.3 * t)) * rate
            var r = Double(w) - d
            while r < 0 { r += Double(ring.count) }
            let i0 = Int(r) % ring.count, i1 = (i0 + 1) % ring.count, fr = r - floor(r)
            y = ring[i0] * (1 - fr) + ring[i1] * fr
            w = (w + 1) % ring.count
            let z = tanh(1.6 * y) / shapeNorm
            out = (z + hissF.run(noise()) * 0.006) * 0.6
        }
        if whirr {
            let n = noise()
            tickPhase += fps / rate; if tickPhase >= 1 { tickPhase -= 1 }
            let saw = tickPhase * 2 - 1                                   // the claw: open for the last seventh of each turn
            let gate = saw > 0.72 ? (saw - 0.72) / 0.28 : 0
            humPhase += fps * 4 / rate; if humPhase >= 1 { humPhase -= 1 }
            let tri = 1 - 4 * abs(humPhase - 0.5)                          // the motor
            out += wF.run(n) * gate * 0.08 + humF.run(tri) * 0.02 + rF.run(n) * 0.01
        }
        t += 1 / rate
        return max(-1, min(1, out))
    }

    /// Changes the sound in a microphone buffer in place (16-bit or float, any number of interleaved channels).
    func process(_ sb: CMSampleBuffer) {
        guard film || whirr, let fd = CMSampleBufferGetFormatDescription(sb),
              let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(fd)?.pointee,
              let bb = CMSampleBufferGetDataBuffer(sb) else { return }
        var len = 0, ptr: UnsafeMutablePointer<Int8>?
        guard CMBlockBufferGetDataPointer(bb, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &len, dataPointerOut: &ptr) == kCMBlockBufferNoErr,
              let p = ptr, CMBlockBufferIsRangeContiguous(bb, atOffset: 0, length: len) else { return }
        let ch = max(1, Int(asbd.mChannelsPerFrame))
        let isFloat = asbd.mFormatFlags & kAudioFormatFlagIsFloat != 0
        if isFloat && asbd.mBitsPerChannel == 32 {
            let s = UnsafeMutableRawPointer(p).assumingMemoryBound(to: Float.self), frames = len / 4 / ch
            for f in 0..<frames { let v = Float(step(Double(s[f * ch]))); for c in 0..<ch { s[f * ch + c] = v } }
        } else if !isFloat && asbd.mBitsPerChannel == 16 {
            let s = UnsafeMutableRawPointer(p).assumingMemoryBound(to: Int16.self), frames = len / 2 / ch
            for f in 0..<frames {
                let v = Int16(max(-32768, min(32767, (step(Double(s[f * ch]) / 32768) * 32767).rounded())))
                for c in 0..<ch { s[f * ch + c] = v }
            }
        }
    }
}
