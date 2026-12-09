import Foundation

/// Dust, hairs and scratches, a line-for-line copy of the web app's rollDamage():
/// which marks land on this frame, and where (new every film frame).
final class Damage {
    // the same arrays the web sends to its film shader
    var dp = [Float](repeating: 0, count: 16)   // light specks and hairs: x, y, turn, size
    var dq = [Float](repeating: 0, count: 16)   // which mark on the dust sheet, how strong
    var sc = [Float](repeating: 0, count: 24)   // scratches: x, y, length, strength
    var sd = [Float](repeating: 0, count: 24)   // dotted or solid, seed, width, light or dark
    var hr = [Float](repeating: 0, count: 4)    // the hair's root and angle
    var hq = [Float](repeating: 0, count: 4)    // the hair's width, strength, phase
    var hp = [Float](repeating: 0, count: 32)   // the hair's shape: sixteen points from the root

    private struct Hair { var on = false; var age = 0, life = 0; var len: Float = 0, w: Float = 0, ph: Float = 0, op: Float = 0
        var c0: Float = 0, c1: Float = 0, c2: Float = 0, cf: Float = 0; var x: Float = 0, y: Float = 0, a: Float = 0, a0: Float = 0 }
    private var hair = Hair()
    /// (9 Dec) a long scratch down the whole frame that stays for a second or more, drifting a little, as on real film
    private struct Run { var on = false; var age = 0, life = 0; var x: Float = 0, drift: Float = 0, str: Float = 0; var light = false, width: Float = 1 }
    private var run = Run()

    private func rr() -> Float { Float.random(in: 0..<1) }

