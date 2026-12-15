import SwiftUI

/// Liquid Glass on macOS 26+, with a quiet flat fallback for macOS 15.
enum GlassSupport {
    static var available: Bool {
        if #available(macOS 26.0, *) { return true }
        return false
    }
}

extension View {
    @ViewBuilder
    func liveGlassButtonStyle(prominent: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            if prominent { self.buttonStyle(.glassProminent) }
            else { self.buttonStyle(.glass) }
        } else {
            if prominent { self.buttonStyle(.borderedProminent) }
            else { self.buttonStyle(.bordered) }
        }
    }

    @ViewBuilder
    func liveGlassSurface(cornerRadius: CGFloat, interactive: Bool = true) -> some View {
        if #available(macOS 26.0, *) {
            if interactive {
                self.glassEffect(.regular.interactive(), in: .rect(cornerRadius: cornerRadius))
            } else {
                self.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
            }
        } else {
            self.background(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Color.white.opacity(0.07)))
        }
    }

    @ViewBuilder
    func liveGlassCapsule(interactive: Bool = true) -> some View {
        if #available(macOS 26.0, *) {
            if interactive { self.glassEffect(.regular.interactive(), in: .capsule) }
            else { self.glassEffect(.regular, in: .capsule) }
        } else {
            self.background(Capsule().fill(Color.white.opacity(0.07)))
        }
    }
}
