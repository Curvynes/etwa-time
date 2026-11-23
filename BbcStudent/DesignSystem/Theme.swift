import SwiftUI
import UIKit

/// Official BBC Brand Portal («Room to Grow») color tokens and purposeful 135° brand gradients,
/// adapted for native iOS 17 Light and Dark appearances.
enum BBCTheme {
    enum Colors {
        // Official BBC Grundfarben & Interior Palette
        static let brandPrimary = adaptive(light: 0x302683, dark: 0x8E84F5)
        static let brandBlue = adaptive(light: 0x2C67AE, dark: 0x5FAEE8)
        static let brandLightBlue = adaptive(light: 0x4FAEE6, dark: 0x70C2F2)
        static let mysticBlue = adaptive(light: 0x0069B4, dark: 0x4BA3E3)
        static let brandMagenta = adaptive(light: 0xAF1280, dark: 0xE673BF)
        static let victoryGreen = adaptive(light: 0x95C11E, dark: 0xA9D632)
        static let victoryDarkGreen = adaptive(light: 0x009640, dark: 0x4CD980)
        static let interiorBlue = adaptive(light: 0x0089B6, dark: 0x4DBAE0)
        static let interiorGreen = adaptive(light: 0x006B47, dark: 0x3BAE82)
        static let interiorRed = adaptive(light: 0xE8393B, dark: 0xF26B63)

        // Semantic status tokens
        static let positive = victoryDarkGreen
        static let warning = adaptive(light: 0xB25E09, dark: 0xF2A93B)
        static let critical = interiorRed

        // Soft, glare-free Light & Dark surfaces
        static let canvas = adaptive(light: 0xF4F5F8, dark: 0x0D0F14)
        static let surface = adaptive(light: 0xFFFFFF, dark: 0x161922)
        static let surfaceSubtle = adaptive(light: 0xF2F4F8, dark: 0x20242E)
        static let border = adaptive(light: 0xE6E9EF, dark: 0x2A303E)

        // Ink hierarchy
        static let inkPrimary = adaptive(light: 0x14181F, dark: 0xF0F2F6)
        static let inkSecondary = adaptive(light: 0x525B66, dark: 0x9EA8B5)
        static let inkTertiary = adaptive(light: 0x7C8591, dark: 0x6F7A88)

        private static func adaptive(light: UInt32, dark: UInt32) -> Color {
            Color(
                uiColor: UIColor { traits in
                    traits.userInterfaceStyle == .dark ? uiColor(hex: dark) : uiColor(hex: light)
                }
            )
        }

        private static func uiColor(hex: UInt32) -> UIColor {
            let red = CGFloat((hex >> 16) & 0xFF) / 255.0
            let green = CGFloat((hex >> 8) & 0xFF) / 255.0
            let blue = CGFloat(hex & 0xFF) / 255.0
            return UIColor(red: red, green: green, blue: blue, alpha: 1.0)
        }
    }

    enum Spacing {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 8
        static let sm: CGFloat = 12
        static let md: CGFloat = 16
        static let lg: CGFloat = 20
        static let xl: CGFloat = 24
    }

    enum Radius {
        static let pill: CGFloat = 999
        static let badge: CGFloat = 999
        static let control: CGFloat = 12
        static let container: CGFloat = 16
    }

    enum Border {
        static let hairline: CGFloat = 1
    }
}

/// Purposeful official BBC Brand Portal 135° gradients used to anchor primary views and course tiles.
enum BBCBrandGradient: CaseIterable {
    case mysticBlue
    case innovationBlue
    case victoryGreen
    case inspirationalPurple

    var linearGradient: LinearGradient {
        LinearGradient(
            colors: colors,
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var colors: [Color] {
        switch self {
        case .mysticBlue:
            return [Color(red: 0.0, green: 0.412, blue: 0.706), Color(red: 0.188, green: 0.149, blue: 0.537)]
        case .innovationBlue:
            return [Color(red: 0.310, green: 0.682, blue: 0.902), Color(red: 0.173, green: 0.404, blue: 0.682)]
        case .victoryGreen:
            return [Color(red: 0.0, green: 0.588, blue: 0.251), Color(red: 0.0, green: 0.420, blue: 0.278)]
        case .inspirationalPurple:
            return [Color(red: 0.686, green: 0.071, blue: 0.502), Color(red: 0.188, green: 0.149, blue: 0.514)]
        }
    }

    var solidAccent: Color {
        switch self {
        case .mysticBlue: return BBCTheme.Colors.mysticBlue
        case .innovationBlue: return BBCTheme.Colors.brandBlue
        case .victoryGreen: return BBCTheme.Colors.victoryDarkGreen
        case .inspirationalPurple: return BBCTheme.Colors.brandMagenta
        }
    }

    static func forCourseID(_ id: Int) -> BBCBrandGradient {
        let all = Self.allCases
        return all[abs(id) % all.count]
    }
}

/// Primary solid BBC indigo button style with clean rounded geometry.
struct BBCPrimaryButtonStyle: ButtonStyle {
    var isDestructive: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(BBCTypography.controlLabel)
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .padding(.horizontal, BBCTheme.Spacing.md)
            .background(
                RoundedRectangle(cornerRadius: BBCTheme.Radius.control, style: .continuous)
                    .fill(isDestructive ? BBCTheme.Colors.critical : BBCTheme.Colors.brandPrimary)
                    .opacity(configuration.isPressed ? 0.85 : 1.0)
            )
    }
}

/// Secondary hairline-bordered action button style.
struct BBCSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(BBCTypography.controlLabel)
            .foregroundStyle(BBCTheme.Colors.inkPrimary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .padding(.horizontal, BBCTheme.Spacing.md)
            .background(
                RoundedRectangle(cornerRadius: BBCTheme.Radius.control, style: .continuous)
                    .fill(configuration.isPressed ? BBCTheme.Colors.surfaceSubtle : BBCTheme.Colors.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: BBCTheme.Radius.control, style: .continuous)
                    .stroke(BBCTheme.Colors.border, lineWidth: BBCTheme.Border.hairline)
            )
    }
}
