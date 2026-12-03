import SwiftUI

/// Apple's Liquid Glass (iOS 26) on the controls. On an older iPhone, or when built with an older Xcode, frosted glass instead.
extension View {
    @ViewBuilder func glass<S: Shape>(_ shape: S, tint: Color? = nil, interactive: Bool = true) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.glassEffect(Self.glassKind(tint, interactive), in: shape)
        } else {
            self.background(.ultraThinMaterial, in: shape).overlay(shape.stroke(.white.opacity(0.14), lineWidth: 0.7))
        }
        #else
        self.background(.ultraThinMaterial, in: shape).overlay(shape.stroke(.white.opacity(0.14), lineWidth: 0.7))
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
