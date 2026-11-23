import SwiftUI

/// Displays a Swiss school grade (`1.0`–`6.0`) with tabular digits and restrained pass/fail boundary (`< 4.0`).
struct GradeBadge: View {
    let value: Double

    private var color: Color {
        value >= 4.0 ? BBCTheme.Colors.positive : BBCTheme.Colors.critical
    }

    var body: some View {
        Text(Self.format(value))
            .font(BBCTypography.cardTitle)
            .bbcNumeric()
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .frame(minWidth: 50)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(color.opacity(0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(color.opacity(0.22), lineWidth: BBCTheme.Border.hairline)
            )
    }

    static func format(_ value: Double) -> String {
        if abs(value * 10 - (value * 10).rounded()) < 0.001 {
            return String(format: "%.1f", value)
        }
        return String(format: "%.2f", value)
    }
}
