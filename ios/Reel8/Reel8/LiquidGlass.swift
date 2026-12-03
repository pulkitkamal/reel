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
            .scaleEffect(configuration.isPressed ? 1.08 : 1)
            .brightness(configuration.isPressed ? 0.06 : 0)
            .animation(.spring(response: 0.28, dampingFraction: 0.6), value: configuration.isPressed)
    }
}
