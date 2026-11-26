import SwiftUI

struct CoursesListView: View {
    @Bindable var store: AppStore
    @State private var searchText = ""

    private var vm: CoursesViewModel {
        CoursesViewModel(store: store)
    }

    private var l10n: L10n {
        L10n(store.preferences.language)
    }

    private var filteredCourses: [MoodleCourse] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return vm.courses }
        return vm.courses.filter {
            $0.fullName.localizedCaseInsensitiveContains(query)
                || $0.shortName.localizedCaseInsensitiveContains(query)
                || ($0.categoryName ?? "").localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.md) {
                if !store.moodleConnection.isConnected && vm.courses.isEmpty {
                    EmptyStateView(
                        iconName: "book.closed",
                        title: "Moodle \(l10n.notConnected)",
                        message: l10n.moodleNotConnected,
                        actionTitle: "\(l10n.connect) Moodle",
                        action: { Task { await store.signInMoodleWithSSO() } }
                    )
                } else {
                    if store.moodleSync.freshness.isCached {
                        StatusBanner(
                            severity: .info,
                            message: l10n.cachedAt(store.moodleSync.lastSyncedAt.map { dateTimeFormatter.string(from: $0) } ?? "")
                        )
                    }

                    if filteredCourses.isEmpty {
                        EmptyStateView(
                            iconName: "magnifyingglass",
                            title: l10n.noMatchingCourses,
                            message: vm.courses.isEmpty
                                ? l10n.noData
                                : "\"\(searchText)\""
                        )
                    } else {
                        SectionContainer(padding: 0) {
                            VStack(spacing: 0) {
                                ForEach(Array(filteredCourses.enumerated()), id: \.element.id) { idx, course in
                                    NavigationLink {
                                        CourseDetailView(store: store, course: course)
                                    } label: {
                                        courseRow(course)
                                    }
                                    .buttonStyle(.plain)

                                    if idx < filteredCourses.count - 1 {
                                        HairlineDivider()
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(BBCTheme.Spacing.md)
        }
        .background(BBCTheme.Colors.canvas)
        .navigationTitle(l10n.navCourses)
        .searchable(text: $searchText, prompt: l10n.searchCoursesPrompt)
        .refreshable {
            await store.refreshMoodle()
        }
    }

    private func courseRow(_ course: MoodleCourse) -> some View {
        let gradient = BBCBrandGradient.forCourseID(course.id)
        let accent = gradient.solidAccent
        let codeLabel = String((course.shortName.isEmpty ? course.fullName : course.shortName).prefix(4)).uppercased()

        return HStack(alignment: .center, spacing: BBCTheme.Spacing.sm) {
            Text(codeLabel)
                .font(BBCTypography.badge)
                .foregroundStyle(Color.white)
                .frame(width: 42, height: 42)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(gradient.linearGradient)
                )

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: BBCTheme.Spacing.xs) {
                    if !course.shortName.isEmpty {
                        Text(course.shortName)
                            .font(BBCTypography.captionBold)
                            .foregroundStyle(accent)
                    }
                    if course.isFavourite == true {
                        Image(systemName: "star.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(BBCTheme.Colors.warning)
                    }
                }

                Text(course.fullName)
                    .font(BBCTypography.cardTitle)
                    .foregroundStyle(BBCTheme.Colors.inkPrimary)
                    .multilineTextAlignment(.leading)

                HStack(spacing: BBCTheme.Spacing.xs) {
                    if let category = course.categoryName, !category.isEmpty {
                        Text(category)
                            .font(BBCTypography.caption)
                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                    }
                    if let progress = course.progress, progress.isFinite {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(BBCTheme.Colors.border)
                                Capsule()
                                    .fill(accent)
                                    .frame(width: max(0, geo.size.width * min(1.0, max(0.0, progress / 100.0))))
                            }
                        }
                        .frame(maxWidth: 68, maxHeight: 4)
                    }
                }
            }

            Spacer(minLength: BBCTheme.Spacing.xs)

            if let progress = course.progress, progress.isFinite {
                Text("\(Int(min(100, max(0, progress)).rounded()))%")
                    .font(BBCTypography.captionBold)
                    .foregroundStyle(BBCTheme.Colors.inkSecondary)
                    .bbcNumeric()
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(BBCTheme.Colors.inkTertiary)
        }
        .padding(.horizontal, BBCTheme.Spacing.md)
        .padding(.vertical, BBCTheme.Spacing.sm)
    }

    private var dateTimeFormatter: DateFormatter {
        let f = DateFormatter()
        f.locale = store.preferences.language.locale
        f.dateFormat = "d.M, H:mm"
        return f
    }
}
