import SwiftUI
import UIKit

// MARK: - Apple Design Motion & Haptics

enum AppleMotion {
    static let standard = Animation.spring(response: 0.32, dampingFraction: 1.0)
    static let press = Animation.spring(response: 0.24, dampingFraction: 0.82)
}

enum TactileHaptic {
    static func selection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func lightImpact() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}

struct TactilePressButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.965

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1.0)
            .animation(AppleMotion.press, value: configuration.isPressed)
    }
}

// MARK: - Native iOS 26 / iOS 27 Liquid Glass Helpers

extension View {
    func nativeLiquidGlass<S: Shape>(in shape: S) -> some View {
        self.glassEffect(.regular.interactive(), in: shape)
    }

    func liquidSheetBackground() -> some View {
        self.presentationBackground(.regularMaterial)
    }
}