    func roll(_ amount: Float) {
        if !(amount > 0) { hair.on = false }
        let dustOdds: [Float] = [0.7, 0.5, 0.3, 0.2]
        for i in 0..<4 {                         // light hairs and specks: between one and two per frame on Super 8
            let on = rr() < dustOdds[i] * amount, t = rr()
            // (9 Dec, Pulkit: "why do we have same dust everywhere") 64 real marks cut from film-dust footage: 16 fibres, 24
            // clumps, 24 specks. Real Super 8 dust is mostly specks, so: specks half the time, clumps a third, fibres the rest.
            let cell: Float = t < 0.15 ? floor(rr() * 16) : t < 0.5 ? 16 + floor(rr() * 24) : 40 + floor(rr() * 24)
            dp[i * 4] = 0.03 + rr() * 0.94; dp[i * 4 + 1] = 0.03 + rr() * 0.94; dp[i * 4 + 2] = rr() * 6.283; dp[i * 4 + 3] = 0.75 + rr() * 0.6
            // (9 Dec, Pulkit: "there's universally one type of dust and scratch") on projected Super 8 the dirt is mostly on
            // the film, so it shows dark; some is bright. Sizes spread wider too: mostly small, now and then a big one.
            dp[i * 4 + 3] = rr() < 0.85 ? 0.55 + rr() * 0.6 : 1.2 + rr() * 0.6
            let dark = rr() < 0.6
            dq[i * 4] = cell; dq[i * 4 + 1] = on ? (dark ? -1 : 1) * (0.5 + rr() * 0.5) : 0
        }
        // a hair: it flicks into the frame for a moment (a few frames) and is gone, and no two look alike
        if !hair.on && amount > 0 && rr() < 0.0045 * amount {
            var h = Hair(); h.on = true; h.age = 0; h.life = 1 + Int(floor(rr() * rr() * 7))
            h.len = 0.03 + rr() * rr() * 0.24; h.w = 0.0005 + rr() * 0.0024; h.ph = rr() * 6.283; h.op = 0.35 + rr() * 0.55
            let curly = rr() < 0.4
            h.c0 = (rr() - 0.5) * (curly ? 0.35 : 0.08); h.c1 = (rr() - 0.5) * (curly ? 0.9 : 0.35); h.c2 = rr() * (curly ? 0.2 : 0.08); h.cf = 2 + rr() * 10
            if rr() < 0.7 {                      // caught at the gate: poking in from an edge
                let side = Int(floor(rr() * 4)), along = 0.05 + rr() * 0.9, inn = -0.04 + rr() * 0.05
                h.x = side == 0 ? inn : side == 1 ? 1 - inn : along
                h.y = side == 2 ? inn : side == 3 ? 1 - inn : along
                h.a = [0, Float.pi, Float.pi / 2, -Float.pi / 2][side] + (rr() - 0.5) * 1.6
            } else { h.x = 0.08 + rr() * 0.84; h.y = 0.08 + rr() * 0.84; h.a = rr() * 6.283 }
            h.a0 = h.a
            hair = h
        }
        hq[2] = 0
        if hair.on {
            hair.age += 1
            if hair.age > hair.life || !(amount > 0) { hair.on = false }
            else {
                if rr() < 0.04 { hair.a0 += (rr() - 0.5) * 0.5 }
                hair.a = hair.a0 + sin(Float(hair.age) * 0.21 + hair.ph) * 0.05 + (rr() - 0.5) * 0.04
                hr[0] = hair.x + (rr() - 0.5) * 0.0008; hr[1] = hair.y + (rr() - 0.5) * 0.0008; hr[2] = hair.a; hr[3] = hair.len
                var ang = hair.a, px: Float = 0, py: Float = 0
                let sg = hair.len / 15, fl = sin(Float(hair.age) * 0.23 + hair.ph) * 0.035 + (rr() - 0.5) * 0.012
                for k in 0..<16 {
                    hp[k * 2] = px; hp[k * 2 + 1] = py
                    if k < 15 { let t = Float(k) / 15; ang += hair.c0 + hair.c1 * t * t + hair.c2 * sin(t * hair.cf + hair.ph) + fl * t; px += cos(ang) * sg; py += sin(ang) * sg }
                }
                hq[0] = 0; hq[1] = hair.w; hq[2] = hair.op; hq[3] = hair.ph
            }
        }
        // (9 Dec) short ticks are the rare kind now (about one frame in two has one), bright or dark
        let scrOdds: [Float] = [0.35, 0.15, 0.06, 0.03, 0]
        for i in 0..<4 {                         // thin scratches: now and then a short tick
            let on = rr() < scrOdds[i] * amount, t = rr()
            let len = t < 0.6 ? 0.0065 + rr() * 0.0125 : t < 0.88 ? 0.02 + rr() * 0.03 : 0.05 + rr() * 0.04
            let str = t < 0.6 ? 0.5 + rr() * 0.4 : t < 0.88 ? 0.45 + rr() * 0.35 : 0.35 + rr() * 0.3
            let dotted = t >= 0.6 && rr() < 0.25
            sc[i * 4] = 0.02 + rr() * 0.96; sc[i * 4 + 1] = rr() * 0.97; sc[i * 4 + 2] = len; sc[i * 4 + 3] = on ? (dotted ? 0.75 + rr() * 0.25 : str) : 0
            sd[i * 4] = dotted ? 1 : 0; sd[i * 4 + 1] = rr() * 50; sd[i * 4 + 2] = 1; sd[i * 4 + 3] = rr() < 0.5 ? 1 : 0
        }
        // (9 Dec) the long scratch (slot 4): starts now and then on full-damage cameras (Super 8), runs the whole height,
        // stays 1 to 4 seconds at 18 frames a second, drifts a little and flickers; bright (the colour layers scratched,
        // a touch green) or dark (the base scratched). Cameras with little damage never get one.
        if !run.on && amount > 0.6 && rr() < 0.018 * amount {
            run = Run(on: true, age: 0, life: 18 + Int(rr() * 54), x: 0.06 + rr() * 0.88, drift: (rr() - 0.5) * 0.0005,
                      str: 0.4 + rr() * 0.35, light: rr() < 0.5, width: rr() < 0.7 ? 1 : 1.6)
        }
        sc[16] = 0; sc[17] = 0; sc[18] = 0; sc[19] = 0
        if run.on {
            run.age += 1
            if run.age > run.life || !(amount > 0) { run.on = false }
            else {
                run.x += run.drift + (rr() - 0.5) * 0.0006
                let fade = min(1, Float(min(run.age, run.life - run.age + 1)) / 3)     // in and out over three frames
                sc[16] = run.x; sc[17] = -0.02; sc[18] = 1.6; sc[19] = run.str * fade * (0.85 + rr() * 0.15)
                sd[16] = 0; sd[17] = Float(run.age) * 0.002 + run.x * 40; sd[18] = run.width; sd[19] = run.light ? 1 : 0
            }
        }
        let on = rr() < 0.05 * amount            // rare: a long dotted trail down part of the frame
        sc[20] = 0.03 + rr() * 0.94; sc[21] = rr() * 0.6; sc[22] = 0.12 + rr() * 0.28; sc[23] = on ? 0.7 + rr() * 0.25 : 0
        sd[20] = 1; sd[21] = rr() * 50; sd[22] = rr() < 0.5 ? 1 : 2
    }

    /// Everything in the order the shader reads it (float4s: dp[4] dq[4] sc[6] sd[6] hr hq hp[8]).
    var packed: [Float] { dp + dq + sc + sd + hr + hq + hp }
}
