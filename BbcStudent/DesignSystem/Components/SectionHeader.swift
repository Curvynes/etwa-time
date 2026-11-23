import SwiftUI

/// Consistent section header combining a restrained institutional heading with optional count or action.
struct SectionHeader<Trailing: View>: View {
    let title: String
    let subtitle: String?
    private let trailing: Trailing

    init(
        _ title: String,
        subtitle: String? = nil,
        @ViewBuilder trailing: () -> Trailing = { EmptyView() }
    ) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: BBCTheme.Spacing.xs) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(BBCTypography.sectionTitle)
                    .foregroundStyle(BBCTheme.Colors.inkPrimary)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(BBCTypography.caption)
                        .foregroundStyle(BBCTheme.Colors.inkSecondary)
                }
            }

            Spacer(minLength: BBCTheme.Spacing.xs)
            trailing
        }
    }
}
