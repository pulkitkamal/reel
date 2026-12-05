// Made from the web app's own tables (app.js) by port/gen_data.py. Do not edit by hand: change the web app and run it again.
import Foundation

struct WebStock { let wb, gam, kc, black, white, tone: [Float]; let sat, k, gain, off, sh, hd, grain, hal, bloom, bw: Float; let sf: Bool; let lut: String? }
struct WebChar { let m0, m1, m2, shT, hiT, ch: [Float] }

enum WebData {
    static let stocks: [String: WebStock] = [
        "50D": WebStock(wb: [1.02, 1.0, 0.97], gam: [1.0, 1.0, 1.0], kc: [1.0, 0.97, 0.9], black: [0.036, 0.03, 0.03], white: [0.945, 0.935, 0.895], tone: [1.0, 0.99, 0.955], sat: 1.15, k: 5.0, gain: 1.09, off: 0.0, sh: 1.2, hd: 0.35, grain: 0.32, hal: 3.0, bloom: 0.1, bw: 0.0, sf: false, lut: nil),
        "100D": WebStock(wb: [1.05, 1.0, 0.93], gam: [1.0, 1.0, 1.0], kc: [1.0, 0.97, 0.9], black: [0.03, 0.024, 0.026], white: [0.95, 0.925, 0.87], tone: [1.0, 0.99, 0.955], sat: 1.25, k: 5.8, gain: 1.09, off: 0.0, sh: 1.2, hd: 0.35, grain: 0.37, hal: 3.2, bloom: 0.08, bw: 0.0, sf: false, lut: nil),
        "200T": WebStock(wb: [0.78, 1.0, 1.58], gam: [0.63, 0.71, 0.87], kc: [1.0, 1.0, 1.0], black: [0.012, 0.01, 0.036], white: [0.955, 0.932, 0.83], tone: [1.0, 0.99, 0.955], sat: 1.1, k: 3.56, gain: 1.093, off: 0.15, sh: 0.3, hd: 0.5, grain: 0.48, hal: 4.6, bloom: 0.12, bw: 0.0, sf: false, lut: nil),
        "500T": WebStock(wb: [0.75, 1.0, 1.7], gam: [0.61, 0.7, 0.87], kc: [1.0, 1.0, 1.0], black: [0.012, 0.01, 0.041], white: [0.955, 0.93, 0.82], tone: [1.0, 0.99, 0.955], sat: 1.1, k: 3.56, gain: 1.093, off: 0.16, sh: 0.3, hd: 0.5, grain: 0.56, hal: 5.5, bloom: 0.15, bw: 0.0, sf: false, lut: nil),
        "B&W": WebStock(wb: [1.0, 1.0, 1.0], gam: [1.0, 1.0, 1.0], kc: [1.0, 1.0, 1.0], black: [0.028, 0.028, 0.028], white: [0.94, 0.94, 0.94], tone: [1.0, 0.99, 0.955], sat: 0.0, k: 5.6, gain: 1.09, off: 0.0, sh: 1.2, hd: 0.0, grain: 0.53, hal: 3.0, bloom: 0.1, bw: 1.0, sf: false, lut: nil),
        "CINDRA": WebStock(wb: [1.0, 1.0, 1.0], gam: [1.0, 1.0, 1.0], kc: [1.0, 1.0, 1.0], black: [0.012, 0.013, 0.016], white: [0.955, 0.955, 0.945], tone: [1.0, 0.99, 0.955], sat: 0.42, k: 7.4, gain: 1.09, off: 0.0, sh: 1.2, hd: 0.6, grain: 0.6, hal: 2.4, bloom: 0.08, bw: 0.0, sf: false, lut: nil),
        "SOLANE": WebStock(wb: [1.12, 1.0, 0.78], gam: [1.0, 1.0, 1.0], kc: [1.0, 0.98, 0.92], black: [0.085, 0.06, 0.034], white: [0.955, 0.9, 0.77], tone: [1.0, 0.99, 0.955], sat: 0.92, k: 4.1, gain: 1.09, off: 0.0, sh: 1.2, hd: 0.4, grain: 0.5, hal: 5.2, bloom: 0.17, bw: 0.0, sf: false, lut: nil),
        "LAGRA": WebStock(wb: [0.96, 1.05, 0.94], gam: [1.0, 1.0, 1.0], kc: [1.14, 1.0, 0.8], black: [0.01, 0.042, 0.066], white: [0.975, 0.95, 0.7], tone: [1.0, 0.99, 0.955], sat: 1.38, k: 6.3, gain: 1.09, off: 0.0, sh: 1.2, hd: 0.3, grain: 0.46, hal: 3.4, bloom: 0.1, bw: 0.0, sf: false, lut: nil),
        "ROSEL": WebStock(wb: [1.07, 0.96, 1.03], gam: [1.0, 1.0, 1.0], kc: [1.0, 1.0, 1.0], black: [0.09, 0.062, 0.08], white: [0.965, 0.9, 0.925], tone: [1.0, 0.99, 0.955], sat: 0.8, k: 3.5, gain: 1.09, off: 0.0, sh: 1.2, hd: 0.45, grain: 0.55, hal: 4.4, bloom: 0.15, bw: 0.0, sf: false, lut: nil),
        "NOCTAR": WebStock(wb: [0.8, 0.98, 1.28], gam: [1.0, 1.0, 1.0], kc: [1.0, 1.0, 1.05], black: [0.01, 0.02, 0.052], white: [0.86, 0.925, 0.975], tone: [1.0, 0.99, 0.955], sat: 1.02, k: 5.3, gain: 1.09, off: 0.0, sh: 1.2, hd: 0.4, grain: 0.6, hal: 6.6, bloom: 0.2, bw: 0.0, sf: false, lut: nil),
        "UMBRIN": WebStock(wb: [1.0, 1.0, 1.0], gam: [1.0, 1.0, 1.0], kc: [1.0, 1.0, 1.0], black: [0.04, 0.04, 0.04], white: [0.95, 0.95, 0.95], tone: [1.0, 0.86, 0.64], sat: 0.0, k: 5.2, gain: 1.09, off: 0.0, sh: 1.2, hd: 0.0, grain: 0.55, hal: 3.0, bloom: 0.11, bw: 1.0, sf: false, lut: nil),
        "RUBRA": WebStock(wb: [1.03, 1.0, 0.98], gam: [1.0, 1.0, 1.0], kc: [1.05, 1.0, 1.05], black: [0.02, 0.02, 0.026], white: [0.955, 0.935, 0.905], tone: [1.0, 0.99, 0.955], sat: 1.62, k: 6.5, gain: 1.09, off: 0.0, sh: 1.2, hd: 0.25, grain: 0.4, hal: 3.2, bloom: 0.09, bw: 0.0, sf: false, lut: nil),
        "NOIRA": WebStock(wb: [1.0, 1.0, 1.0], gam: [1.0, 1.0, 1.0], kc: [1.0, 1.0, 1.0], black: [0.008, 0.008, 0.008], white: [0.975, 0.975, 0.975], tone: [1.0, 1.0, 1.0], sat: 0.0, k: 7.8, gain: 1.09, off: 0.0, sh: 1.2, hd: 0.0, grain: 1.05, hal: 2.2, bloom: 0.1, bw: 1.0, sf: false, lut: nil),
        "250D": WebStock(wb: [1.02, 1.0, 0.97], gam: [1.0, 1.0, 1.0], kc: [1.0, 0.97, 0.9], black: [0.036, 0.03, 0.03], white: [0.945, 0.935, 0.895], tone: [1.0, 0.99, 0.955], sat: 1.15, k: 5.0, gain: 1.09, off: 0.0, sh: 1.2, hd: 0.35, grain: 0.52, hal: 4.8, bloom: 0.13, bw: 0.0, sf: true, lut: nil),
        "K64": WebStock(wb: [1.05, 1.0, 0.93], gam: [1.0, 1.0, 1.0], kc: [1.0, 0.97, 0.9], black: [0.03, 0.024, 0.026], white: [0.95, 0.925, 0.87], tone: [1.0, 0.99, 0.955], sat: 1.25, k: 5.8, gain: 1.09, off: 0.0, sh: 1.2, hd: 0.35, grain: 0.4, hal: 2.6, bloom: 0.07, bw: 0.0, sf: true, lut: nil),
        "VELVIA": WebStock(wb: [1.05, 1.0, 0.93], gam: [1.0, 1.0, 1.0], kc: [1.0, 0.97, 0.9], black: [0.03, 0.024, 0.026], white: [0.95, 0.925, 0.87], tone: [1.0, 0.99, 0.955], sat: 1.25, k: 5.8, gain: 1.09, off: 0.0, sh: 1.2, hd: 0.35, grain: 0.38, hal: 2.6, bloom: 0.07, bw: 0.0, sf: true, lut: nil),
        "400H": WebStock(wb: [1.02, 1.0, 0.97], gam: [1.0, 1.0, 1.0], kc: [1.0, 0.97, 0.9], black: [0.036, 0.03, 0.03], white: [0.945, 0.935, 0.895], tone: [1.0, 0.99, 0.955], sat: 1.15, k: 5.0, gain: 1.09, off: 0.0, sh: 1.2, hd: 0.35, grain: 0.58, hal: 4.6, bloom: 0.13, bw: 0.0, sf: true, lut: nil),
        "P400": WebStock(wb: [1.02, 1.0, 0.97], gam: [1.0, 1.0, 1.0], kc: [1.0, 0.97, 0.9], black: [0.036, 0.03, 0.03], white: [0.945, 0.935, 0.895], tone: [1.0, 0.99, 0.955], sat: 1.15, k: 5.0, gain: 1.09, off: 0.0, sh: 1.2, hd: 0.35, grain: 0.58, hal: 4.6, bloom: 0.13, bw: 0.0, sf: true, lut: nil),
        "GOLD": WebStock(wb: [1.02, 1.0, 0.97], gam: [1.0, 1.0, 1.0], kc: [1.0, 0.97, 0.9], black: [0.036, 0.03, 0.03], white: [0.945, 0.935, 0.895], tone: [1.0, 0.99, 0.955], sat: 1.15, k: 5.0, gain: 1.09, off: 0.0, sh: 1.2, hd: 0.35, grain: 0.5, hal: 4.8, bloom: 0.13, bw: 0.0, sf: true, lut: nil),
        "EKTAR": WebStock(wb: [1.02, 1.0, 0.97], gam: [1.0, 1.0, 1.0], kc: [1.0, 0.97, 0.9], black: [0.036, 0.03, 0.03], white: [0.945, 0.935, 0.895], tone: [1.0, 0.99, 0.955], sat: 1.15, k: 5.0, gain: 1.09, off: 0.0, sh: 1.2, hd: 0.35, grain: 0.4, hal: 4.2, bloom: 0.11, bw: 0.0, sf: true, lut: nil),
        "MOCHA": WebStock(wb: [1.02, 1.0, 0.97], gam: [1.0, 1.0, 1.0], kc: [1.0, 0.97, 0.9], black: [0.036, 0.03, 0.03], white: [0.945, 0.935, 0.895], tone: [1.0, 0.99, 0.955], sat: 1.15, k: 5.0, gain: 1.09, off: 0.0, sh: 1.2, hd: 0.35, grain: 0.4, hal: 4.2, bloom: 0.11, bw: 0.0, sf: true, lut: "EKTAR"),
        "CHAI": WebStock(wb: [1.02, 1.0, 0.97], gam: [1.0, 1.0, 1.0], kc: [1.0, 0.97, 0.9], black: [0.036, 0.03, 0.03], white: [0.945, 0.935, 0.895], tone: [1.0, 0.99, 0.955], sat: 1.15, k: 5.0, gain: 1.09, off: 0.0, sh: 1.2, hd: 0.35, grain: 0.4, hal: 4.2, bloom: 0.11, bw: 0.0, sf: true, lut: "EKTAR"),
        "MATCHA": WebStock(wb: [1.02, 1.0, 0.97], gam: [1.0, 1.0, 1.0], kc: [1.0, 0.97, 0.9], black: [0.036, 0.03, 0.03], white: [0.945, 0.935, 0.895], tone: [1.0, 0.99, 0.955], sat: 1.15, k: 5.0, gain: 1.09, off: 0.0, sh: 1.2, hd: 0.35, grain: 0.4, hal: 4.2, bloom: 0.11, bw: 0.0, sf: true, lut: "EKTAR"),
        "ESPRESSO": WebStock(wb: [1.02, 1.0, 0.97], gam: [1.0, 1.0, 1.0], kc: [1.0, 0.97, 0.9], black: [0.036, 0.03, 0.03], white: [0.945, 0.935, 0.895], tone: [1.0, 0.99, 0.955], sat: 1.15, k: 5.0, gain: 1.09, off: 0.0, sh: 1.2, hd: 0.35, grain: 0.4, hal: 4.2, bloom: 0.11, bw: 0.0, sf: true, lut: "EKTAR"),
        "CORTADO": WebStock(wb: [1.02, 1.0, 0.97], gam: [1.0, 1.0, 1.0], kc: [1.0, 0.97, 0.9], black: [0.036, 0.03, 0.03], white: [0.945, 0.935, 0.895], tone: [1.0, 0.99, 0.955], sat: 1.15, k: 5.0, gain: 1.09, off: 0.0, sh: 1.2, hd: 0.35, grain: 0.4, hal: 4.2, bloom: 0.11, bw: 0.0, sf: true, lut: "EKTAR"),
    ]
    // (5 Dec, Pulkit) the 13 kept films are one set: four colour families (cool, green, warm, pink-red) by three strengths
    // (soft, natural, bold) and one black and white. Each was tuned to its place and measured on his test sheet, so no two
    // sit close. Earlier values are in the history before this change.
    static let char: [String: WebChar] = [
        "50D": WebChar(m0: [1.0, 0.0, 0.0], m1: [0.0, 1.0, 0.0], m2: [0.0, 0.0, 1.0], shT: [0.06, 0.058, 0.068], hiT: [0.06, 0.05, 0.045], ch: [0.8, 0.88, 0.42]),
        "100D": WebChar(m0: [0.86, 0.08, 0.02], m1: [0.02, 0.92, 0.08], m2: [0.02, 0.12, 1.04], shT: [-0.03, 0.02, 0.09], hiT: [-0.01, 0.03, 0.07], ch: [0.92, 0.5, 0.55]),
        "200T": WebChar(m0: [0.86, -0.02, -0.02], m1: [-0.04, 1.06, 0.02], m2: [-0.06, 0.1, 1.26], shT: [-0.07, 0.045, 0.08], hiT: [-0.03, 0.03, 0.04], ch: [1.1, 1.45, 0.48]),   // (5 Dec) film grid, second pass: holds its place under warm lamp light too
        "500T": WebChar(m0: [0.94, 0.06, 0.0], m1: [0.02, 1.0, 0.0], m2: [0.0, 0.08, 0.9], shT: [-0.02, 0.02, 0.004], hiT: [0.01, 0.014, -0.004], ch: [1.25, 0.72, 0.45]),
        "B&W": WebChar(m0: [1.0, 0.0, 0.0], m1: [0.0, 1.0, 0.0], m2: [0.0, 0.0, 1.0], shT: [0.0, 0.0, 0.0], hiT: [0.0, 0.0, 0.0], ch: [1.0, 1.0, 0.5]),
        "CINDRA": WebChar(m0: [0.96, 0.0, 0.0], m1: [0.0, 1.12, 0.0], m2: [0.0, 0.02, 0.94], shT: [0.005, 0.08, 0.035], hiT: [0.04, 0.055, -0.01], ch: [0.78, 1.5, 0.5]),   // (5 Dec) film grid, second pass: holds its place under warm lamp light too
        "SOLANE": WebChar(m0: [1.0, 0.0, 0.0], m1: [0.0, 1.0, 0.0], m2: [0.0, 0.0, 1.0], shT: [0.0, 0.0, 0.0], hiT: [0.0, 0.0, 0.0], ch: [1.0, 1.0, 0.5]),
        "LAGRA": WebChar(m0: [0.92, 0.04, 0.0], m1: [0.0, 1.03, 0.0], m2: [0.0, 0.04, 0.96], shT: [-0.03, 0.02, 0.0], hiT: [0.0, 0.01, -0.01], ch: [1.08, 1.05, 0.5]),   // (5 Dec) set to its place in the film grid
        "ROSEL": WebChar(m0: [1.04, 0.0, 0.02], m1: [0.0, 0.95, 0.0], m2: [0.0, 0.0, 1.0], shT: [0.03, -0.01, 0.03], hiT: [0.04, -0.01, 0.02], ch: [0.9, 1.0, 0.45]),   // (5 Dec) set to its place in the film grid
        "NOCTAR": WebChar(m0: [0.88, 0.0, 0.0], m1: [0.0, 0.96, 0.0], m2: [0.0, 0.05, 1.16], shT: [-0.03, -0.005, 0.05], hiT: [-0.03, 0.0, 0.03], ch: [1.25, 1.15, 0.4]),   // (5 Dec) film grid, second pass: holds its place under warm lamp light too
        "UMBRIN": WebChar(m0: [1.0, 0.0, 0.0], m1: [0.0, 1.0, 0.0], m2: [0.0, 0.0, 1.0], shT: [0.0, 0.0, 0.0], hiT: [0.0, 0.0, 0.0], ch: [1.0, 1.0, 0.5]),
        "RUBRA": WebChar(m0: [1.0, 0.0, 0.0], m1: [0.0, 1.0, 0.0], m2: [0.0, 0.0, 1.0], shT: [0.0, 0.0, 0.0], hiT: [0.0, 0.0, 0.0], ch: [1.0, 1.0, 0.5]),
        "NOIRA": WebChar(m0: [1.0, 0.0, 0.0], m1: [0.0, 1.0, 0.0], m2: [0.0, 0.0, 1.0], shT: [0.0, 0.0, 0.0], hiT: [0.0, 0.0, 0.0], ch: [1.0, 1.0, 0.5]),
        // (5 Dec, Pulkit: velo and sona "aren't well built... too ambery") the amber is halved: blue is no longer pulled so far down, and
        // the warm tint in the bright parts is half what it was, so whites stay near white. Was: m0 [1.1, 0.04, -0.06], m1 [0.04, 0.94, -0.06],
        // m2 [-0.04, -0.04, 0.8], shT [0.03, -0.004, -0.03], hiT [0.07, 0.02, -0.05], ch [1.2, 1.12, 0.44]
        "250D": WebChar(m0: [1.05, 0.03, -0.04], m1: [0.03, 0.97, -0.04], m2: [-0.02, -0.02, 0.9], shT: [0.018, -0.002, -0.016], hiT: [0.035, 0.012, -0.022], ch: [1.14, 1.06, 0.44]),
        "K64": WebChar(m0: [1.0, 0.04, 0.0], m1: [0.02, 0.98, 0.0], m2: [0.0, 0.04, 0.82], shT: [0.07, 0.06, 0.02], hiT: [0.05, 0.045, -0.005], ch: [0.78, 0.85, 0.5]),   // (5 Dec) set to its place in the film grid
        "VELVIA": WebChar(m0: [0.92, -0.04, 0.0], m1: [-0.04, 1.14, -0.02], m2: [0.0, 0.0, 1.32], shT: [-0.03, 0.02, 0.035], hiT: [-0.02, 0.005, 0.025], ch: [1.2, 1.38, 0.46]),   // (5 Dec) film grid, second pass: holds its place under warm lamp light too
        "400H": WebChar(m0: [0.86, 0.06, 0.02], m1: [0.0, 1.0, 0.04], m2: [0.0, 0.1, 1.24], shT: [0.0, 0.055, 0.095], hiT: [0.0, 0.04, 0.07], ch: [0.74, 0.8, 0.42]),   // (5 Dec) film grid, second pass: holds its place under warm lamp light too
        "P400": WebChar(m0: [1.06, 0.06, -0.04], m1: [0.06, 0.92, 0.0], m2: [0.06, 0.06, 0.74], shT: [0.03, 0.012, -0.006], hiT: [0.03, 0.016, -0.01], ch: [1.08, 0.86, 0.48]),
        // was: m0 [1.04, 0.06, 0.0], m1 [0.06, 1.02, -0.02], m2 [-0.02, 0.02, 0.76], shT [0.024, 0.02, -0.02], hiT [0.06, 0.06, -0.02]
        "GOLD": WebChar(m0: [1.02, 0.04, 0.0], m1: [0.04, 1.01, -0.01], m2: [-0.01, 0.01, 0.88], shT: [0.014, 0.012, -0.01], hiT: [0.03, 0.03, -0.01], ch: [0.96, 1.05, 0.5]),
        "EKTAR": WebChar(m0: [1.0, 0.0, 0.0], m1: [0.0, 1.0, 0.0], m2: [0.0, 0.0, 1.0], shT: [0.0, 0.0, 0.0], hiT: [0.0, 0.0, 0.0], ch: [1.0, 1.0, 0.5]),
        "MOCHA": WebChar(m0: [1.02, 0.04, 0.0], m1: [0.04, 0.92, 0.0], m2: [0.02, 0.04, 0.82], shT: [0.01, -0.004, -0.01], hiT: [0.04, 0.012, -0.04], ch: [1.24, 0.78, 0.4]),
        "CHAI": WebChar(m0: [1.06, 0.04, -0.04], m1: [0.04, 0.99, -0.03], m2: [-0.03, -0.02, 0.88], shT: [0.025, 0.008, -0.015], hiT: [0.05, 0.03, -0.03], ch: [1.12, 1.1, 0.48]),   // (5 Dec) set to its place in the film grid
        "MATCHA": WebChar(m0: [0.8, 0.1, 0.0], m1: [-0.06, 1.12, 0.02], m2: [-0.04, 0.12, 1.0], shT: [-0.04, 0.04, 0.04], hiT: [-0.01, 0.04, 0.01], ch: [1.06, 1.0, 0.48]),
        "ESPRESSO": WebChar(m0: [1.06, 0.0, 0.02], m1: [0.0, 0.9, 0.02], m2: [0.0, 0.05, 1.06], shT: [0.03, -0.008, 0.008], hiT: [0.0, -0.005, 0.0], ch: [1.4, 0.8, 0.5]),   // (5 Dec) film grid, second pass: holds its place under warm lamp light too
        "CORTADO": WebChar(m0: [1.0, 0.02, 0.0], m1: [0.02, 1.0, 0.0], m2: [0.0, 0.02, 0.96], shT: [0.07, 0.055, 0.045], hiT: [0.035, 0.022, 0.004], ch: [0.78, 0.78, 0.38]),
    ]
    static let halfit: [String: Float] = ["50D": 1.97, "100D": 1.81, "200T": 0.87, "250D": 0.85, "500T": 0.87, "K64": 1.73, "VELVIA": 1.16, "400H": 1.11, "P400": 0.85, "GOLD": 0.85, "CHAI": 0.92, "MATCHA": 1.25, "ESPRESSO": 1.24, "CORTADO": 1.57, "CINDRA": 1.88, "SOLANE": 1.05, "LAGRA": 1.14, "ROSEL": 1.24, "RUBRA": 1.13]
    static let filters: [[Float]] = [[1.22, 1.0, 0.72], [1.18, 1.0, 0.76], [1.11, 1.0, 0.86], [1.05, 1.0, 0.93], [1.0, 1.0, 1.0], [0.95, 1.0, 1.06], [0.91, 1.0, 1.11], [0.8, 1.0, 1.22], [0.74, 1.0, 1.3]]   // 85B Warm, 85 Warm, 81EF Warm, 81A Warm, None, 82A Cool, 82B Cool, 80B Cool, 80A Cool
    static let lookHal: Float = 2.0, lookBloom: Float = 3.5, lookLift: Float = 0.05, lookShoulder: Float = 1.0
    static let halo: [String: Float] = ["thr": 0.9, "sig": 0.0085, "night": 260.0, "day": 8.0, "emax": 320.0, "area": 0.98, "core": 0.3, "k": 1.0, "near": 0.65]
    /// the Super 8 format: {"name": "SUPER 8", "aspect": 1.3333333333333333, "fps": [9, 12, 18, 24], "pShort": 520, "gs": 1.15, "grainMul": 1, "weave": 1, "vig": 0.58, "vexp": 0.55, "ca": 0.0035, "corner": 0.034, "strip": 0.15, "edge": 0.036, "soft": 0.45, "halo": 2.1, "dsz": 1, "dmg": 1}
    static let s8PShort: Float = 520.0
    static let s8Gs: Float = 1.15
    static let s8GrainMul: Float = 1.0
    static let s8Weave: Float = 1.0
    static let s8Vig: Float = 0.58
    static let s8Vexp: Float = 0.55
    static let s8Ca: Float = 0.0035
    static let s8Corner: Float = 0.034
    static let s8Strip: Float = 0.15
    static let s8Edge: Float = 0.036
    static let s8Soft: Float = 0.45
    static let s8Halo: Float = 2.1
    static let s8Dsz: Float = 1.0
    static let s8Dmg: Float = 1.0
    static let s8Stocks: [String] = ["50D", "100D", "200T", "250D", "500T", "K64", "VELVIA", "400H", "P400", "GOLD", "EKTAR", "MOCHA", "CHAI", "MATCHA", "ESPRESSO", "CORTADO", "B&W", "CINDRA", "SOLANE", "LAGRA", "ROSEL", "NOCTAR", "UMBRIN", "RUBRA", "NOIRA"]
}
