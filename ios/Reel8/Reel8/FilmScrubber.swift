import SwiftUI
import UIKit

/// The film strip, as the iPhone camera's mode strip: names in small capitals, the strip slides under the finger and settles
/// on the nearest film when let go, under a glass capsule that stays in the middle. The film in the middle is the one in use.
struct FilmScrubber: View {
    let names: [String]
    @Binding var index: Int
    var locked: Bool = false                 // while recording the film cannot change
    var onLocked: () -> Void = {}
    var onTapCurrent: () -> Void = {}
    @State private var drag: CGFloat = 0
    @State private var dragging = false
    @State private var lastUnder = -1

    private static let font = UIFont.systemFont(ofSize: 13, weight: .semibold)
    private static let pad: CGFloat = 14
    private static let accent = Color(red: 1, green: 0.55, blue: 0)
    private var widths: [CGFloat] {
        names.map { n in
            let s = NSAttributedString(string: n.uppercased(), attributes: [.font: Self.font, .kern: 0.8])
            return ceil(s.size().width) + Self.pad * 2
        }
    }
    private func centers(_ w: [CGFloat]) -> [CGFloat] {
        var c: [CGFloat] = [], x: CGFloat = 0
        for v in w { c.append(x + v / 2); x += v }
        return c
    }
    /// which film sits under the middle for a given strip position
    private func nearest(_ pos: CGFloat, _ c: [CGFloat]) -> Int {
        var best = 0
        for i in c.indices where abs(c[i] - pos) < abs(c[best] - pos) { best = i }
        return best
    }

    var body: some View {
        GeometryReader { g in
            let w = widths, c = centers(w), mid = g.size.width / 2
            let pos = (c.indices.contains(index) ? c[index] : 0) - drag      // strip position under the middle
            let under = nearest(pos, c)
            ZStack(alignment: .leading) {
                Color.clear.glass(Capsule(), interactive: false)
                    .frame(width: w.indices.contains(under) ? w[under] : 80, height: 30)
                    .position(x: mid, y: g.size.height / 2)
                    .animation(.snappy(duration: 0.2), value: under)
                HStack(spacing: 0) {
                    ForEach(names.indices, id: \.self) { i in
                        Text(names[i].uppercased())
                            .font(Font(Self.font)).kerning(0.8)
                            .foregroundStyle(i == under ? Self.accent : .white.opacity(0.85))
                            .frame(width: w[i], height: g.size.height)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                if i == index { onTapCurrent(); return }
                                guard !locked else { onLocked(); return }
                                withAnimation(.snappy(duration: 0.3)) { index = i }
                                UISelectionFeedbackGenerator().selectionChanged()
                            }
                            .accessibilityLabel(i == index ? "\(names[i]), in use" : names[i])
                            .accessibilityAddTraits(i == index ? .isSelected : [])
                    }
                }
                .offset(x: mid - pos)
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .leading)
            .clipped()
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.18),
                                         .init(color: .black, location: 0.82), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 6)
                .onChanged { v in
                    guard !locked else { return }
                    dragging = true; drag = v.translation.width
                    let u = nearest((c.indices.contains(index) ? c[index] : 0) - drag, c)
                    if u != lastUnder { if lastUnder >= 0 { UISelectionFeedbackGenerator().selectionChanged() }; lastUnder = u }   // a tick as each film passes the middle, as the Camera app
                }
                .onEnded { v in
                    guard !locked else { if abs(v.translation.width) > 20 { onLocked() }; return }
                    let target = nearest((c.indices.contains(index) ? c[index] : 0) - v.predictedEndTranslation.width, c)
                    let changed = target != index && target != lastUnder
                    withAnimation(.snappy(duration: 0.32)) { index = target; drag = 0 }
                    dragging = false; lastUnder = -1
                    if changed { UISelectionFeedbackGenerator().selectionChanged() }
                })
        }
        .frame(height: 40)
    }
}
