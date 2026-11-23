import SwiftUI

/// Clean BBC container surface bounded by a soft 1pt border.
struct SectionContainer<Content: View>: View {
    private let padding: CGFloat
    private let content: Content

    init(padding: CGFloat = BBCTheme.Spacing.md, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: BBCTheme.Radius.container, style: .continuous)
                    .fill(BBCTheme.Colors.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: BBCTheme.Radius.container, style: .continuous)
                    .stroke(BBCTheme.Colors.border, lineWidth: BBCTheme.Border.hairline)
            )
    }
}

/// Subtle 1pt horizontal separator inside grouped lists and containers.
struct HairlineDivider: View {
    var body: some View {
        Rectangle()
            .fill(BBCTheme.Colors.border)
            .frame(height: BBCTheme.Border.hairline)
    }
}
