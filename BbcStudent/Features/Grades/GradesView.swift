import SwiftUI

struct GradesView: View {
    @Bindable var store: AppStore

    @State private var sectionTab: GradesSectionTab = .berufsschule
    @State private var searchText = ""
    @State private var expandedSubjects: Set<String> = []
    @State private var isMoodleSectionExpanded = false

    @State private var editingWeightGrade: ExtranetGrade?
    @State private var weightDraft = ""

    @State private var isShowingCalculatorSheet = false
    @State private var activeSubjectPickerTab: GradesSectionTab?

    @State private var isShowingAddManualGradeSheet = false
    @State private var manualGradeSchool: SchoolGradeCategory = .berufsschule
    @State private var manualGradeSubject = ""
    @State private var manualGradeTitle = ""
    @State private var manualGradeValueText = ""
    @State private var manualGradeWeightText = "1"
    @State private var manualGradeDate = Date()
    @State private var didSaveManualGrade = false

    private var vm: GradesViewModel {
        GradesViewModel(store: store)
    }

    private var l10n: L10n {
        L10n(store.preferences.language)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.md) {
                Picker("", selection: $sectionTab) {
                    ForEach(vm.visibleTabs) { tab in
                        Text(tab.title(l10n)).tag(tab)
                    }
                }
                .pickerStyle(.segmented)

                schoolTabContent(for: activeTab)
            }
            .padding(BBCTheme.Spacing.md)
        }
        .background(BBCTheme.Colors.canvas)
        .navigationTitle(l10n.navGrades)
        .searchable(text: $searchText, prompt: l10n.filterGradesPrompt)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    isShowingCalculatorSheet = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus.forwardslash.minus")
                            .font(.system(size: 13, weight: .semibold))
                        Text(l10n.openCalculatorLabel)
                            .font(BBCTypography.captionBold)
                    }
                }
                .accessibilityLabel(l10n.openCalculatorLabel)
            }
        }
        .refreshable {
            await store.refreshExtranet()
        }
        .onAppear {
            enforceVisibleTabSelection()
        }
        .onChange(of: store.preferences.showBMSTab) { _, _ in
            enforceVisibleTabSelection()
        }
        .sheet(isPresented: $isShowingCalculatorSheet) {
            NavigationStack {
                ScrollView {
                    GradeCalculatorView(
                        store: store,
                        availableSubjects: vm.distinctSubjectNames,
                        allGrades: vm.combinedGrades
                    )
                    .padding(BBCTheme.Spacing.md)
                }
                .background(BBCTheme.Colors.canvas)
                .navigationTitle(l10n.openCalculatorLabel)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(l10n.done) { isShowingCalculatorSheet = false }
                            .font(BBCTypography.controlLabel)
                    }
                }
            }
            .tint(BBCTheme.Colors.brandPrimary)
        }
        .sheet(isPresented: $isShowingAddManualGradeSheet) {
            NavigationStack {
                addManualGradeSheet
            }
            .tint(BBCTheme.Colors.brandPrimary)
        }
        .sheet(item: $editingWeightGrade) { grade in
            NavigationStack {
                weightEditorSheet(for: grade)
            }
            .presentationDetents([.medium])
        }
        .sheet(item: $activeSubjectPickerTab) { tab in
            NavigationStack {
                switch tab {
                case .berufsschule:
                    berufsschuleSubjectPickerSheet
                case .bbc:
                    bbcSubjectPickerSheet
                case .bms:
                    bmsSubjectPickerSheet
                }
            }
            .tint(BBCTheme.Colors.brandPrimary)
        }
    }

    private var activeTab: GradesSectionTab {
        if !store.preferences.showBMSTab && sectionTab == .bms {
            return .berufsschule
        }
        return sectionTab
    }

    private func enforceVisibleTabSelection() {
        if !store.preferences.showBMSTab && sectionTab == .bms {
            sectionTab = .berufsschule
        }
    }

    // MARK: - Unified School Tab Content

    @ViewBuilder
    private func schoolTabContent(for tab: GradesSectionTab) -> some View {
        let subjects = vm.subjectItems(for: tab, searchQuery: searchText)
        let hasUnfilteredSubjects = !vm.subjectItems(for: tab, searchQuery: "").isEmpty

        if store.extranetSync.freshness.isCached {
            StatusBanner(
                severity: .info,
                message: l10n.cachedAt(store.extranetSync.lastSyncedAt.map { dateTimeFormatter.string(from: $0) } ?? "")
            )
        }

        switch tab {
        case .berufsschule:
            let summary = vm.berufsschuleSummary
            if hasUnfilteredSubjects {
                schoolCategoryHeroCard(
                    summary: summary,
                    gradient: .innovationBlue,
                    eyebrow: l10n.berufsschuleHeaderTitle.uppercased(),
                    title: l10n.segBerufsschule,
                    badgeText: "TAM · ICT / ABU",
                    moduleDetail: "ICT / ABU"
                )
            }
        case .bbc:
            let summary = vm.bbcSummary
            if hasUnfilteredSubjects {
                schoolCategoryHeroCard(
                    summary: summary,
                    gradient: .mysticBlue,
                    eyebrow: "BBCAG · ÜK / BASISLEHRJAHR",
                    title: l10n.segBbcGrades,
                    badgeText: "Bbc / ÜK",
                    moduleDetail: "Bbc / ÜK"
                )
            }
        case .bms:
            let result = vm.bmsEvaluation
            if hasUnfilteredSubjects {
                bmsHeroAndCriteriaSection(result)
            }
        }

        schoolControlsCard(for: tab, subjectCount: vm.subjectItems(for: tab, searchQuery: "").count)

        if !hasUnfilteredSubjects {
            emptySchoolState(for: tab)
        } else if subjects.isEmpty {
            EmptyStateView(
                iconName: "magnifyingglass",
                title: l10n.segGrades,
                message: "\"\(searchText)\""
            )
        } else {
            expandableSubjectsSection(for: tab, subjects: subjects)
        }

        switch tab {
        case .berufsschule, .bms:
            if hasUnfilteredSubjects || hasTAMSessionOrData || !vm.combinedGrades.isEmpty {
                tamSettingsLinkRow
            }
        case .bbc:
            if store.extranetConnection.isConnected || !(store.extranetSnapshot?.grades.isEmpty ?? true) {
                Button {
                    store.openExtranetGradeBookWeb()
                } label: {
                    HStack {
                        Text(l10n.openFullGradebook)
                        Spacer()
                        SourceBadge(label: "Extranet Web View", color: BBCTheme.Colors.brandBlue)
                    }
                }
                .buttonStyle(BBCSecondaryButtonStyle())
            }
        }

        moodleGradesSection
    }

    private func schoolCategoryHeroCard(
        summary: SchoolTabSummary,
        gradient: BBCBrandGradient,
        eyebrow: String,
        title: String,
        badgeText: String,
        moduleDetail: String
    ) -> some View {
        let overallText = summary.overallAverage.map { String(format: "%.2f", $0) } ?? "-"
        let overallTone: MetricStripItem.Tone = summary.overallAverage.map { $0 >= 4.0 ? .positive : .critical } ?? .neutral

        return HeroSummaryCard(
            gradient: gradient,
            eyebrow: eyebrow,
            title: title,
            badgeText: badgeText,
            metrics: [
                MetricStripItem(
                    id: "\(title)-avg",
                    label: l10n.averageLabel,
                    value: overallText,
                    detail: l10n.gradesCountLabel(summary.gradeCount),
                    tone: overallTone
                ),
                MetricStripItem(
                    id: "\(title)-modules",
                    label: l10n.modulesLabel,
                    value: "\(summary.subjects.count)",
                    detail: moduleDetail,
                    tone: .brand
                ),
                MetricStripItem(
                    id: "\(title)-pass",
                    label: "≥ 4.0",
                    value: "\(summary.passingCount) / \(summary.subjects.count)",
                    detail: summary.failingCount == 0 ? l10n.passedShort : "\(summary.failingCount) < 4.0",
                    tone: summary.failingCount == 0 ? .positive : .critical
                )
            ]
        )
    }

    @ViewBuilder
    private func bmsHeroAndCriteriaSection(_ result: BMSPromotionResult) -> some View {
        HeroSummaryCard(
            gradient: result.isPassed ? .victoryGreen : .inspirationalPurple,
            eyebrow: l10n.bmsHeaderTitle.uppercased(),
            title: result.isPassed ? l10n.bmsPassedTitle : l10n.bmsFailedTitle,
            subtitle: result.isPassed ? l10n.bmsPassedSubtitle : l10n.bmsFailedSubtitle,
            badgeText: "TAM",
            metrics: [
                MetricStripItem(
                    id: "bms-avg",
                    label: l10n.averageLabel,
                    value: String(format: "%.2f", result.overallAverage),
                    detail: "≥ 4.0",
                    tone: result.meetsAverageCriterion ? .positive : .critical
                ),
                MetricStripItem(
                    id: "bms-below",
                    label: "< 4.0",
                    value: "\(result.countBelowFour) / 2",
                    detail: l10n.segGrades,
                    tone: result.meetsCountCriterion ? .positive : .critical
                ),
                MetricStripItem(
                    id: "bms-deficit",
                    label: "Minus",
                    value: String(format: "-%.1f", result.deficitSum),
                    detail: "max -2.0",
                    tone: result.meetsDeficitCriterion ? .positive : .critical
                )
            ]
        )

        SectionContainer(padding: 0) {
            VStack(spacing: 0) {
                criterionRow(
                    title: l10n.bmsCriterionAverage,
                    detail: String(format: "%.2f", result.overallAverage),
                    passed: result.meetsAverageCriterion
                )
                HairlineDivider()
                criterionRow(
                    title: l10n.bmsCriterionBelowFourCount,
                    detail: "\(result.countBelowFour) / 2",
                    passed: result.meetsCountCriterion
                )
                HairlineDivider()
                criterionRow(
                    title: l10n.bmsCriterionDeficit,
                    detail: String(format: "-%.1f / -2.0", result.deficitSum),
                    passed: result.meetsDeficitCriterion
                )
            }
        }
    }

    private func schoolControlsCard(for tab: GradesSectionTab, subjectCount: Int) -> some View {
        SectionContainer {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.sm) {
                if tab == .bms {
                    Toggle(
                        l10n.bmsRoundToggle,
                        isOn: Binding(
                            get: { store.preferences.bmsRoundToHalfGrade },
                            set: { newValue in store.updatePreferences { $0.bmsRoundToHalfGrade = newValue } }
                        )
                    )
                    .font(BBCTypography.bodyMedium)

                    HairlineDivider()
                }

                if !vm.distinctSubjectNames.isEmpty {
                    Button {
                        openSubjectPicker(for: tab)
                    } label: {
                        HStack {
                            Text(subjectPickerLabel(for: tab))
                                .font(BBCTypography.bodyMedium)
                                .foregroundStyle(BBCTheme.Colors.brandPrimary)
                            Spacer()
                            Text("\(subjectCount) / \(vm.distinctSubjectNames.count)")
                                .font(BBCTypography.caption)
                                .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                .bbcNumeric()
                        }
                    }
                    .buttonStyle(.plain)

                    HairlineDivider()
                }

                Button {
                    openManualGradeSheet(for: tab.schoolCategory)
                } label: {
                    HStack(spacing: BBCTheme.Spacing.xs) {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 14, weight: .semibold))
                        Text(l10n.addManualGradeLabel)
                            .font(BBCTypography.bodyMedium)
                        Spacer()
                    }
                    .foregroundStyle(BBCTheme.Colors.brandPrimary)
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private func emptySchoolState(for tab: GradesSectionTab) -> some View {
        let icon: String = switch tab {
        case .berufsschule: "laptopcomputer"
        case .bbc: "hammer"
        case .bms: "checkmark.shield"
        }

        let title: String = switch tab {
        case .berufsschule: l10n.berufsschuleHeaderTitle
        case .bbc: l10n.segBbcGrades
        case .bms: l10n.bmsHeaderTitle
        }

        if vm.combinedGrades.isEmpty {
            if tab == .bbc {
                EmptyStateView(
                    iconName: icon,
                    title: title,
                    message: store.extranetConnection.isConnected ? l10n.noGradesMessage : l10n.extranetNotConnectedGrades,
                    actionTitle: l10n.addManualGradeLabel,
                    action: { openManualGradeSheet(for: .bbc) }
                )

                if !store.extranetConnection.isConnected {
                    Button("\(l10n.connect) Extranet") {
                        store.beginExtranetSignIn()
                    }
                    .buttonStyle(BBCSecondaryButtonStyle())
                }
            } else {
                EmptyStateView(
                    iconName: icon,
                    title: title,
                    message: hasTAMSessionOrData ? l10n.tamApiInfoNote : l10n.tamLoginPrompt,
                    actionTitle: hasTAMSessionOrData ? l10n.addManualGradeLabel : l10n.configureTAMInSettingsLabel,
                    action: {
                        if hasTAMSessionOrData {
                            openManualGradeSheet(for: tab.schoolCategory)
                        } else {
                            store.openSettings(tab: .connections)
                        }
                    }
                )
            }
        } else {
            let message = tab == .bms ? l10n.bmsNoSubjectsMessage : l10n.berufsschuleNoSubjectsMessage
            EmptyStateView(
                iconName: "checklist",
                title: title,
                message: message,
                actionTitle: subjectPickerLabel(for: tab),
                action: { openSubjectPicker(for: tab) }
            )
        }
    }

    // MARK: - Uniform Expandable BMS-Style Subject Cards

    private func expandableSubjectsSection(for tab: GradesSectionTab, subjects: [SubjectCardItem]) -> some View {
        let headerTitle: String = switch tab {
        case .berufsschule: l10n.berufsschuleSubjectsHeader
        case .bbc: l10n.segBbcGrades
        case .bms: l10n.bmsSubjectsHeader
        }

        return VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
            SectionHeader(headerTitle) {
                Button {
                    openManualGradeSheet(for: tab.schoolCategory)
                } label: {
                    Label(l10n.addManualGradeLabel, systemImage: "plus")
                        .font(BBCTypography.captionBold)
                        .foregroundStyle(BBCTheme.Colors.brandPrimary)
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: BBCTheme.Spacing.sm) {
                ForEach(subjects) { subject in
                    expandableSubjectCard(for: tab, subject: subject)
                }
            }
        }
    }

    private func expandableSubjectCard(for tab: GradesSectionTab, subject: SubjectCardItem) -> some View {
        let key = expansionKey(tab: tab, subject: subject.subjectName)
        let isExpanded = expandedSubjects.contains(key)

        return SectionContainer(padding: 0) {
            VStack(spacing: 0) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        if isExpanded {
                            expandedSubjects.remove(key)
                        } else {
                            expandedSubjects.insert(key)
                        }
                    }
                } label: {
                    HStack(alignment: .center, spacing: BBCTheme.Spacing.sm) {
                        SourceAccentBar(color: subject.isPassing ? BBCTheme.Colors.positive : BBCTheme.Colors.critical)
                            .padding(.vertical, 2)

                        VStack(alignment: .leading, spacing: 3) {
                            Text(subject.subjectName)
                                .font(BBCTypography.cardTitle)
                                .foregroundStyle(BBCTheme.Colors.inkPrimary)
                                .multilineTextAlignment(.leading)

                            HStack(spacing: 6) {
                                Text("Ø \(String(format: "%.2f", subject.exactAverage))")
                                    .font(BBCTypography.captionBold)
                                    .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                    .bbcNumeric()
                                Text("· \(l10n.calcHalfGradeRounded) \(String(format: "%.1f", subject.roundedAverage))")
                                    .font(BBCTypography.caption)
                                    .foregroundStyle(BBCTheme.Colors.inkTertiary)
                                    .bbcNumeric()
                                Text("· \(l10n.gradesCountLabel(subject.grades.count))")
                                    .font(BBCTypography.caption)
                                    .foregroundStyle(BBCTheme.Colors.inkTertiary)
                                    .bbcNumeric()
                            }

                            if !isExpanded {
                                Text(l10n.expandGradesHint)
                                    .font(BBCTypography.badge)
                                    .foregroundStyle(BBCTheme.Colors.inkTertiary)
                            } else if tab == .bms && subject.usedDefaultEqualWeights {
                                Text(l10n.bmsEqualWeightHint)
                                    .font(BBCTypography.badge)
                                    .foregroundStyle(BBCTheme.Colors.inkTertiary)
                            }
                        }

                        Spacer(minLength: BBCTheme.Spacing.xs)

                        GradeBadge(value: subject.displayGrade)

                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(BBCTheme.Colors.inkTertiary)
                    }
                    .padding(.horizontal, BBCTheme.Spacing.md)
                    .padding(.vertical, BBCTheme.Spacing.sm)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if isExpanded {
                    VStack(spacing: 0) {
                        ForEach(Array(subject.grades.enumerated()), id: \.element.id) { _, grade in
                            HairlineDivider()
                            individualGradeRow(grade, fallbackSubject: subject.subjectName)
                        }
                    }
                    .background(BBCTheme.Colors.surfaceSubtle.opacity(0.45))
                }
            }
        }
    }

    private func individualGradeRow(_ grade: ExtranetGrade, fallbackSubject: String) -> some View {
        let isManual = grade.id.hasPrefix("manual-")
        let isTAM = grade.id.hasPrefix("tam-")
        let titleText: String = {
            if let comment = grade.comment?.trimmingCharacters(in: .whitespacesAndNewlines), !comment.isEmpty {
                return comment
            }
            return fallbackSubject
        }()
        let weightText = vm.effectiveWeightLabel(for: grade) ?? "1"

        return HStack(alignment: .center, spacing: BBCTheme.Spacing.sm) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(titleText)
                        .font(BBCTypography.bodyMedium)
                        .foregroundStyle(BBCTheme.Colors.inkPrimary)
                        .multilineTextAlignment(.leading)

                    if isManual {
                        SourceBadge(label: l10n.manualBadgeLabel, color: BBCTheme.Colors.brandPrimary)
                    } else if isTAM {
                        SourceBadge(source: .tamIntranet)
                    }
                }

                HStack(spacing: BBCTheme.Spacing.xs) {
                    if let date = grade.createdAt {
                        Text(dateFormatter.string(from: date))
                            .font(BBCTypography.caption)
                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                            .bbcNumeric()
                    }

                    if let semester = grade.semester, !semester.isEmpty {
                        Text(semester)
                            .font(BBCTypography.caption)
                            .foregroundStyle(BBCTheme.Colors.inkTertiary)
                    }

                    Button {
                        weightDraft = vm.effectiveWeightLabel(for: grade) ?? ""
                        editingWeightGrade = grade
                    } label: {
                        Text("× \(weightText)")
                            .font(BBCTypography.badge)
                            .foregroundStyle(BBCTheme.Colors.brandPrimary)
                            .bbcNumeric()
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(
                                Capsule()
                                    .fill(BBCTheme.Colors.brandPrimary.opacity(0.10))
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(l10n.editWeightTitle): \(weightText)")
                }
            }

            Spacer(minLength: BBCTheme.Spacing.xs)

            GradeBadge(value: grade.grade)

            if isManual {
                Button(role: .destructive) {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        store.deleteManualGrade(id: grade.id)
                    }
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 13))
                        .foregroundStyle(BBCTheme.Colors.critical)
                        .padding(6)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, BBCTheme.Spacing.md)
        .padding(.vertical, BBCTheme.Spacing.sm)
    }

    private var hasTAMSessionOrData: Bool {
        store.preferences.tam.isConnected
            || !store.tamStundenplanEvents.isEmpty
            || !store.tamImportedGrades.isEmpty
    }

    private var tamSettingsLinkRow: some View {
        Button {
            store.openSettings(tab: .connections)
        } label: {
            HStack(spacing: BBCTheme.Spacing.xs) {
                SourceBadge(source: .tamIntranet)

                VStack(alignment: .leading, spacing: 2) {
                    Text(l10n.configureTAMInSettingsLabel)
                        .font(BBCTypography.bodyMedium)
                        .foregroundStyle(BBCTheme.Colors.inkPrimary)
                        .multilineTextAlignment(.leading)

                    if hasTAMSessionOrData {
                        Text(l10n.tamImportedSummary(lessons: store.tamStundenplanEvents.count, grades: store.tamImportedGrades.count))
                            .font(BBCTypography.caption)
                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                            .bbcNumeric()
                    }
                }

                Spacer(minLength: BBCTheme.Spacing.xs)

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(BBCTheme.Colors.inkTertiary)
            }
        }
        .buttonStyle(BBCSecondaryButtonStyle())
    }

    private func criterionRow(title: String, detail: String, passed: Bool) -> some View {
        HStack(spacing: BBCTheme.Spacing.sm) {
            Image(systemName: passed ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.system(size: 16))
                .foregroundStyle(passed ? BBCTheme.Colors.positive : BBCTheme.Colors.critical)

            Text(title)
                .font(BBCTypography.bodyMedium)
                .foregroundStyle(BBCTheme.Colors.inkPrimary)

            Spacer()

            Text(detail)
                .font(BBCTypography.captionBold)
                .foregroundStyle(passed ? BBCTheme.Colors.positive : BBCTheme.Colors.critical)
                .bbcNumeric()
        }
        .padding(.horizontal, BBCTheme.Spacing.md)
        .padding(.vertical, BBCTheme.Spacing.sm)
    }

    // MARK: - Collapsible Moodle Course Totals

    @ViewBuilder
    private var moodleGradesSection: some View {
        if !vm.moodleCourseGrades.isEmpty {
            SectionContainer(padding: 0) {
                VStack(spacing: 0) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isMoodleSectionExpanded.toggle()
                        }
                    } label: {
                        HStack(spacing: BBCTheme.Spacing.sm) {
                            Text(l10n.moodleCourseTotals)
                                .font(BBCTypography.cardTitle)
                                .foregroundStyle(BBCTheme.Colors.inkPrimary)

                            SourceBadge(.moodle)

                            Spacer()

                            Text("\(vm.moodleCourseGrades.count)")
                                .font(BBCTypography.caption)
                                .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                .bbcNumeric()

                            Image(systemName: isMoodleSectionExpanded ? "chevron.up" : "chevron.down")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(BBCTheme.Colors.inkTertiary)
                        }
                        .padding(.horizontal, BBCTheme.Spacing.md)
                        .padding(.vertical, BBCTheme.Spacing.sm)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if isMoodleSectionExpanded {
                        ForEach(vm.moodleCourseGrades) { item in
                            HairlineDivider()
                            HStack(spacing: BBCTheme.Spacing.sm) {
                                let courseLabel = (item.courseName?.trimmingCharacters(in: .whitespacesAndNewlines))
                                    .flatMap { $0.isEmpty ? nil : $0 } ?? "Course \(item.courseID)"
                                Text(courseLabel)
                                    .font(BBCTypography.bodyMedium)
                                    .foregroundStyle(BBCTheme.Colors.inkPrimary)
                                Spacer()
                                Text(item.grade ?? "")
                                    .font(BBCTypography.bodyMedium)
                                    .foregroundStyle(BBCTheme.Colors.inkPrimary)
                                    .bbcNumeric()
                            }
                            .padding(.horizontal, BBCTheme.Spacing.md)
                            .padding(.vertical, BBCTheme.Spacing.sm)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Sheets

    private var addManualGradeSheet: some View {
        let parsedGrade: Double? = {
            let normalized = manualGradeValueText
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: ",", with: ".")
            guard let val = Double(normalized), val >= 1.0, val <= 6.0 else { return nil }
            return val
        }()
        let cleanSubject = manualGradeSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanWeight = manualGradeWeightText.trimmingCharacters(in: .whitespacesAndNewlines)
        let isValidWeight = cleanWeight.isEmpty || GradeWeight.parse(cleanWeight) != nil
        let canSave = !cleanSubject.isEmpty && parsedGrade != nil && isValidWeight

        return ScrollView {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.md) {
                Picker("", selection: $manualGradeSchool) {
                    ForEach(SchoolGradeCategory.allCases) { category in
                        Text(category.displayLabel(language: store.preferences.language)).tag(category)
                    }
                }
                .pickerStyle(.segmented)

                VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
                    TextField(l10n.gradeSubjectPlaceholder, text: $manualGradeSubject)
                        .font(BBCTypography.body)
                        .padding(12)
                        .background(BBCTheme.Colors.surface)
                        .clipShape(RoundedRectangle(cornerRadius: BBCTheme.Radius.control, style: .continuous))

                    if !vm.distinctSubjectNames.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(vm.distinctSubjectNames.prefix(8), id: \.self) { subject in
                                    Button(subject) {
                                        manualGradeSubject = subject
                                    }
                                    .font(BBCTypography.captionBold)
                                    .foregroundStyle(manualGradeSubject == subject ? Color.white : BBCTheme.Colors.inkPrimary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(
                                        Capsule()
                                            .fill(manualGradeSubject == subject ? BBCTheme.Colors.brandPrimary : BBCTheme.Colors.surface)
                                    )
                                }
                            }
                        }
                    }

                    TextField(l10n.gradeTitlePlaceholder, text: $manualGradeTitle)
                        .font(BBCTypography.body)
                        .padding(12)
                        .background(BBCTheme.Colors.surface)
                        .clipShape(RoundedRectangle(cornerRadius: BBCTheme.Radius.control, style: .continuous))

                    TextField(l10n.gradeValuePlaceholder, text: $manualGradeValueText)
                        .keyboardType(.decimalPad)
                        .font(BBCTypography.cardTitle)
                        .bbcNumeric()
                        .padding(12)
                        .background(BBCTheme.Colors.surface)
                        .clipShape(RoundedRectangle(cornerRadius: BBCTheme.Radius.control, style: .continuous))

                    TextField(l10n.weightLabel, text: $manualGradeWeightText)
                        .keyboardType(.numbersAndPunctuation)
                        .font(BBCTypography.body)
                        .bbcNumeric()
                        .padding(12)
                        .background(BBCTheme.Colors.surface)
                        .clipShape(RoundedRectangle(cornerRadius: BBCTheme.Radius.control, style: .continuous))

                    HStack(spacing: 8) {
                        ForEach(["1", "0.5", "0.25", "1/20", "2"], id: \.self) { preset in
                            Button(preset) {
                                manualGradeWeightText = preset
                            }
                            .font(BBCTypography.captionBold)
                            .bbcNumeric()
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .foregroundStyle(manualGradeWeightText == preset ? Color.white : BBCTheme.Colors.inkPrimary)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(manualGradeWeightText == preset ? BBCTheme.Colors.brandPrimary : BBCTheme.Colors.surface)
                            )
                        }
                    }

                    DatePicker(
                        store.preferences.language == .german ? "Datum" : "Date",
                        selection: $manualGradeDate,
                        displayedComponents: .date
                    )
                    .font(BBCTypography.bodyMedium)
                    .padding(12)
                    .background(BBCTheme.Colors.surface)
                    .clipShape(RoundedRectangle(cornerRadius: BBCTheme.Radius.control, style: .continuous))
                    .environment(\.locale, store.preferences.language.locale)
                }

                Button(l10n.saveWeight) {
                    guard !didSaveManualGrade, let parsedGrade else { return }
                    didSaveManualGrade = true
                    let weightToSave = cleanWeight.isEmpty ? "1" : cleanWeight
                    let cleanTitle = manualGradeTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                    store.addManualGrade(
                        school: manualGradeSchool,
                        subject: cleanSubject,
                        title: cleanTitle,
                        grade: parsedGrade,
                        weightDisplay: weightToSave,
                        date: manualGradeDate
                    )
                    let targetTab: GradesSectionTab = switch manualGradeSchool {
                    case .berufsschule: .berufsschule
                    case .bbc: .bbc
                    case .bms: store.preferences.showBMSTab ? .bms : .berufsschule
                    }
                    sectionTab = targetTab
                    expandedSubjects.insert(expansionKey(tab: targetTab, subject: cleanSubject))
                    isShowingAddManualGradeSheet = false
                }
                .buttonStyle(BBCPrimaryButtonStyle())
                .disabled(!canSave || didSaveManualGrade)
            }
            .padding(BBCTheme.Spacing.md)
        }
        .background(BBCTheme.Colors.canvas)
        .navigationTitle(l10n.addManualGradeLabel)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(l10n.cancel) { isShowingAddManualGradeSheet = false }
                    .font(BBCTypography.controlLabel)
            }
        }
    }

    private func weightEditorSheet(for grade: ExtranetGrade) -> some View {
        let subjectTitle = (grade.moduleName?.trimmingCharacters(in: .whitespacesAndNewlines))
            .flatMap { $0.isEmpty ? nil : $0 } ?? "Module \(grade.moduleID)"
        return VStack(alignment: .leading, spacing: BBCTheme.Spacing.md) {
            Text(subjectTitle)
                .font(BBCTypography.sectionTitle)
                .foregroundStyle(BBCTheme.Colors.inkPrimary)

            Text(l10n.weightExamples)
                .font(BBCTypography.caption)
                .foregroundStyle(BBCTheme.Colors.inkSecondary)

            TextField(l10n.weightLabel, text: $weightDraft)
                .keyboardType(.numbersAndPunctuation)
                .font(BBCTypography.cardTitle)
                .bbcNumeric()
                .padding(12)
                .background(BBCTheme.Colors.surfaceSubtle)
                .clipShape(RoundedRectangle(cornerRadius: BBCTheme.Radius.control, style: .continuous))

            HStack(spacing: 8) {
                ForEach(["1", "0.5", "0.25", "1/20", "2"], id: \.self) { preset in
                    Button(preset) {
                        weightDraft = preset
                    }
                    .font(BBCTypography.captionBold)
                    .bbcNumeric()
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(BBCTheme.Colors.surfaceSubtle)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }

            Button(l10n.saveWeight) {
                let cleaned = weightDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                store.updatePreferences { prefs in
                    if GradeWeight.parse(cleaned) != nil {
                        prefs.customWeightsByGradeID[grade.id] = cleaned
                    } else {
                        prefs.customWeightsByGradeID.removeValue(forKey: grade.id)
                    }
                }
                editingWeightGrade = nil
            }
            .buttonStyle(BBCPrimaryButtonStyle())

            Button(l10n.resetToDefaultWeight) {
                store.updatePreferences { prefs in
                    prefs.customWeightsByGradeID.removeValue(forKey: grade.id)
                }
                editingWeightGrade = nil
            }
            .buttonStyle(BBCSecondaryButtonStyle())

            Spacer()
        }
        .padding(BBCTheme.Spacing.md)
        .background(BBCTheme.Colors.canvas)
        .navigationTitle(l10n.editWeightTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(l10n.cancel) { editingWeightGrade = nil }
                    .font(BBCTypography.controlLabel)
            }
        }
    }

    private var berufsschuleSubjectPickerSheet: some View {
        subjectPickerSheet(
            title: l10n.berufsschuleSelectSubjects,
            activeSet: vm.activeBerufsschuleSubjectSet,
            onToggle: { subject, isSelected in
                store.updatePreferences { prefs in
                    if isSelected {
                        prefs.berufsschuleIncludedSubjects.removeAll { $0 == subject }
                        if !prefs.berufsschuleExcludedSubjects.contains(subject) {
                            prefs.berufsschuleExcludedSubjects.append(subject)
                        }
                    } else {
                        prefs.berufsschuleExcludedSubjects.removeAll { $0 == subject }
                        if !prefs.berufsschuleIncludedSubjects.contains(subject) {
                            prefs.berufsschuleIncludedSubjects.append(subject)
                        }
                    }
                }
            },
            onDismiss: { activeSubjectPickerTab = nil }
        )
    }

    private var bbcSubjectPickerSheet: some View {
        subjectPickerSheet(
            title: l10n.bbcGradesSelectSubjects,
            activeSet: vm.activeBBCSubjectSet,
            onToggle: { subject, isSelected in
                store.updatePreferences { prefs in
                    if isSelected {
                        prefs.bbcIncludedSubjects.removeAll { $0 == subject }
                        if !prefs.bbcExcludedSubjects.contains(subject) {
                            prefs.bbcExcludedSubjects.append(subject)
                        }
                    } else {
                        prefs.bbcExcludedSubjects.removeAll { $0 == subject }
                        if !prefs.bbcIncludedSubjects.contains(subject) {
                            prefs.bbcIncludedSubjects.append(subject)
                        }
                    }
                }
            },
            onDismiss: { activeSubjectPickerTab = nil }
        )
    }

    private var bmsSubjectPickerSheet: some View {
        subjectPickerSheet(
            title: l10n.bmsSelectSubjects,
            activeSet: vm.activeBMSSubjectSet,
            onToggle: { subject, isSelected in
                store.updatePreferences { prefs in
                    if isSelected {
                        prefs.bmsIncludedSubjects.removeAll { $0 == subject }
                        if !prefs.bmsExcludedSubjects.contains(subject) {
                            prefs.bmsExcludedSubjects.append(subject)
                        }
                    } else {
                        prefs.bmsExcludedSubjects.removeAll { $0 == subject }
                        if !prefs.bmsIncludedSubjects.contains(subject) {
                            prefs.bmsIncludedSubjects.append(subject)
                        }
                    }
                }
            },
            onDismiss: { activeSubjectPickerTab = nil }
        )
    }

    private func subjectPickerSheet(
        title: String,
        activeSet: Set<String>,
        onToggle: @escaping (String, Bool) -> Void,
        onDismiss: @escaping () -> Void
    ) -> some View {
        List {
            ForEach(vm.distinctSubjectNames, id: \.self) { subject in
                let isSelected = activeSet.contains(subject)
                Button {
                    onToggle(subject, isSelected)
                } label: {
                    HStack {
                        Text(subject)
                            .font(BBCTypography.body)
                            .foregroundStyle(BBCTheme.Colors.inkPrimary)
                        Spacer()
                        if isSelected {
                            Image(systemName: "checkmark")
                                .foregroundStyle(BBCTheme.Colors.brandPrimary)
                        }
                    }
                }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(l10n.done) { onDismiss() }
                    .font(BBCTypography.controlLabel)
            }
        }
    }

    // MARK: - Helpers

    private func expansionKey(tab: GradesSectionTab, subject: String) -> String {
        "\(tab.rawValue)::\(subject)"
    }

    private func subjectPickerLabel(for tab: GradesSectionTab) -> String {
        switch tab {
        case .berufsschule: return l10n.berufsschuleSelectSubjects
        case .bbc: return l10n.bbcGradesSelectSubjects
        case .bms: return l10n.bmsSelectSubjects
        }
    }

    private func openSubjectPicker(for tab: GradesSectionTab) {
        activeSubjectPickerTab = tab
    }

    private func openManualGradeSheet(for school: SchoolGradeCategory) {
        manualGradeSchool = school
        manualGradeSubject = ""
        manualGradeTitle = ""
        manualGradeValueText = ""
        manualGradeWeightText = "1"
        manualGradeDate = Date()
        didSaveManualGrade = false
        isShowingAddManualGradeSheet = true
    }

    private var dateFormatter: DateFormatter {
        let f = DateFormatter()
        f.locale = store.preferences.language.locale
        f.dateFormat = "d.M.yyyy"
        return f
    }

    private var dateTimeFormatter: DateFormatter {
        let f = DateFormatter()
        f.locale = store.preferences.language.locale
        f.dateFormat = "d.M, H:mm"
        return f
    }
}
