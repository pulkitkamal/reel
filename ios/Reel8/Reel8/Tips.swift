import SwiftUI

/// (4 Dec, Pulkit: "they don't have a visual indicator. i dont know where to look.")
/// A tip now sits beside the thing it is about: the rest of the screen dims, the thing keeps its light and gets an
/// orange ring, and a short line joins it to the words. One tip at a time, each only when it is of use.
struct Tip {
    let title: String
    let text: String
    /// 0 a button (orange ring), 1 slide up and down here, 2 hold here
    let kind: Int

    static let all: [String: Tip] = [
        "strip": Tip(title: "Vibes", text: "Slide this row to change the whole look.", kind: 0),
        "camera": Tip(title: "Cameras", text: "Tap here for another camera, or swipe the picture sideways.", kind: 0),
        "films": Tip(title: "More vibes", text: "Tap here for every vibe and your saved recipes.", kind: 0),
        "settings": Tip(title: "Settings", text: "Tap here to change the film's look and the camera.", kind: 0),
        "switch": Tip(title: "Three ways to shoot", text: "Video, step print, or photo.", kind: 0),
        "light": Tip(title: "Light and contrast", text: "Slide up or down here for light. The left side of the picture does contrast.", kind: 1),
        "hold": Tip(title: "Before and after", text: "Hold the picture to see it without the film.", kind: 2),
        "burst": Tip(title: "Night burst", text: "Hold the shutter. Eight flashes become a loop you can share.", kind: 0),
        // (6 Dec, Pulkit) the welcome, on first opening
        "wlooks": Tip(title: "Pick a look", text: "Swipe the row of looks under the picture.", kind: 0),
        "wshoot": Tip(title: "Tap to shoot", text: "The middle frame is the button.", kind: 0),
        "wpro": Tip(title: "Pro has every setting", text: "Films, cameras, speed and colour.", kind: 0),
        "wmore": Tip(title: "Films and sliders", text: "Tap the look's name. The camera's name, on the picture, changes the camera.", kind: 0),
    ]
    static var welcome: [String] { ContentView.looksOn ? ["wlooks", "wshoot", "wmore"] : ["wshoot", "wmore"] }   // (8 Dec) looks off: no step about them       // (6 Dec, one mode) the third step was the easy / pro switch
    /// shown one after another, with a pause between; "burst" waits for the first switch to photo
    static let general = ["strip", "camera", "films", "settings", "switch", "light", "hold"]
}

struct TipAnchorKey: PreferenceKey {
    static var defaultValue: [String: Anchor<CGRect>] = [:]
    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue()) { _, new in new }
    }
}

extension View {
    /// marks where on the screen a tip should point
    func tipAnchor(_ id: String) -> some View {
        transformAnchorPreference(key: TipAnchorKey.self, value: .bounds) { $0[id] = $1 }
    }
}

/// the whole screen, with a hole where the thing is
struct TipHole: Shape {
    var hole: CGRect
    var corner: CGFloat
    func path(in r: CGRect) -> Path {
        var p = Path(r.insetBy(dx: -400, dy: -400))
        p.addRoundedRect(in: hole, cornerSize: CGSize(width: corner, height: corner), style: .continuous)
        return p
    }
}

struct TipLayer: View {
    let tip: Tip
    let rect: CGRect
    let size: CGSize
    var button = "Got it"
    var dots: (Int, Int)? = nil                         // (6 Dec) the welcome: which of how many
    let done: () -> Void
    @State private var pulse = false

    private var hole: CGRect { rect.insetBy(dx: -6, dy: -6) }
    private var corner: CGFloat { tip.kind == 0 ? min(hole.width, hole.height) / 2 : 22 }
    private var below: Bool { rect.midY < size.height / 2 }
    private var bubbleWidth: CGFloat { min(260, size.width - 24) }
    private var bubbleX: CGFloat { min(max(rect.midX - bubbleWidth / 2, 12), size.width - 12 - bubbleWidth) }
    private var lineX: CGFloat { min(max(rect.midX, bubbleX + 20), bubbleX + bubbleWidth - 20) }
    private let gap: CGFloat = 14

    var body: some View {
        ZStack(alignment: .topLeading) {
            // the dimmed screen; a tap on it closes the tip, a tap in the hole goes to the thing itself
            TipHole(hole: hole, corner: corner)
                .fill(Color.black.opacity(0.55), style: FillStyle(eoFill: true))
                .contentShape(TipHole(hole: hole, corner: corner), eoFill: true)
                .onTapGesture(perform: done)

            // the ring round the thing
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .stroke(R8.accent, lineWidth: 2)
                .frame(width: hole.width, height: hole.height)
                .scaleEffect(tip.kind == 0 && pulse ? 1.08 : 1)
                .opacity(tip.kind == 0 && pulse ? 0.55 : 1)
                .offset(x: hole.minX, y: hole.minY)
                .allowsHitTesting(false)

            if tip.kind != 0 { finger.allowsHitTesting(false) }

            // the line from the thing to the words
            Rectangle().fill(R8.accent)
                .frame(width: 2, height: gap)
                .offset(x: lineX - 1, y: below ? hole.maxY : hole.minY - gap)
                .allowsHitTesting(false)

            // the words. Above the thing they sit in a box that ends where the line begins, pushed to its foot
            // (an alignment guide here grew the whole layer by the bubble's height and pushed the ring down the screen)
            if below {
                bubble
                    .frame(width: bubbleWidth, alignment: .leading)
                    .offset(x: bubbleX, y: hole.maxY + gap)
            } else {
                bubble
                    .frame(width: bubbleWidth, height: max(0, hole.minY - gap), alignment: .bottomLeading)
                    .offset(x: bubbleX)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .onAppear { withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { pulse = true } }
    }

    /// a finger showing the movement: up and down for a slide, pressing for a hold
    private var finger: some View {
        let travel = max(0, rect.height / 2 - 34)
        return ZStack {
            if tip.kind == 2 {
                Circle().stroke(Color.white.opacity(0.8), lineWidth: 2)
                    .frame(width: 44, height: 44)
                    .scaleEffect(pulse ? 1.5 : 0.8)
                    .opacity(pulse ? 0 : 1)
            } else {
                Capsule().fill(Color.white.opacity(0.35)).frame(width: 3, height: travel * 2 + 20)
            }
            Image(systemName: "hand.point.up.left.fill").font(.system(size: 30))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.5), radius: 4)
                .offset(x: 9, y: 14 + (tip.kind == 1 ? (pulse ? -travel : travel) : 0))
        }
        .frame(width: rect.width, height: rect.height)
        .offset(x: rect.minX, y: rect.minY)
    }

    private var bubble: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(tip.title).font(.headline).foregroundStyle(R8.text)
            Text(tip.text).font(.subheadline).foregroundStyle(R8.text.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
            HStack {
                if let d = dots {
                    HStack(spacing: 6) { ForEach(0..<d.1, id: \.self) { i in Circle().fill(i == d.0 ? R8.accent : R8.text.opacity(0.3)).frame(width: 6, height: 6) } }
                }
                Spacer()
                Button(action: done) {
                    Text(button).font(.subheadline.weight(.semibold)).foregroundStyle(R8.accent)
                        .padding(.leading, 16).frame(height: 32)
                }
                .buttonStyle(GlassPress())
            }
        }
        .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .barGlass(RoundedRectangle(cornerRadius: R8.cornerCard, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
