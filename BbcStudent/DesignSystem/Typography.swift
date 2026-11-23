import SwiftUI

/// Institutional typography built on bundled SIL-OFL `Titillium Web` faces with Dynamic Type scaling.
enum BBCTypography {
    static let regularName = "TitilliumWeb-Regular"
    static let semiBoldName = "TitilliumWeb-SemiBold"
    static let boldName = "TitilliumWeb-Bold"

    static let pageTitle = Font.custom(boldName, size: 26, relativeTo: .title2)
    static let sectionTitle = Font.custom(semiBoldName, size: 17, relativeTo: .headline)
    static let cardTitle = Font.custom(semiBoldName, size: 15, relativeTo: .subheadline)
    static let body = Font.custom(regularName, size: 15, relativeTo: .body)
    static let bodyMedium = Font.custom(semiBoldName, size: 14, relativeTo: .callout)
    static let caption = Font.custom(regularName, size: 12, relativeTo: .caption)
    static let captionBold = Font.custom(semiBoldName, size: 12, relativeTo: .caption)
    static let badge = Font.custom(semiBoldName, size: 11, relativeTo: .caption2)
    static let controlLabel = Font.custom(semiBoldName, size: 15, relativeTo: .callout)

    static let metricLarge = Font.custom(boldName, size: 28, relativeTo: .title)
    static let metricMedium = Font.custom(semiBoldName, size: 20, relativeTo: .title3)
}

extension View {
    /// Applies tabular monospaced digits for Swiss precision across grades, hours, balances, and dates.
    func bbcNumeric() -> some View {
        self.monospacedDigit()
    }
}
