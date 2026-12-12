import SwiftUI

/// Apple's Liquid Glass, drawn the same on every iPhone so it always looks as the Camera app does on a dark screen:
/// a dark see-through body, a soft light from above, and bright crescents of light on the rounded ends.
struct LiquidGlass<S: InsettableShape>: View {
    var shape: S
    var strength: Double = 1          // 1 for a selected lens, less for a quiet track
    var body: some View {
        ZStack {
            shape.fill(.ultraThinMaterial).opacity(0.55 * strength)
            shape.fill(LinearGradient(colors: [.white.opacity(0.15 * strength), .white.opacity(0.05 * strength)], startPoint: .top, endPoint: .bottom))
            // the rim: light caught on the left and right ends, thinner along the top and bottom
            shape.strokeBorder(AngularGradient(stops: [
                .init(color: .white.opacity(0.10 * strength), location: 0.00),
                .init(color: .white.opacity(0.55 * strength), location: 0.12),
                .init(color: .white.opacity(0.08 * strength), location: 0.25),
                .init(color: .white.opacity(0.06 * strength), location: 0.38),
                .init(color: .white.opacity(0.42 * strength), location: 0.50),
                .init(color: .white.opacity(0.10 * strength), location: 0.62),
                .init(color: .white.opacity(0.05 * strength), location: 0.75),
                .init(color: .white.opacity(0.10 * strength), location: 1.00)], center: .center, angle: .degrees(180)), lineWidth: 1.1)
            // a fine bright line just inside the top edge
            shape.inset(by: 1.2).strokeBorder(LinearGradient(colors: [.white.opacity(0.22 * strength), .clear], startPoint: .top, endPoint: .center), lineWidth: 0.6)
        }
        .compositingGroup()
        .shadow(color: .black.opacity(0.45 * strength), radius: 8, y: 3)
    }
}

extension View {
    /// Glass behind a control. On iOS 26 the system's own Liquid Glass (which bends the picture behind it); otherwise the drawn glass.
    @ViewBuilder func glass<S: InsettableShape>(_ shape: S, tint: Color? = nil, interactive: Bool = true) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.glassEffect(Self.glassKind(tint, interactive), in: shape)
        } else {
            self.background(LiquidGlass(shape: shape, strength: 0.8))
        }
        #else
        self.background(LiquidGlass(shape: shape, strength: 0.8))
        #endif
    }
}

#if compiler(>=6.2)
@available(iOS 26.0, *)
extension View {
    fileprivate static func glassKind(_ tint: Color?, _ interactive: Bool) -> Glass {
        var g = Glass.regular
        if let tint { g = g.tint(tint) }
        if interactive { g = g.interactive() }
        return g
    }
}
#endif

/// A press that swells the control a little, as Liquid Glass does under a finger.
struct GlassPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)                    // squashes under the thumb (3 Dec)
            .brightness(configuration.isPressed ? 0.06 : 0)
            .animation(.spring(response: 0.3, dampingFraction: 0.5), value: configuration.isPressed)   // and springs back past full size
    }
}

/// Reel 8's colours and type, from Pulkit's Figma file (3 Dec). Apple's own fonts stand in for Fjalla One, Outfit and Inclusive Sans.
enum R8 {
    static let text = Color(red: 0xF6 / 255.0, green: 0xEC / 255.0, blue: 0xD8 / 255.0)       // Reel 8/Text  #F6ECD8
    static let accent = Color(red: 1, green: 0x8E / 255.0, blue: 0x04 / 255.0)                 // Reel 8/Accent #FF8E04
    static let track = Color(red: 0x48 / 255.0, green: 0x48 / 255.0, blue: 0x4C / 255.0)       // Reel 8/Track  #48484C
    static let group = Color(red: 24 / 255.0, green: 24 / 255.0, blue: 24 / 255.0).opacity(0.73)   // the dark pill behind a set of buttons
    static let shutterRing = Color(red: 61 / 255.0, green: 61 / 255.0, blue: 61 / 255.0).opacity(0.73)
    static let outline = Color(red: 39 / 255.0, green: 39 / 255.0, blue: 39 / 255.0).opacity(0.97)
    /// Apple's own type (San Francisco) in Apple's text styles, so it reads and scales like the system apps.
    static let body = Font.footnote                                  // 13, for film names, zoom, shape
    static let bodyKern: CGFloat = 0                                 // San Francisco's own spacing
    static let small = Font.caption2                                 // 11
    static let b1 = Font.caption2                                    // 11, "fps"
    static let speed = Font.subheadline.weight(.semibold)            // 15, "18"
}

