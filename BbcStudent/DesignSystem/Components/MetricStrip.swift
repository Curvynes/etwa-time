import SwiftUI

struct MetricStripItem: Identifiable, Equatable {
    enum Tone: Equatable {
        case neutral
        case brand
        case positive
        case warning
        case critical

        var color: Color {
            switch self {
            case .neutral: return BBCTheme.Colors.inkPrimary
            case .brand: return BBCTheme.Colors.brandPrimary
            case .positive: return BBCTheme.Colors.positive
            case .warning: return BBCTheme.Colors.warning
            case .critical: return BBCTheme.Colors.critical
            }
        }
    }

    let id: String
    let label: String
    let value: String
    let detail: String?
    let tone: Tone

    init(id: String? = nil, label: String, value: String, detail: String? = nil, tone: Tone = .neutral) {
        self.id = id ?? label
        self.label = label
        self.value = value
        self.detail = detail
        self.tone = tone
    }
}

/// High-density tabular key-figure strip separated by clean Swiss vertical hairline dividers.
struct MetricStrip: View {
    let items: [MetricStripItem]

    var body: some View {
        SectionContainer(padding: 0) {
            HStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.label.uppercased())
                            .font(BBCTypography.badge)
                            .foregroundStyle(BBCTheme.Colors.inkTertiary)
                            .lineLimit(1)

                        Text(item.value)
                            .font(BBCTypography.metricMedium)
                            .foregroundStyle(item.tone.color)
                            .bbcNumeric()
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)

                        if let detail = item.detail, !detail.isEmpty {
                            Text(detail)
                                .font(BBCTypography.caption)
                                .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                .bbcNumeric()
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, BBCTheme.Spacing.sm)
                    .padding(.horizontal, BBCTheme.Spacing.sm)

                    if index < items.count - 1 {
                        Rectangle()
                            .fill(BBCTheme.Colors.border)
                            .frame(width: BBCTheme.Border.hairline)
                    }
                }
            }
        }
    }
}
