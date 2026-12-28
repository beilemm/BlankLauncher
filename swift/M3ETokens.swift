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
        static let names = ["Embermire", "Velvet Rose", "Mistwave", "Glacier", "Verdant Twilight", "Urban Ash", "Silent Forest Dawn", "Purple", "Periwinkle", "Custom"]
        private static let table: [[UInt32]] = [
            [0xA63A17, 0xFFB59E, 0xFFBBA8, 0x84260A, 0xFFF8F6, 0x1A110F, 0xFCEAE5, 0x271D1B],
            [0x8E4A5A, 0xFFB1C1, 0xFFD9DF, 0x723343, 0xFFF8F7, 0x191112, 0xFBEAEC, 0x261D1E],
            [0x39608F, 0xA3C9FE, 0xD3E4FF, 0x1F4876, 0xF8F9FF, 0x111318, 0xECEDF4, 0x1D2024],
            [0x00687A, 0x84D2E6, 0xABEDFF, 0x004E5C, 0xF5FAFC, 0x0F1416, 0xE9EFF1, 0x1B2022],
            [0x4C662B, 0xB1D18A, 0xCDEDA3, 0x354E16, 0xF9FAEF, 0x12140E, 0xEEEFE3, 0x1E201A],
            [0x5C5F62, 0xC5C6CA, 0xE1E2E6, 0x44474A, 0xFAF9FA, 0x121315, 0xEEEDEF, 0x1F2022],
            [0x2E6A4F, 0x96D5B4, 0xB1F1CF, 0x0F5138, 0xF5FBF4, 0x0F1511, 0xE9EFE9, 0x1B211D],
            [0x6750A4, 0xD0BCFF, 0xEADDFF, 0x4F378B, 0xFEF7FF, 0x141218, 0xF3EDF7, 0x211F26],
            [0x4D57A9, 0xBAC3FF, 0xDEE0FF, 0x343F8F, 0xFBF8FF, 0x1C1B20, 0xEFECF5, 0x2E2D34],
        ]
        private static func mix(_ a: UInt32, _ b: UInt32, _ t: Double) -> UInt32 {
            [16, 8, 0].reduce(UInt32(0)) { out, shift in
                let x = Double((a >> UInt32(shift)) & 0xFF), y = Double((b >> UInt32(shift)) & 0xFF)
                return out | (UInt32(x + (y - x) * t) << UInt32(shift))
            }
        }
        private static var p: [UInt32] {
            let i = UserDefaults.standard.object(forKey: "blank.theme") as? Int ?? 8
            if i == table.count {
                let c = UInt32(truncatingIfNeeded: UserDefaults.standard.object(forKey: "blank.custom") as? Int ?? 0x4D57A9)
                return [c, mix(c, 0xFFFFFF, 0.6), mix(c, 0xFFFFFF, 0.8), mix(c, 0, 0.4),
                        mix(c, 0xFFFFFF, 0.97), mix(c, 0x121214, 0.94), mix(c, 0xFFFFFF, 0.92), mix(c, 0x222226, 0.9)]
            }
            return table[min(max(i, 0), table.count - 1)]
        }
        static var primary: SwiftUI.Color { role(p[0], p[1]) }
        static var onPrimary: SwiftUI.Color { role(0xFFFFFF, p[3]) }
        static var primaryContainer: SwiftUI.Color { role(p[2], p[3]) }
        static var onPrimaryContainer: SwiftUI.Color { role(p[3], p[2]) }
        static var secondaryContainer: SwiftUI.Color { primaryContainer }
        static var onSecondaryContainer: SwiftUI.Color { onPrimaryContainer }
        static var tertiaryContainer: SwiftUI.Color { primaryContainer }
        static var onTertiaryContainer: SwiftUI.Color { onPrimaryContainer }
        static var surface: SwiftUI.Color { role(p[4], p[5]) }
        static var surfaceContainer: SwiftUI.Color { role(p[6], p[7]) }
        static var surfaceContainerHigh: SwiftUI.Color { surfaceContainer }
        static var card: SwiftUI.Color {
            guard UserDefaults.standard.bool(forKey: "blank.hasbackground") else { return surfaceContainer }
            return surfaceContainer.opacity(UserDefaults.standard.object(forKey: "blank.opacity") as? Double ?? 0.8)
        }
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
                .speed(UserDefaults.standard.object(forKey: "blank.speed") as? Double ?? 1)
        }
        static var spatialFast: Animation { spring(800, 0.6) }
        static var spatialDefault: Animation { spring(380, 0.8) }
        static var spatialSlow: Animation { spring(200, 0.8) }
        static var effectsDefault: Animation { spring(1600, 1) }
    }
}
