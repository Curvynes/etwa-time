import SwiftUI

/// Restrained empty, unconnected, or error state container.
struct EmptyStateView: View {
    let iconName: String
    let title: String
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        SectionContainer {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.sm) {
                HStack(spacing: BBCTheme.Spacing.sm) {
                    Image(systemName: iconName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(BBCTheme.Colors.brandPrimary)
                        .frame(width: 32, height: 32)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(BBCTheme.Colors.surfaceSubtle)
                        )

                    Text(title)
                        .font(BBCTypography.sectionTitle)
                        .foregroundStyle(BBCTheme.Colors.inkPrimary)
                }

                Text(message)
                    .font(BBCTypography.body)
                    .foregroundStyle(BBCTheme.Colors.inkSecondary)

                if let actionTitle, let action {
                    Button(actionTitle, action: action)
                        .buttonStyle(BBCPrimaryButtonStyle())
                        .padding(.top, BBCTheme.Spacing.xxs)
                }
            }
        }
    }
}
