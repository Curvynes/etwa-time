import SwiftUI

/// Inline status strip communicating offline mode, cached data timestamps, or sync errors.
struct StatusBanner: View {
    enum Severity {
        case info
        case warning
        case error

        var accent: Color {
            switch self {
            case .info: return BBCTheme.Colors.brandBlue
            case .warning: return BBCTheme.Colors.warning
            case .error: return BBCTheme.Colors.critical
            }
        }

        var iconName: String {
            switch self {
            case .info: return "clock"
            case .warning: return "wifi.slash"
            case .error: return "exclamationmark.triangle"
            }
        }
    }

    let severity: Severity
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .center, spacing: BBCTheme.Spacing.sm) {
            Image(systemName: severity.iconName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(severity.accent)

            Text(message)
                .font(BBCTypography.caption)
                .foregroundStyle(BBCTheme.Colors.inkPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(BBCTypography.captionBold)
                    .foregroundStyle(severity.accent)
            }
        }
        .padding(.horizontal, BBCTheme.Spacing.sm)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: BBCTheme.Radius.control, style: .continuous)
                .fill(severity.accent.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: BBCTheme.Radius.control, style: .continuous)
                .stroke(severity.accent.opacity(0.24), lineWidth: BBCTheme.Border.hairline)
        )
    }
}
