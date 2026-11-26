import SwiftUI

/// Clean BBC editorial container surface using a borderless 20pt architectural block.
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
            .clipShape(RoundedRectangle(cornerRadius: BBCTheme.Radius.container, style: .continuous))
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
