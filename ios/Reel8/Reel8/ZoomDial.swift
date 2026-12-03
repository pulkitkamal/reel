import SwiftUI

/// The curved zoom dial the Camera app shows while you drag the zoom: a dark arc with fine tick marks that turns
/// under a fixed pointer at the top, whole numbers marked, and the exact zoom in the accent colour.
struct ZoomDial: View {
    var zoom: CGFloat
    var range: ClosedRange<CGFloat> = 1...4
    private let degPerUnit: Double = 30

    var body: some View {
        Canvas { ctx, size in
            let r = size.width * 0.62, cx = size.width / 2, cy = r + 6
            let centre = CGPoint(x: cx, y: cy)
            // the dark glass arc
            ctx.fill(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)), with: .color(.black.opacity(0.42)))
            ctx.stroke(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2).insetBy(dx: 0.5, dy: 0.5)),
                       with: .color(.white.opacity(0.18)), lineWidth: 1)
            func at(_ a: Double, _ rad: CGFloat) -> CGPoint { CGPoint(x: cx + rad * CGFloat(cos(a)), y: cy + rad * CGFloat(sin(a))) }
            // ticks every 0.05, longer every 0.5, longest on whole numbers
            var v = range.lowerBound
            while v <= range.upperBound + 0.001 {
                let deg = -90 + Double(v - zoom) * degPerUnit
                if abs(deg + 90) < 80 {
                    let a = deg * .pi / 180
                    let whole = abs(v - v.rounded()) < 0.001, half = abs(v * 2 - (v * 2).rounded()) < 0.001
                    let len: CGFloat = whole ? 16 : half ? 11 : 6
                    var p = Path(); p.move(to: at(a, r - 4)); p.addLine(to: at(a, r - 4 - len))
                    ctx.stroke(p, with: .color(.white.opacity(whole ? 0.95 : half ? 0.7 : 0.4)), lineWidth: whole ? 1.6 : 1)
                    if whole {
                        var layer = ctx
                        let q = at(a, r - 36)
                        layer.translateBy(x: q.x, y: q.y); layer.rotate(by: .radians(a + .pi / 2))
                        layer.draw(Text("\(Int(v.rounded()))").font(.system(size: 14, weight: .semibold)).foregroundColor(.white.opacity(0.9)), at: .zero)
                    }
                }
                v += 0.05
            }
            // the fixed pointer at the top
            var tri = Path()
            tri.move(to: CGPoint(x: cx - 4.5, y: 7)); tri.addLine(to: CGPoint(x: cx + 4.5, y: 7)); tri.addLine(to: CGPoint(x: cx, y: 15)); tri.closeSubpath()
            ctx.fill(tri, with: .color(FilmScrubber.accent))
            ctx.draw(Text(String(format: "%.1f×", zoom)).font(.system(size: 15, weight: .semibold).monospacedDigit()).foregroundColor(FilmScrubber.accent),
                     at: CGPoint(x: cx, y: 58))
            _ = centre
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The ring around the shutter in video, as the Camera app: fine tick marks, with longer ones at the quarters.
struct TickRing: View {
    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2), r = min(size.width, size.height) / 2 - 1
            for i in 0..<64 {
                let a = Double(i) / 64 * 2 * .pi - .pi / 2, long = i % 16 == 0
                let len: CGFloat = long ? 6 : 3
                var p = Path()
                p.move(to: CGPoint(x: c.x + r * CGFloat(cos(a)), y: c.y + r * CGFloat(sin(a))))
                p.addLine(to: CGPoint(x: c.x + (r - len) * CGFloat(cos(a)), y: c.y + (r - len) * CGFloat(sin(a))))
                ctx.stroke(p, with: .color(.white), style: StrokeStyle(lineWidth: long ? 1.6 : 1.4, lineCap: .round))
            }
        }
        .allowsHitTesting(false)
    }
}
