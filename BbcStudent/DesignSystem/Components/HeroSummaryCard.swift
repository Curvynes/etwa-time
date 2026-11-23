import SwiftUI

/// Calm Swiss summary header card anchored by a crisp 3pt BBC Brand Portal top accent bar,
/// high-legibility surface typography, and subtle tabular metric grid.
struct HeroSummaryCard: View {
    let gradient: BBCBrandGradient
    let eyebrow: String
    let title: String?
    let subtitle: String?
    let badgeText: String?
    let metrics: [MetricStripItem]

    init(
        gradient: BBCBrandGradient,
        eyebrow: String,
        title: String? = nil,
        subtitle: String? = nil,
        badgeText: String? = nil,
        metrics: [MetricStripItem] = []
    ) {
        self.gradient = gradient
        self.eyebrow = eyebrow
        self.title = title
        self.subtitle = subtitle
        self.badgeText = badgeText
        self.metrics = metrics
    }

    var body: some View {
        VStack(alignment: .leading, spacing: BBCTheme.Spacing.sm) {
            HStack(alignment: .center, spacing: BBCTheme.Spacing.xs) {
                Text(eyebrow)
                    .font(BBCTypography.captionBold)
                    .foregroundStyle(BBCTheme.Colors.inkSecondary)
                    .lineLimit(1)

                Spacer(minLength: BBCTheme.Spacing.xs)

                if let badgeText, !badgeText.isEmpty {
                    Text(badgeText)
                        .font(BBCTypography.caption)
                        .foregroundStyle(BBCTheme.Colors.inkSecondary)
                        .bbcNumeric()
                }
            }

            if let title, !title.isEmpty {
                Text(title)
                    .font(BBCTypography.sectionTitle)
                    .foregroundStyle(BBCTheme.Colors.inkPrimary)
            }

            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(BBCTypography.caption)
                    .foregroundStyle(BBCTheme.Colors.inkSecondary)
            }

            if !metrics.isEmpty {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Array(metrics.enumerated()), id: \.element.id) { index, item in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.label.uppercased())
                                .font(BBCTypography.badge)
                                .foregroundStyle(BBCTheme.Colors.inkTertiary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .minimumScaleFactor(0.84)

                            Text(item.value)
                                .font(BBCTypography.metricMedium)
                                .foregroundStyle(item.tone.color)
                                .bbcNumeric()
                                .lineLimit(1)
                                .minimumScaleFactor(0.70)

                            if let detail = item.detail, !detail.isEmpty {
                                Text(detail)
                                    .font(BBCTypography.caption)
                                    .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                    .bbcNumeric()
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .minimumScaleFactor(0.84)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 10)
                        .padding(.horizontal, 10)

                        if index < metrics.count - 1 {
                            Rectangle()
                                .fill(BBCTheme.Colors.border)
                                .frame(width: BBCTheme.Border.hairline)
                                .padding(.vertical, 6)
                        }
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: BBCTheme.Radius.control, style: .continuous)
                        .fill(BBCTheme.Colors.surfaceSubtle)
                )
            }
        }
        .padding(.top, BBCTheme.Spacing.md + 2)
        .padding(.horizontal, BBCTheme.Spacing.md)
        .padding(.bottom, BBCTheme.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BBCTheme.Colors.surface)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(gradient.linearGradient)
                .frame(height: 3)
        }
        .clipShape(RoundedRectangle(cornerRadius: BBCTheme.Radius.container, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: BBCTheme.Radius.container, style: .continuous)
                .stroke(BBCTheme.Colors.border, lineWidth: BBCTheme.Border.hairline)
        )
    }
}

/// Subtle vertical color bar used on schedule, deadline, and grade rows for quiet source recognition.
struct SourceAccentBar: View {
    let color: Color

    init(_ source: DataSourceKind) {
        switch source {
        case .extranet: self.color = BBCTheme.Colors.brandBlue
        case .moodle: self.color = BBCTheme.Colors.brandMagenta
        case .icsTimetable: self.color = BBCTheme.Colors.interiorBlue
        case .outlook: self.color = BBCTheme.Colors.mysticBlue
        case .deviceCalendar: self.color = BBCTheme.Colors.interiorGreen
        case .webView: self.color = BBCTheme.Colors.inkSecondary
        }
    }

    init(color: Color) {
        self.color = color
    }

    var body: some View {
        Capsule()
            .fill(color)
            .frame(width: 3)
    }
}
