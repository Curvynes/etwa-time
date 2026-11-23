import SwiftUI

/// Quiet Swiss typographic origin marker (dot + label, no floating pill borders).
struct SourceBadge: View {
    enum Kind {
        case source(DataSourceKind)
        case cached
        case custom(label: String, color: Color)
    }

    let kind: Kind

    init(_ source: DataSourceKind) {
        self.kind = .source(source)
    }

    init(cached: Bool) {
        self.kind = cached ? .cached : .custom(label: "Live", color: BBCTheme.Colors.positive)
    }

    init(label: String, color: Color) {
        self.kind = .custom(label: label, color: color)
    }

    private var label: String {
        switch kind {
        case .source(let src): return src.displayLabel
        case .cached: return "Cached"
        case .custom(let label, _): return label
        }
    }

    private var tint: Color {
        switch kind {
        case .source(let src):
            switch src {
            case .extranet: return BBCTheme.Colors.brandBlue
            case .moodle: return BBCTheme.Colors.brandMagenta
            case .icsTimetable: return BBCTheme.Colors.interiorBlue
            case .outlook: return BBCTheme.Colors.mysticBlue
            case .deviceCalendar: return BBCTheme.Colors.interiorGreen
            case .webView: return BBCTheme.Colors.inkSecondary
            }
        case .cached:
            return BBCTheme.Colors.warning
        case .custom(_, let color):
            return color
        }
    }

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(tint)
                .frame(width: 5.5, height: 5.5)

            Text(label)
                .font(BBCTypography.badge)
                .foregroundStyle(BBCTheme.Colors.inkSecondary)
        }
    }
}
