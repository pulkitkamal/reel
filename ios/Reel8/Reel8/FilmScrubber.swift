import SwiftUI
import UIKit

/// The film strip, made as the iPhone Camera app's mode strip.
/// - The names sit in a faint glass track. A glass lens stays in the middle; names passing under it turn the accent colour
///   and swell slightly, as if seen through the glass.
/// - Drag the strip: it follows the finger, gives a tick as each name crosses the middle, and stretches at the ends.
/// - Let go: it springs onto the nearest name (taking the flick into account), and the lens grows or shrinks to fit that name.
/// - Tap a name to go to it; tap the one in the lens for its settings.
struct FilmScrubber: View {
    let names: [String]
    @Binding var index: Int
    var locked: Bool = false
    var onLocked: () -> Void = {}
    var onTapCurrent: () -> Void = {}

    @State private var pos: CGFloat = -1          // which point along the strip is under the middle
    @State private var dragFrom: CGFloat?
    @State private var lastTick = -1

    static let accent = Color(red: 1, green: 0.62, blue: 0.04)
    private static let font = UIFont.systemFont(ofSize: 14, weight: .medium)
    private static let kern: CGFloat = 1.1
    private static let pad: CGFloat = 15
    private static let height: CGFloat = 44
    private static let lensH: CGFloat = 34
    private static let snap = Animation.spring(response: 0.42, dampingFraction: 0.78)   // the magnetic settle

    private var widths: [CGFloat] {
        names.map { n in
            ceil(NSAttributedString(string: n.uppercased(), attributes: [.font: Self.font, .kern: Self.kern]).size().width) + Self.pad * 2
        }
    }
    private func centers(_ w: [CGFloat]) -> [CGFloat] { var c: [CGFloat] = [], x: CGFloat = 0; for v in w { c.append(x + v / 2); x += v }; return c }
    private func nearest(_ p: CGFloat, _ c: [CGFloat]) -> Int { c.indices.min { abs(c[$0] - p) < abs(c[$1] - p) } ?? 0 }
    /// The lens width between two names, so it changes size smoothly while sliding.
    private func lensWidth(_ p: CGFloat, _ c: [CGFloat], _ w: [CGFloat]) -> CGFloat {
        guard let f = c.first, let l = c.last else { return 80 }
        if p <= f { return w[0] - 6 }
        if p >= l { return w[w.count - 1] - 6 }
        let i = c.lastIndex { $0 <= p } ?? 0, t = (p - c[i]) / (c[i + 1] - c[i])
        return w[i] + (w[i + 1] - w[i]) * t - 6
    }

    var body: some View {
        GeometryReader { g in
            let w = widths, c = centers(w), mid = g.size.width / 2
            let p = pos < 0 ? (c.indices.contains(index) ? c[index] : 0) : pos
            let lw = lensWidth(p, c, w)
            let pressing = dragFrom != nil
            let lens = Capsule().size(width: lw, height: Self.lensH).offset(x: mid - lw / 2, y: (g.size.height - Self.lensH) / 2)

            ZStack(alignment: .topLeading) {
                // the track
                LiquidGlass(shape: Capsule(), strength: 0.35).frame(width: g.size.width, height: g.size.height)
                // the lens body, under the names
                LiquidGlass(shape: Capsule(), strength: 1)
                    .frame(width: lw, height: Self.lensH)
                    .scaleEffect(x: pressing ? 1.05 : 1, y: pressing ? 1.1 : 1)
                    .position(x: mid, y: g.size.height / 2)
                // names outside the lens: white
                labels(w, color: .white.opacity(0.92))
                    .frame(width: g.size.width, height: g.size.height, alignment: .leading)
                    .offset(x: mid - p)
                    .mask(Rectangle().overlay(lens.fill(.black).blendMode(.destinationOut)).compositingGroup())
                // names inside the lens: the accent colour, a touch larger, as through glass
                labels(w, color: Self.accent)
                    .frame(width: g.size.width, height: g.size.height, alignment: .leading)
                    .offset(x: mid - p)
                    .scaleEffect(1.05, anchor: UnitPoint(x: 0.5, y: 0.5))
                    .mask(lens.fill(.black))
            }
            .frame(width: g.size.width, height: g.size.height)
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.1),
                                         .init(color: .black, location: 0.9), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: pressing)
            .contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .local) { pt in
                let i = nearest(p + (pt.x - mid), c)
                if i == index { onTapCurrent(); return }
                guard !locked else { onLocked(); return }
                UISelectionFeedbackGenerator().selectionChanged()
                index = i
            }
            .gesture(DragGesture(minimumDistance: 4)
                .onChanged { v in
                    guard !locked else { return }
                    if dragFrom == nil { dragFrom = p; lastTick = nearest(p, c) }
                    var q = (dragFrom ?? p) - v.translation.width
                    if let f = c.first, q < f { q = f - (f - q) * 0.3 }          // stretch at the ends
                    if let l = c.last, q > l { q = l + (q - l) * 0.3 }
                    pos = q
                    let u = nearest(q, c)
                    if u != lastTick { UISelectionFeedbackGenerator().selectionChanged(); lastTick = u }
                }
                .onEnded { v in
                    guard !locked, let from = dragFrom else { if abs(v.translation.width) > 20 { onLocked() }; return }
                    let target = nearest(from - v.predictedEndTranslation.width, c)
                    if target != lastTick { UISelectionFeedbackGenerator().selectionChanged() }
                    dragFrom = nil
                    withAnimation(Self.snap) { pos = c[target] }
                    index = target
                })
            .onAppear { if c.indices.contains(index) { pos = c[index] } }
            .onChange(of: index) { _, i in
                guard dragFrom == nil, c.indices.contains(i) else { return }
                withAnimation(Self.snap) { pos = c[i] }
            }
            .accessibilityElement()
            .accessibilityLabel("Film")
            .accessibilityValue(names.indices.contains(index) ? names[index] : "")
            .accessibilityAdjustableAction { d in
                guard !locked else { onLocked(); return }
                switch d {
                case .increment: if index < names.count - 1 { index += 1 }
                case .decrement: if index > 0 { index -= 1 }
                @unknown default: break
                }
            }
            .accessibilityAction(named: "Settings") { onTapCurrent() }
        }
        .frame(height: Self.height)
    }

    private func labels(_ w: [CGFloat], color: Color) -> some View {
        HStack(spacing: 0) {
            ForEach(names.indices, id: \.self) { i in
                Text(names[i].uppercased())
                    .font(Font(Self.font)).kerning(Self.kern)
                    .foregroundStyle(color)
                    .lineLimit(1).fixedSize()
                    .frame(width: w[i], height: Self.height)
            }
        }
        .fixedSize()
    }
}
