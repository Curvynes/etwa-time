import SwiftUI

struct CourseDetailView: View {
    @Bindable var store: AppStore
    let course: MoodleCourse

    @State private var selectedTab: CourseDetailSectionTab = .materials
    @State private var sections: [MoodleCourseSection] = []
    @State private var expandedSectionIDs = Set<Int>()
    @State private var isLoadingContents = false
    @State private var contentError: String?
    @State private var downloadError: String?
    @State private var downloadingContentID: String?
    @State private var previewFileItem: PreviewableFile?

    private var vm: CoursesViewModel {
        CoursesViewModel(store: store)
    }

    private var l10n: L10n {
        L10n(store.preferences.language)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.md) {
                courseHeaderCard

                Picker("", selection: $selectedTab) {
                    Text(l10n.segMaterials).tag(CourseDetailSectionTab.materials)
                    Text(l10n.segAssignments).tag(CourseDetailSectionTab.assignments)
                    Text(l10n.segAnnouncements).tag(CourseDetailSectionTab.announcements)
                }
                .pickerStyle(.segmented)

                switch selectedTab {
                case .materials:
                    materialsContent
                case .assignments:
                    assignmentsContent
                case .announcements:
                    announcementsContent
                }

                Button {
                    store.openMoodleWeb(
                        urlString: "https://moodle.bbcag.ch/course/view.php?id=\(course.id)",
                        title: course.shortName.isEmpty ? course.fullName : course.shortName
                    )
                } label: {
                    HStack {
                        Text(l10n.openCourseMoodle)
                        Spacer()
                        SourceBadge(label: "Moodle Web View", color: BBCTheme.Colors.brandMagenta)
                    }
                }
                .buttonStyle(BBCSecondaryButtonStyle())
            }
            .padding(BBCTheme.Spacing.md)
        }
        .background(BBCTheme.Colors.canvas)
        .navigationTitle(course.shortName.isEmpty ? "Course" : course.shortName)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: course.id) {
            await loadContents(forceRefresh: false)
        }
        .refreshable {
            await loadContents(forceRefresh: true)
        }
        .sheet(item: $previewFileItem) { item in
            FilePreviewSheet(
                file: item,
                doneTitle: l10n.done,
                unavailableTitle: l10n.fileUnavailableTitle,
                unavailableMessage: l10n.fileUnavailableMessage
            )
        }
    }

    private var courseHeaderCard: some View {
        let progressText: String? = course.progress.flatMap { value in
            guard value.isFinite else { return nil }
            let pct = Int(min(100, max(0, value)).rounded())
            return store.preferences.language == .german ? "\(pct)% erledigt" : "\(pct)% complete"
        }
        return HeroSummaryCard(
            gradient: .inspirationalPurple,
            eyebrow: course.shortName.isEmpty ? "MOODLE COURSE" : "MOODLE · \(course.shortName.uppercased())",
            title: course.fullName,
            subtitle: course.cleanSummary.isEmpty ? nil : course.cleanSummary,
            badgeText: progressText
        )
    }

    @ViewBuilder
    private var materialsContent: some View {
        if isLoadingContents && sections.isEmpty {
            SectionContainer {
                HStack(spacing: BBCTheme.Spacing.sm) {
                    ProgressView()
                    Text(l10n.loadingMaterials)
                        .font(BBCTypography.body)
                        .foregroundStyle(BBCTheme.Colors.inkSecondary)
                }
            }
        } else if let contentError, sections.isEmpty {
            StatusBanner(
                severity: .error,
                message: contentError,
                actionTitle: l10n.retry,
                action: { Task { await loadContents(forceRefresh: true) } }
            )
        } else {
            let visibleSections = sections.filter { section in
                (section.visible ?? 1) != 0 && (!section.modules.isEmpty || !section.cleanSummary.isEmpty)
            }

            if visibleSections.isEmpty {
                EmptyStateView(
                    iconName: "folder",
                    title: l10n.noMaterials,
                    message: l10n.noMaterialsMessage
                )
            } else {
                VStack(alignment: .leading, spacing: BBCTheme.Spacing.md) {
                    if let downloadError {
                        StatusBanner(severity: .error, message: downloadError)
                    }

                    HStack {
                        Button(store.preferences.language == .german ? "Alle öffnen" : "Expand all") {
                            expandedSectionIDs = Set(visibleSections.map(\.id))
                        }
                        Spacer()
                        Button(store.preferences.language == .german ? "Alle schliessen" : "Collapse all") {
                            expandedSectionIDs.removeAll()
                        }
                    }
                    .font(BBCTypography.captionBold)
                    ForEach(visibleSections) { section in
                        SectionContainer {
                            DisclosureGroup(isExpanded: Binding(
                                get: { expandedSectionIDs.contains(section.id) },
                                set: { expanded in
                                    if expanded { expandedSectionIDs.insert(section.id) }
                                    else { expandedSectionIDs.remove(section.id) }
                                }
                            )) {
                                VStack(alignment: .leading, spacing: BBCTheme.Spacing.sm) {
                                    if !section.cleanSummary.isEmpty {
                                        Text(section.cleanSummary)
                                            .font(BBCTypography.caption)
                                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                    }
                                    ForEach(Array(section.modules.enumerated()), id: \.element.id) { index, module in
                                        moduleRow(module)
                                        if index < section.modules.count - 1 { HairlineDivider() }
                                    }
                                }
                                .padding(.top, BBCTheme.Spacing.sm)
                            } label: {
                                HStack {
                                    Text(section.name).font(BBCTypography.cardTitle)
                                    Spacer()
                                    Text("\(section.modules.count)")
                                        .font(BBCTypography.caption)
                                        .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func moduleRow(_ module: MoodleCourseModule) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: BBCTheme.Spacing.sm) {
                Image(systemName: iconName(for: module.modName))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(BBCTheme.Colors.brandPrimary)
                    .frame(width: 20, alignment: .center)
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: 3) {
                    Text(module.name)
                        .font(BBCTypography.cardTitle)
                        .foregroundStyle(BBCTheme.Colors.inkPrimary)

                    if let plural = module.modPlural, !plural.isEmpty {
                        Text(plural)
                            .font(BBCTypography.caption)
                            .foregroundStyle(BBCTheme.Colors.inkTertiary)
                    }

                    if !module.cleanDescription.isEmpty {
                        Text(module.cleanDescription)
                            .font(BBCTypography.caption)
                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                    }
                }

                Spacer(minLength: BBCTheme.Spacing.xs)

                if let url = module.url, module.contents.isEmpty {
                    Button(l10n.open) {
                        store.openMoodleWeb(urlString: url, title: module.name)
                    }
                    .font(BBCTypography.captionBold)
                    .foregroundStyle(BBCTheme.Colors.brandBlue)
                }
            }

            if !module.contents.isEmpty {
                VStack(spacing: 6) {
                    ForEach(module.contents) { content in
                        if content.fileURL != nil {
                            Button {
                                Task { await openResource(content) }
                            } label: {
                                HStack(spacing: BBCTheme.Spacing.xs) {
                                    Image(systemName: "doc")
                                        .font(.system(size: 13))
                                        .foregroundStyle(BBCTheme.Colors.brandBlue)
                                    Text(content.fileName ?? l10n.downloadFile)
                                        .font(BBCTypography.captionBold)
                                        .foregroundStyle(BBCTheme.Colors.inkPrimary)
                                        .lineLimit(1)
                                    Spacer()
                                    if downloadingContentID == content.id {
                                        ProgressView()
                                            .controlSize(.small)
                                    } else if let size = content.formattedFileSize {
                                        Text(size)
                                            .font(BBCTypography.caption)
                                            .foregroundStyle(BBCTheme.Colors.inkTertiary)
                                            .bbcNumeric()
                                    }
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(BBCTheme.Colors.surfaceSubtle)
                                .clipShape(RoundedRectangle(cornerRadius: BBCTheme.Radius.badge, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .disabled(downloadingContentID != nil)
                        }
                    }
                }
                .padding(.leading, 28)
            }
        }
        .padding(.horizontal, BBCTheme.Spacing.md)
        .padding(.vertical, BBCTheme.Spacing.sm)
    }

    @ViewBuilder
    private var assignmentsContent: some View {
        let items = vm.assignments(for: course.id)
        if items.isEmpty {
            EmptyStateView(
                iconName: "checklist",
                title: l10n.noAssignments,
                message: l10n.noAssignmentsMessage
            )
        } else {
            SectionContainer(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { idx, assignment in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(alignment: .top) {
                                Text(assignment.name)
                                    .font(BBCTypography.cardTitle)
                                    .foregroundStyle(BBCTheme.Colors.inkPrimary)
                                Spacer()
                                if let due = assignment.dueDate {
                                    Text(dateTimeFormatter.string(from: due))
                                        .font(BBCTypography.captionBold)
                                        .foregroundStyle(due < Date() ? BBCTheme.Colors.inkTertiary : BBCTheme.Colors.warning)
                                        .bbcNumeric()
                                }
                            }

                            if !assignment.cleanIntro.isEmpty {
                                Text(assignment.cleanIntro)
                                    .font(BBCTypography.caption)
                                    .foregroundStyle(BBCTheme.Colors.inkSecondary)
                            }

                            if let webURL = assignment.webURL {
                                Button(l10n.openAssignmentMoodle) {
                                    store.openMoodleWeb(urlString: webURL, title: assignment.name)
                                }
                                .font(BBCTypography.captionBold)
                                .foregroundStyle(BBCTheme.Colors.brandBlue)
                                .padding(.top, 2)
                            }
                        }
                        .padding(.horizontal, BBCTheme.Spacing.md)
                        .padding(.vertical, BBCTheme.Spacing.sm)

                        if idx < items.count - 1 {
                            HairlineDivider()
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var announcementsContent: some View {
        let items = vm.announcements(for: course.id)
        if items.isEmpty {
            EmptyStateView(
                iconName: "megaphone",
                title: l10n.noAnnouncements,
                message: l10n.noAnnouncementsMessage
            )
        } else {
            SectionContainer(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.subject)
                                .font(BBCTypography.cardTitle)
                                .foregroundStyle(BBCTheme.Colors.inkPrimary)

                            let meta = [
                                item.authorName,
                                item.createdAt.map { dateTimeFormatter.string(from: $0) }
                            ]
                            .compactMap { $0 }
                            .joined(separator: " · ")

                            if !meta.isEmpty {
                                Text(meta)
                                    .font(BBCTypography.caption)
                                    .foregroundStyle(BBCTheme.Colors.inkTertiary)
                            }

                            if !item.cleanMessage.isEmpty {
                                Text(item.cleanMessage)
                                    .font(BBCTypography.body)
                                    .foregroundStyle(BBCTheme.Colors.inkSecondary)
                            }
                        }
                        .padding(.horizontal, BBCTheme.Spacing.md)
                        .padding(.vertical, BBCTheme.Spacing.sm)

                        if idx < items.count - 1 {
                            HairlineDivider()
                        }
                    }
                }
            }
        }
    }

    private func loadContents(forceRefresh: Bool) async {
        isLoadingContents = true
        contentError = nil
        downloadError = nil
        defer { isLoadingContents = false }
        do {
            sections = try await store.loadCourseContents(courseID: course.id, forceRefresh: forceRefresh)
        } catch is CancellationError {
            return
        } catch {
            if !Task.isCancelled {
                contentError = error.localizedDescription
            }
        }
    }

    private func openResource(_ content: MoodleModuleContent) async {
        guard downloadingContentID == nil else { return }
        downloadingContentID = content.id
        downloadError = nil
        defer { downloadingContentID = nil }
        do {
            let localURL = try await store.downloadMoodleResource(content)
            previewFileItem = PreviewableFile(url: localURL, title: content.fileName ?? "Resource")
        } catch is CancellationError {
            return
        } catch {
            if !Task.isCancelled {
                downloadError = error.localizedDescription
            }
        }
    }

    private func iconName(for modName: String) -> String {
        switch modName {
        case "resource": return "doc.text"
        case "folder": return "folder"
        case "url": return "link"
        case "assign": return "square.and.pencil"
        case "quiz": return "checkmark.circle"
        case "forum": return "bubble.left.and.bubble.right"
        case "page", "book": return "doc.richtext"
        default: return "paperclip"
        }
    }

    private var dateTimeFormatter: DateFormatter {
        let f = DateFormatter()
        f.locale = store.preferences.language.locale
        f.dateFormat = "d.M.yyyy, H:mm"
        return f
    }
}