/// The selected button. On iOS 26: Apple's own Liquid Glass, lightly tinted and alive under the finger, bending whatever is
/// behind it. Before iOS 26: Figma's rgba(178,178,178,0.2) pill with light on its rim.
struct SelectedGlass: View {
    var body: some View {
        SelectedPill()          // drawn to the Figma frame (3 Dec)
    }
}

/// Glass pieces that sit near each other, grouped as Apple asks, so their glass reads as one material and can melt together.
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat = 8
    @ViewBuilder var content: Content
    // (4 Dec) Apple's container drew its glass over our icons and words (they vanished), because our glass sits behind
    // the content, not on it. So the pieces are simply laid out; no container.
    var body: some View { content }
}

extension R8 {
    /// True when this build has Apple's Liquid Glass (built with Xcode 26 and running on iOS 26).
    static var realGlass: Bool {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { return true }
        #endif
        return false
    }
}

struct DrawnSelectedGlass: View {
    var body: some View {
        ZStack {
            Capsule().fill(Color(white: 178 / 255.0).opacity(0.2))
            Capsule().strokeBorder(AngularGradient(stops: [
                .init(color: .white.opacity(0.06), location: 0.00),
                .init(color: .white.opacity(0.42), location: 0.12),
                .init(color: .white.opacity(0.05), location: 0.25),
                .init(color: .white.opacity(0.04), location: 0.38),
                .init(color: .white.opacity(0.32), location: 0.50),
                .init(color: .white.opacity(0.06), location: 0.62),
                .init(color: .white.opacity(0.03), location: 0.75),
                .init(color: .white.opacity(0.06), location: 1.00)], center: .center, angle: .degrees(180)), lineWidth: 1)
            Capsule().inset(by: 1.2).strokeBorder(LinearGradient(colors: [.white.opacity(0.16), .clear], startPoint: .top, endPoint: .center), lineWidth: 0.6)
        }
        .compositingGroup()
    }
}

extension View {
    /// Apple's glass behind this view, in any shape (used for the film strip's lens, which moves and changes width).
    /// The view itself stays on top of its glass. Without Apple's glass, nothing is added.
    @ViewBuilder func glassBehind<S: Shape>(_ shape: S, tint: Color? = nil) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { self.glassEffect(.clear.interactive(), in: shape) } else { self }
        #else
        self
        #endif
    }
}

extension R8 {
    /// Pulkit's Figma glass for the back pills: fill #181818 at 50%.
    static let glassFill = Color(red: 0x18 / 255.0, green: 0x18 / 255.0, blue: 0x18 / 255.0).opacity(0.5)
    /// The selected pill: fill #B2B2B2 at 20%, same glass and light.
    static let selectedFill = Color(red: 0xB2 / 255.0, green: 0xB2 / 255.0, blue: 0xB2 / 255.0).opacity(0.2)
}

