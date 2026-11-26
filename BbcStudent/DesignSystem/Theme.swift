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

        // Editorial Light & Dark surfaces (Design 1: Bbc Editorial)
        static let canvas = adaptive(light: 0xFFFFFF, dark: 0x0A0B0F)
        static let surface = adaptive(light: 0xF8F8F8, dark: 0x15171F)
        static let surfaceSubtle = adaptive(light: 0xEFEFF4, dark: 0x1E212D)
        static let border = adaptive(light: 0x14181F, dark: 0xFFFFFF, lightAlpha: 0.08, darkAlpha: 0.08)

        // Authentic SBB timetable tag colors
        static let sbbRed = Color(red: 235.0 / 255.0, green: 0.0, blue: 0.0)
        static let sbbSBahnDark = adaptive(light: 0x11131A, dark: 0x222733)

        // Ink hierarchy
        static let inkPrimary = adaptive(light: 0x14181F, dark: 0xF0F2F6)
        static let inkSecondary = adaptive(light: 0x525B66, dark: 0x9EA8B5)
        static let inkTertiary = adaptive(light: 0x7C8591, dark: 0x6F7A88)

        private static func adaptive(
            light: UInt32,
            dark: UInt32,
            lightAlpha: CGFloat = 1.0,
            darkAlpha: CGFloat = 1.0
        ) -> Color {
            Color(
                uiColor: UIColor { traits in
                    traits.userInterfaceStyle == .dark
                        ? uiColor(hex: dark, alpha: darkAlpha)
                        : uiColor(hex: light, alpha: lightAlpha)
                }
            )
        }

        private static func uiColor(hex: UInt32, alpha: CGFloat = 1.0) -> UIColor {
            let red = CGFloat((hex >> 16) & 0xFF) / 255.0
            let green = CGFloat((hex >> 8) & 0xFF) / 255.0
            let blue = CGFloat(hex & 0xFF) / 255.0
            return UIColor(red: red, green: green, blue: blue, alpha: alpha)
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
        static let container: CGFloat = 20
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

/// Primary pill button style featuring the official berufsbildungscenter.ch brand gradient (#302683 -> #AF1280).
struct BBCPrimaryButtonStyle: ButtonStyle {
    var isDestructive: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        PrimaryButtonBody(configuration: configuration, isDestructive: isDestructive)
    }

    private struct PrimaryButtonBody: View {
        let configuration: Configuration
        let isDestructive: Bool
        @Environment(\.isEnabled) private var isEnabled

        private static let editorialGradient = LinearGradient(
            colors: [
                Color(red: 48.0 / 255.0, green: 38.0 / 255.0, blue: 131.0 / 255.0),
                Color(red: 175.0 / 255.0, green: 18.0 / 255.0, blue: 128.0 / 255.0)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )

        var body: some View {
            configuration.label
                .font(BBCTypography.controlLabel)
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .padding(.horizontal, BBCTheme.Spacing.lg)
                .background {
                    if isDestructive {
                        Capsule()
                            .fill(BBCTheme.Colors.critical)
                    } else {
                        Capsule()
                            .fill(Self.editorialGradient)
                    }
                }
                .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1.0) : 0.45)
        }
    }
}

/// Secondary hairline-bordered pill action button style.
struct BBCSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(BBCTypography.controlLabel)
            .foregroundStyle(BBCTheme.Colors.inkPrimary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .padding(.horizontal, BBCTheme.Spacing.lg)
            .background(
                Capsule()
                    .fill(configuration.isPressed ? BBCTheme.Colors.surfaceSubtle : BBCTheme.Colors.surface)
            )
            .overlay(
                Capsule()
                    .stroke(BBCTheme.Colors.border, lineWidth: BBCTheme.Border.hairline)
            )
    }
}
