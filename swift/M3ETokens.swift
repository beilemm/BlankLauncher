import SwiftUI
import UIKit

/// Material 3 Expressive design tokens (baseline purple scheme).
enum M3 {
    enum Color {
        private static func role(_ light: UInt32, _ dark: UInt32) -> SwiftUI.Color {
            SwiftUI.Color(UIColor { t in
                let v = t.userInterfaceStyle == .dark ? dark : light
                return UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                               blue: CGFloat(v & 0xFF) / 255, alpha: 1)
            })
        }
        static let primary = role(0x6750A4, 0xD0BCFF)
        static let onPrimary = role(0xFFFFFF, 0x381E72)
        static let primaryContainer = role(0xEADDFF, 0x4F378B)
        static let onPrimaryContainer = role(0x4F378B, 0xEADDFF)
        static let secondaryContainer = role(0xE8DEF8, 0x4A4458)
        static let onSecondaryContainer = role(0x4A4458, 0xE8DEF8)
        static let tertiaryContainer = role(0xFFD8E4, 0x633B48)
        static let onTertiaryContainer = role(0x633B48, 0xFFD8E4)
        static let surface = role(0xFEF7FF, 0x141218)
        static let surfaceContainer = role(0xF3EDF7, 0x211F26)
        static let surfaceContainerHigh = role(0xECE6F0, 0x2B2930)
        static let onSurface = role(0x1D1B20, 0xE6E0E9)
        static let onSurfaceVariant = role(0x49454F, 0xCAC4D0)
    }

    enum Shape {
        static let extraSmall: CGFloat = 4, small: CGFloat = 8, medium: CGFloat = 12, large: CGFloat = 16
        static let largeIncreased: CGFloat = 20, extraLarge: CGFloat = 28
        static let extraLargeIncreased: CGFloat = 32, extraExtraLarge: CGFloat = 48, full: CGFloat = 999
    }

    enum Space {
        static let xs: CGFloat = 4, s: CGFloat = 8, m: CGFloat = 12, l: CGFloat = 16, xl: CGFloat = 24
    }

    /// Emphasized type scale, using the system rounded face.
    enum TypeScale {
        static let displaySmall = Font.system(size: 36, weight: .heavy, design: .rounded)
        static let headlineSmall = Font.system(size: 24, weight: .bold, design: .rounded)
        static let titleLarge = Font.system(size: 22, weight: .bold, design: .rounded)
        static let titleMedium = Font.system(size: 16, weight: .semibold, design: .rounded)
        static let bodyMedium = Font.system(size: 14, design: .rounded)
        static let labelLarge = Font.system(size: 14, weight: .semibold, design: .rounded)
    }

    /// Expressive motion scheme: spatial springs overshoot, effects springs do not.
    enum Motion {
        private static func spring(_ stiffness: Double, _ ratio: Double) -> Animation {
            .interpolatingSpring(mass: 1, stiffness: stiffness, damping: 2 * ratio * stiffness.squareRoot())
        }
        static let spatialFast = spring(800, 0.6)
        static let spatialDefault = spring(380, 0.8)
        static let spatialSlow = spring(200, 0.8)
        static let effectsDefault = spring(1600, 1)
    }
}
