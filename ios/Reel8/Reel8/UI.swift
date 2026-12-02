import SwiftUI

// The web app's palette and type (Inclusive Sans; IBM Plex Mono for numbers)
extension Color {
    static let k0 = Color(hex: 0x000000)
    static let k1 = Color(hex: 0x111111)
    static let k2 = Color(hex: 0x151515)     // panels
    static let k3 = Color(hex: 0x1d1d1d)
    static let line5 = Color(hex: 0x2a2a2a)
    static let track = Color(hex: 0x48484c)
    static let t2 = Color(hex: 0x9a9aa0)     // quiet text
    static let ink = Color(hex: 0xf6ecd8)    // cream
    static let amber = Color(hex: 0xff8e04)
    static let rec = Color(hex: 0xff1414)
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255, opacity: alpha)
    }
}

enum Type5 {
    static func sans(_ size: CGFloat, medium: Bool = false) -> Font { .custom(medium ? "InclusiveSans-Medium" : "InclusiveSans-Regular", size: size) }
    static func mono(_ size: CGFloat) -> Font { .custom("IBMPlexMono-Regular", size: size) }
}

extension View {
    /// Title 24/36, -4%
    func title5() -> some View { font(Type5.sans(24)).kerning(-0.96).foregroundStyle(.white) }
    /// Body 13/20, -2%
    func body5(_ c: Color = .white) -> some View { font(Type5.sans(13, medium: true)).kerning(-0.26).foregroundStyle(c) }
    /// Small 10/16
    func small5(_ c: Color = .t2) -> some View { font(Type5.sans(10)).foregroundStyle(c) }
}

/// An icon from the web app, tinted.
struct Ic: View {
    let name: String; var size: CGFloat = 24; var color: Color = .white
    init(_ name: String, size: CGFloat = 24, color: Color = .white) { self.name = name; self.size = size; self.color = color }
    var body: some View { Image(name).renderingMode(.template).resizable().frame(width: size, height: size).foregroundStyle(color) }
}

/// Presses shrink a little, as on the web.
struct Press5: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.95 : 1).animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// A slider row as on the web: name and number above a thin line with an orange dot.
/// "one" starts at the left, "two" in the middle, "temp" goes from cool (blue) to warm (amber). Tap twice to put it back.
struct Ruler: View {
    let rul: Rul
    @Binding var value: Float
    var onBegin: () -> Void = {}

    private var lo: Float { rul.kind == .one ? 0 : -1 }
    private var text: String {
        let n = Int((value * 100).rounded())
        switch rul.kind {
        case .one: return "\(n)"
        case .two: return n > 0 ? "+ \(n)" : n < 0 ? "- \(-n)" : "0"
        case .temp: return n > 0 ? "Warm \(n)" : n < 0 ? "Cool \(-n)" : "0"
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text(rul.label).body5()
                Spacer()
                Text(text).font(Type5.mono(13)).italic().foregroundStyle(.white)
            }
            GeometryReader { g in
                let w = g.size.width, x = CGFloat((value - lo) / (1 - lo)) * w
                ZStack(alignment: .leading) {
                    if rul.kind == .temp {
                        LinearGradient(colors: [Color(hex: 0x5b8bd6), Color.track, Color(hex: 0xe09b3a)], startPoint: .leading, endPoint: .trailing)
                            .frame(height: 3).clipShape(Capsule())
                    } else {
                        Rectangle().fill(Color.track).frame(height: 1)
                    }
                    Circle().fill(Color.amber).frame(width: 20, height: 20).offset(x: x - 10)
                }
                .frame(height: 24)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        if v.translation == .zero { onBegin() }
                        let f = Float(max(0, min(1, v.location.x / max(w, 1))))
                        var nv = lo + f * (1 - lo)
                        if rul.kind != .one && abs(nv) < 0.04 { nv = 0 }          // a soft stop in the middle
                        value = (nv * 100).rounded() / 100
                    })
                .simultaneousGesture(TapGesture(count: 2).onEnded { onBegin(); value = 0 })
            }
            .frame(height: 24)
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(rul.label).accessibilityValue(text)
        .accessibilityAdjustableAction { d in
            let step: Float = 0.05
            value = max(lo, min(1, value + (d == .increment ? step : -step)))
        }
    }
}

/// A switch tile from the Extras tab.
struct Tile5: View {
    let icon: String, name: String
    @Binding var on: Bool
    var wide = false
    var body: some View {
        Button { on.toggle() } label: {
            HStack(spacing: 0) {
                Ic(icon)
                Text(name).font(Type5.sans(13)).foregroundStyle(.white).padding(.leading, 12).lineLimit(1)
                Spacer(minLength: 6)
                ZStack(alignment: on ? .trailing : .leading) {
                    Capsule().fill(on ? Color.amber : Color.track).frame(width: 44, height: 26)
                    Circle().fill(.white).frame(width: 20, height: 20).padding(3)
                }
                .animation(.easeOut(duration: 0.15), value: on)
            }
            .padding(.leading, 14).padding(.trailing, 12)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.k2))
        }
        .buttonStyle(Press5())
        .accessibilityAddTraits(.isToggle).accessibilityValue(on ? "on" : "off")
    }
}
