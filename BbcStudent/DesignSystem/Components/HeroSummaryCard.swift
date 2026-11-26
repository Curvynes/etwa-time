import SwiftUI

/// Calm Bbc Editorial summary header card rendered as a clean borderless 20pt surface block
/// with high-legibility typography and a subtle tabular metric strip.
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
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(BBCTheme.Colors.canvas)
                )
            }
        }
        .padding(BBCTheme.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BBCTheme.Colors.surface)
        .clipShape(RoundedRectangle(cornerRadius: BBCTheme.Radius.container, style: .continuous))
    }
}

/// Kept for source-compatibility across existing list rows while preserving the clean, bar-free editorial aesthetic.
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
        case .tamIntranet: self.color = BBCTheme.Colors.brandPrimary
        }
    }

    init(color: Color) {
        self.color = color
    }

    var body: some View {
        EmptyView()
    }
}