/// The light on a glass edge, as the Figma's glass (light at −45°, 80%): bright where the light strikes the top-left edge,
/// and caught again on the far bottom-right edge, fading out along the sides.
struct GlassRim<S: InsettableShape>: View {
    var shape: S
    var strength: Double = 0.8
    var body: some View {
        shape.strokeBorder(LinearGradient(stops: [
            .init(color: .white.opacity(0.85 * strength), location: 0.0),
            .init(color: .white.opacity(0.18 * strength), location: 0.22),
            .init(color: .white.opacity(0.0), location: 0.45),
            .init(color: .white.opacity(0.0), location: 0.6),
            .init(color: .white.opacity(0.22 * strength), location: 0.82),
            .init(color: .white.opacity(0.55 * strength), location: 1.0)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
        .allowsHitTesting(false)
    }
}

extension View {
    /// (7 Dec, Pulkit's 2B: "without the fill") the glass only where wanted: the ways-to-shoot strip sits straight on black
    @ViewBuilder func containerGlass<S: InsettableShape>(_ shape: S, when on: Bool) -> some View {
        if on { containerGlass(shape) } else { self }
    }
    /// A back pill or button in the Figma's glass: Apple's glass tinted #181818 at 50%, with the light on its rim.
    func containerGlass<S: InsettableShape>(_ shape: S) -> some View {
        // Apple's plain Liquid Glass, as the Camera app's buttons (no tint, no drawn light); the drawn Figma pill before iOS 26
        Group {
            // (5 Dec, Pulkit: "I want liquid glass to be there. Consistent... everywhere") one glass for the whole app: Apple's own
            // Liquid Glass, lightly tinted, with nothing painted over it and no drawn outline. The same call as barGlass, so a
            // button on black and a button on the picture are the same thing.
            if R8.realGlass { self.background { R8GlassBase(shape: shape) } } else { self.background(BackPill(shape: shape)) }   // glass behind, so a selected pill on it can swell past its edge without being cut
        }
    }
}

/// The Figma's back pill, drawn to its pixels: #181818 at 80% (so #131313 over black), a faint light on the top-left edge,
/// a brighter catch on the bottom-right edge, and a soft lighter band just inside the edge (the glass's depth).
struct BackPill<S: InsettableShape>: View {
    var shape: S
    var body: some View {
        ZStack {
            shape.fill(Color(red: 0x18 / 255.0, green: 0x18 / 255.0, blue: 0x18 / 255.0).opacity(0.8))
            shape.strokeBorder(Color.white.opacity(0.05), lineWidth: 5).blur(radius: 3).clipShape(shape)
            shape.strokeBorder(LinearGradient(stops: [
                .init(color: .white.opacity(0.12), location: 0.0),
                .init(color: .white.opacity(0.04), location: 0.3),
                .init(color: .clear, location: 0.5),
                .init(color: .white.opacity(0.06), location: 0.75),
                .init(color: .white.opacity(0.30), location: 1.0)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
        }
        .allowsHitTesting(false)
    }
}

/// The Figma's selected pill: grey that lightens from top-left (#242424) to bottom-right (#313131), a bright light curving
/// along the top-left edge, a softer one at the bottom-right, and a dark shadow lifting it off the back pill.
struct SelectedPill: View {
    var body: some View {
        ZStack {
            Capsule().fill(LinearGradient(colors: [Color(white: 36 / 255.0), Color(white: 50 / 255.0)], startPoint: .topLeading, endPoint: .bottomTrailing))
            Capsule().strokeBorder(LinearGradient(stops: [
                .init(color: .white.opacity(0.48), location: 0.0),
                .init(color: .white.opacity(0.16), location: 0.28),
                .init(color: .clear, location: 0.5),
                .init(color: .white.opacity(0.10), location: 0.78),
                .init(color: .white.opacity(0.34), location: 1.0)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2)
        }
        .compositingGroup()
        .shadow(color: .black.opacity(0.55), radius: 4, x: 0, y: 1)
        .allowsHitTesting(false)
    }
}

/// The Camera app's lens: Apple's clear Liquid Glass laid OVER the selected item, so the text under it shows through
/// and bends at the lens's rim. Before iOS 26 (or an older Xcode), the drawn Figma pill sits behind instead.
extension View {
    @ViewBuilder func selectedLens() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.glassEffect(.clear.interactive(), in: Capsule())       // the text sits on its own clear glass
        } else { self.background(SelectedPill()) }
        #else
        self.background(SelectedPill())
        #endif
    }
}

struct LensOnly: View {
    var drawn = false                      // true over the live picture: the same look, drawn, so it costs nothing each frame
    /// (12 Dec, Pulkit: "the selected pill in the zoom slider should have glass") a lens with no glass pill under it (the zoom,
    /// now bare) is Apple's own Liquid Glass; one sitting on a glass pill stays drawn, as Apple asks not to lay glass on glass
    var real = false
    @AppStorage("glassDark") private var dark = 0.3      // the quick-settings buttons' own tint setting
    var body: some View {
        // (4 Dec) always drawn: Apple asks not to lay glass on glass, and the lens always sits on a glass pill
        if real { live } else { DrawnGlass(shape: Capsule(), fill: R8.selectedPillColour, bright: true) }
    }
    @ViewBuilder private var live: some View {
        #if compiler(>=6.2)
        // frosted and lightly darkened, so an orange name on it reads over any picture (clear glass took on the picture's colour)
        // (12 Dec 10:11, Pulkit: "liquid glass like we have on the quick setting on the zoom pill") the same glass and tint as the
        // quick-settings buttons (BarGlassMod), in place of the brown selected-pill tint
        // (12 Dec 10:16, Pulkit: "zoom pill should be clear glass") tried; (10:51) "zoom pill was better dark": back to the
        // quick-settings buttons' dark glass
        if #available(iOS 26.0, *) { Color.clear.glassEffect(.regular.tint(R8.backPillColour.opacity(dark)).interactive(), in: Capsule()).allowsHitTesting(false) }
        else { SelectedPill() }
        #else
        SelectedPill()
        #endif
    }
}


/// The one lens used everywhere a choice is made (film strip, zoom, video or photo), as Apple's own (3 Dec):
/// what is under it is magnified a touch and bent at its rim; with a finger on it, it swells, bends harder and
/// splits the light at its rim into a faint rainbow. centre and half size in the view's own points.
extension View {
    func r8Lens(centre: CGPoint, half: CGSize, press: CGFloat) -> some View {
        self.layerEffect(ShaderLibrary.r8Lens(.float4(Float(centre.x), Float(centre.y), Float(half.width), Float(half.height)),
                                              .float(9), .float(Float(press))),
                         maxSampleOffset: CGSize(width: 24, height: 24))
    }
}

/// The lens's glass body, swelling with the press as the bend does.
struct LensBody: View {
    var press: CGFloat
    var real = false
    var body: some View {
        LensOnly(real: real).scaleEffect(x: 1 + 0.12 * press, y: 1 + 0.32 * press)
    }
}


extension R8 {
    /// Pulkit's colours from the UI editor (3 Dec 14:21): back pills #121212, selected pill #3F2608 — laid on Apple's glass.
    static let backPillColour = Color(red: 0x12 / 255.0, green: 0x12 / 255.0, blue: 0x12 / 255.0).opacity(0.85)
    static let selectedPillColour = Color(red: 0x3F / 255.0, green: 0x26 / 255.0, blue: 0x08 / 255.0).opacity(0.85)
}


/// Glass drawn by hand for things sitting on the live picture (3 Dec): Pulkit's colour, a light on the rim and a soft shadow.
/// It looks like the real glass but does not re-sample the moving picture every frame, so it keeps the camera smooth.
struct DrawnGlass<S: InsettableShape>: View {
    var shape: S
    var fill: Color
    var bright = false
    var body: some View {
        ZStack {
            shape.fill(fill)
            shape.strokeBorder(LinearGradient(stops: [
                .init(color: .white.opacity(bright ? 0.40 : 0.22), location: 0.0),
                .init(color: .white.opacity(bright ? 0.12 : 0.06), location: 0.3),
                .init(color: .clear, location: 0.5),
                .init(color: .white.opacity(bright ? 0.10 : 0.06), location: 0.75),
                .init(color: .white.opacity(bright ? 0.32 : 0.24), location: 1.0)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
        }
        .compositingGroup()
        .shadow(color: .black.opacity(0.35), radius: 4, y: 1)
        .allowsHitTesting(false)
    }
}


extension View {
    /// (4 Dec, from Apple's Liquid Glass guide) The floating bar's glass: only lightly tinted, so what scrolls under it shows through.
    func barGlass<S: InsettableShape>(_ shape: S) -> some View { modifier(BarGlassMod(shape: shape)) }
    fileprivate func barGlassPlain<S: InsettableShape>(_ shape: S) -> some View {
        Group {
            // (4 Dec, Pulkit: "No Liquid Glass?") real glass with only a light tint and nothing painted over it, so what is under it shows through and bends
            if R8.realGlass { self.background { R8GlassBase(shape: shape) } } else { self.background(BackPill(shape: shape)) }
        }
    }
    /// A bar floating at the foot of a scrolling list. On iOS 26, Apple's own bar: the list runs under it and softens there.
    @ViewBuilder func floatingBar<B: View>(@ViewBuilder _ bar: () -> B) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { self.safeAreaBar(edge: .bottom, spacing: 0) { bar() } }
        else { self.safeAreaInset(edge: .bottom, spacing: 0) { bar() } }
        #else
        self.safeAreaInset(edge: .bottom, spacing: 0) { bar() }
        #endif
    }
}

extension R8 {
    /// (4 Dec, from Pulkit's editor: "Glass: how light 6%") the pills read as dark grey, not pure black, on the black screen
}


/// (6 Dec, Pulkit) one material for every pill, round button and readout, chosen in Settings › Wear › Buttons:
/// 0 glass (as it was, and the default): Apple's glass, lightly tinted; 1 liquid: clear, unfrosted glass, tinted;
/// 2 solid: a dark base under the glass, the same over any picture. Darkness sets how much dark is in it (0.3 as it was).
struct R8GlassBase<S: InsettableShape>: View {
    var shape: S
    var style: Int? = nil                      // a preview in Settings shows one look whatever is chosen
    var dark: Double? = nil
    @AppStorage("glassStyle") private var chosen = 0
    @AppStorage("glassDark") private var chosenDark = 0.3
    @Environment(\.r8Morph) private var morph
    var body: some View {
        let st = style ?? chosen, d = dark ?? chosenDark
        ZStack {
            switch st {
            case 1: Color.clear.liquidGlass(shape, tint: R8.backPillColour.opacity(d))
            case 2:
                shape.fill(R8.backPillColour.opacity(0.55 + 0.45 * d))
                Color.clear.glass(shape, tint: R8.backPillColour.opacity(0.3))
            default: Color.clear.glass(shape, tint: R8.backPillColour.opacity(d))
            }
        }
        .allowsHitTesting(false)
    }
}

extension View {
    /// Apple's clear (unfrosted) Liquid Glass, tinted dark; before iOS 26, the drawn dark pill.
    /// (10 Dec, Pulkit: "liquid glass on top of this... the glass fill on the back can come on foreground") clear glass laid
    /// over what is drawn under it, so the glass bends and edges it. Before iOS 26: the usual glass behind, as it was.
    @ViewBuilder func clearGlassOver<S: InsettableShape>(_ shape: S) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { self.overlay { Color.clear.glassEffect(.clear.interactive(), in: shape).allowsHitTesting(false) } }
        else { self.containerGlass(shape) }
        #else
        self.containerGlass(shape)
        #endif
    }
    @ViewBuilder func liquidGlass<S: InsettableShape>(_ shape: S, tint: Color) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { self.glassEffect(.clear.tint(tint).interactive(), in: shape) }
        else { self.background(BackPill(shape: shape)) }
        #else
        self.background(BackPill(shape: shape))
        #endif
    }
}



/// (7 Dec) Tells when a finger touches the screen anywhere, and when it lifts, without taking part: a recogniser on the
/// window that never cancels, delays or competes with any other touch.
struct TouchWatcher: UIViewRepresentable {
    let touch: (Bool) -> Void          // true as a finger goes down, false as it lifts

    func makeUIView(context: Context) -> Host { Host(watcher: context.coordinator) }
    func updateUIView(_ v: Host, context: Context) { context.coordinator.touch = touch }
    func makeCoordinator() -> Watcher { Watcher(touch: touch) }

    final class Watcher: NSObject, UIGestureRecognizerDelegate {
        var touch: (Bool) -> Void
        init(touch: @escaping (Bool) -> Void) { self.touch = touch }
        @objc func seen(_ g: UILongPressGestureRecognizer) {
            switch g.state {
            case .began: touch(true)
            case .ended, .cancelled, .failed: touch(false)
            default: break
            }
        }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { false }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRequireFailureOf other: UIGestureRecognizer) -> Bool { false }
    }

    final class Host: UIView {
        let watcher: Watcher
        private var added: UILongPressGestureRecognizer?
        init(watcher: Watcher) { self.watcher = watcher; super.init(frame: .zero); isUserInteractionEnabled = false }
        required init?(coder: NSCoder) { fatalError() }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let a = added { a.view?.removeGestureRecognizer(a); added = nil }
            guard let w = window else { return }
            let g = UILongPressGestureRecognizer(target: watcher, action: #selector(Watcher.seen(_:)))
            g.minimumPressDuration = 0
            g.allowableMovement = .greatestFiniteMagnitude
            g.cancelsTouchesInView = false
            g.delaysTouchesBegan = false
            g.delaysTouchesEnded = false
            g.delegate = watcher
            w.addGestureRecognizer(g)
            added = g
        }
    }
}

// MARK: - (7 Dec, Pulkit's screen recording of Apple's menu: "why can't we have smooth animations like this?")
// Glass that morphs: buttons inside one R8MorphGroup, each with its own id, melt into one another as they appear and
// go (the folded aperture button grows into the side stack, the flash button stretches into its three choices).
// iOS 26 only; before it, the views simply fade as they did.
struct R8MorphKey: EnvironmentKey { static let defaultValue: R8Morph? = nil }
struct R8Morph { let id: String; let ns: Namespace.ID }
extension EnvironmentValues {
    var r8Morph: R8Morph? { get { self[R8MorphKey.self] } set { self[R8MorphKey.self] = newValue } }
}
extension View {
    /// gives the glass drawn inside this view (R8GlassBase) an identity, so it morphs with the glass it replaces
    func morph(_ id: String, _ ns: Namespace.ID) -> some View { environment(\.r8Morph, R8Morph(id: id, ns: ns)) }
    @ViewBuilder func r8MorphID(_ m: R8Morph?) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), let m { self.glassEffectID(m.id, in: m.ns) } else { self }
        #else
        self
        #endif
    }
}
extension R8 {
    /// (10 Dec, Pulkit: "i want visual consistency... why are other pills lighter... keep them light on viewfinder. all
    /// the icons") off. The side buttons had their own way of wearing glass (on the button itself, inside a glass group,
    /// so they could grow out of one another), and iOS draws that glass dark under light icons. The zoom pill wears the
    /// plain glass behind it and stays light. With this off every button on the picture wears the zoom pill's glass;
    /// the side buttons fade in instead of growing out of the folded one.
    static let morphOn = false
}

struct R8MorphGroup<C: View>: View {
    var spacing: CGFloat = 8
    @ViewBuilder var content: () -> C
    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), R8.morphOn { GlassEffectContainer(spacing: spacing) { content() } } else { content() }
        #else
        content()
        #endif
    }
}

/// (7 Dec, the morph's first try left the side buttons as empty discs: glass drawn behind a control, inside a glass
/// container, is lifted above the icon) a control that morphs carries its glass on itself, Apple's way, so the icon
/// stays on top; every other control keeps the glass behind it as before.
/// (12 Dec, Pulkit: the zoom pill "the same treatment" as the quick settings) the quick-settings buttons' glass, for a
/// view that is not one of the morphing buttons: Apple's glass with the same dark tint (the glassDark setting)
private struct QuickGlassMod<S: InsettableShape>: ViewModifier {
    let shape: S
    @AppStorage("glassDark") private var dark = 0.3
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), R8.realGlass {
            content.glassEffect(Glass.regular.tint(R8.backPillColour.opacity(dark)).interactive(), in: shape)
        } else {
            content.barGlassPlain(shape)
        }
        #else
        content.barGlassPlain(shape)
        #endif
    }
}
extension View {
    func quickGlass<S: InsettableShape>(_ shape: S) -> some View { modifier(QuickGlassMod(shape: shape)) }
}

private struct BarGlassMod<S: InsettableShape>: ViewModifier {
    let shape: S
    @Environment(\.r8Morph) private var morph
    @AppStorage("glassDark") private var dark = 0.3
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), R8.realGlass, R8.morphOn, let m = morph {
            content.glassEffect(Glass.regular.tint(R8.backPillColour.opacity(dark)).interactive(), in: shape)
                .glassEffectID(m.id, in: m.ns)
        } else {
            content.barGlassPlain(shape)
        }
        #else
        content.barGlassPlain(shape)
        #endif
    }
}
