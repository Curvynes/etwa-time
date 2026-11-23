import SwiftUI

struct GradesView: View {
    @Bindable var store: AppStore

    @State private var sectionTab: GradesSectionTab = .grades
    @State private var groupingMode: GradesGroupingMode = .chronological
    @State private var searchText = ""
    @State private var editingWeightGrade: ExtranetGrade?
    @State private var weightDraft = ""
    @State private var isShowingBMSSubjectPicker = false

    private var vm: GradesViewModel {
        GradesViewModel(store: store)
    }

    private var l10n: L10n {
        L10n(store.preferences.language)
    }

    private var filteredGrades: [ExtranetGrade] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return vm.allExtranetGrades }
        return vm.allExtranetGrades.filter { grade in
            (grade.moduleName ?? "").localizedCaseInsensitiveContains(query)
                || (grade.semester ?? "").localizedCaseInsensitiveContains(query)
                || (grade.comment ?? "").localizedCaseInsensitiveContains(query)
        }
    }

    private var filteredGroups: [ModuleGradeGroup] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return vm.groupedByModule }
        return vm.groupedByModule.filter { $0.moduleName.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.md) {
                Picker("", selection: $sectionTab) {
                    ForEach(GradesSectionTab.allCases) { tab in
                        Text(tab.title(l10n)).tag(tab)
                    }
                }
                .pickerStyle(.segmented)

                switch sectionTab {
                case .grades:
                    gradesListContent
                case .bms:
                    bmsPromotionContent
                case .calculator:
                    GradeCalculatorView(
                        store: store,
                        availableSubjects: vm.distinctSubjectNames,
                        allGrades: vm.allExtranetGrades
                    )
                }
            }
            .padding(BBCTheme.Spacing.md)
        }
        .background(BBCTheme.Colors.canvas)
        .navigationTitle(l10n.navGrades)
        .searchable(text: $searchText, prompt: l10n.filterGradesPrompt)
        .refreshable {
            await store.refreshExtranet()
        }
        .sheet(item: $editingWeightGrade) { grade in
            NavigationStack {
                weightEditorSheet(for: grade)
            }
            .presentationDetents([.medium])
        }
        .sheet(isPresented: $isShowingBMSSubjectPicker) {
            NavigationStack {
                bmsSubjectPickerSheet
            }
        }
    }

    // MARK: - Extranet Grades

    @ViewBuilder
    private var gradesListContent: some View {
        if !store.extranetConnection.isConnected && vm.allExtranetGrades.isEmpty {
            EmptyStateView(
                iconName: "graduationcap",
                title: "Extranet \(l10n.notConnected)",
                message: l10n.extranetNotConnectedGrades,
                actionTitle: "\(l10n.connect) Extranet",
                action: { store.beginExtranetSignIn() }
            )
        } else {
            if store.extranetSync.freshness.isCached {
                StatusBanner(
                    severity: .info,
                    message: l10n.cachedAt(store.extranetSync.lastSyncedAt.map { dateTimeFormatter.string(from: $0) } ?? "")
                )
            }

            HeroSummaryCard(
                gradient: .mysticBlue,
                eyebrow: l10n.gradesEyebrow,
                title: vm.allExtranetGrades.isEmpty ? l10n.noGradesTitle : l10n.academicOverview,
                badgeText: store.extranetSync.freshness.isCached ? l10n.cached : "Extranet",
                metrics: vm.summaryMetrics
            )

            if vm.overallWeightingSummary.weightedAverage == nil && !vm.allExtranetGrades.isEmpty {
                Text(l10n.weightingNotePartial)
                    .font(BBCTypography.caption)
                    .foregroundStyle(BBCTheme.Colors.inkSecondary)
            }

            Picker("", selection: $groupingMode) {
                ForEach(GradesGroupingMode.allCases) { mode in
                    Text(mode.title(l10n)).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            if vm.allExtranetGrades.isEmpty {
                EmptyStateView(
                    iconName: "doc.text",
                    title: l10n.noGradesTitle,
                    message: l10n.noGradesMessage
                )
            } else if groupingMode == .chronological {
                chronologicalList
            } else {
                groupedModuleList
            }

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

            moodleGradesSection
        }
    }

    private var chronologicalList: some View {
        SectionContainer(padding: 0) {
            VStack(spacing: 0) {
                ForEach(Array(filteredGrades.enumerated()), id: \.element.id) { idx, grade in
                    gradeRow(grade, showModuleTitle: true)
                    if idx < filteredGrades.count - 1 {
                        HairlineDivider()
                    }
                }
            }
        }
    }

    private var groupedModuleList: some View {
        VStack(alignment: .leading, spacing: BBCTheme.Spacing.sm) {
            ForEach(filteredGroups) { group in
                VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
                    SectionHeader(group.moduleName) {
                        if let avg = group.weightingSummary.weightedAverage {
                            Text("Ø \(String(format: "%.2f", avg))")
                                .font(BBCTypography.captionBold)
                                .foregroundStyle(avg >= 4.0 ? BBCTheme.Colors.positive : BBCTheme.Colors.critical)
                                .bbcNumeric()
                        } else {
                            Text("\(group.grades.count)")
                                .font(BBCTypography.caption)
                                .foregroundStyle(BBCTheme.Colors.inkTertiary)
                                .bbcNumeric()
                        }
                    }

                    SectionContainer(padding: 0) {
                        VStack(spacing: 0) {
                            ForEach(Array(group.grades.enumerated()), id: \.element.id) { idx, grade in
                                gradeRow(grade, showModuleTitle: false)
                                if idx < group.grades.count - 1 {
                                    HairlineDivider()
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func gradeRow(_ grade: ExtranetGrade, showModuleTitle: Bool) -> some View {
        Button {
            weightDraft = vm.effectiveWeightLabel(for: grade) ?? ""
            editingWeightGrade = grade
        } label: {
            HStack(alignment: .center, spacing: BBCTheme.Spacing.sm) {
                SourceAccentBar(color: grade.isPassing ? BBCTheme.Colors.positive : BBCTheme.Colors.critical)
                    .padding(.vertical, 2)

                VStack(alignment: .leading, spacing: 3) {
                    if showModuleTitle {
                        Text(grade.moduleName ?? "Module \(grade.moduleID)")
                            .font(BBCTypography.cardTitle)
                            .foregroundStyle(BBCTheme.Colors.inkPrimary)
                            .multilineTextAlignment(.leading)
                    }

                    HStack(spacing: BBCTheme.Spacing.xs) {
                        if let date = grade.createdAt {
                            Text(dateFormatter.string(from: date))
                                .font(BBCTypography.caption)
                                .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                .bbcNumeric()
                        }
                        if let weightLabel = vm.effectiveWeightLabel(for: grade) {
                            Text("× \(weightLabel)")
                                .font(BBCTypography.captionBold)
                                .foregroundStyle(BBCTheme.Colors.brandPrimary)
                                .bbcNumeric()
                        }
                        if let semester = grade.semester, !semester.isEmpty {
                            Text(semester)
                                .font(BBCTypography.caption)
                                .foregroundStyle(BBCTheme.Colors.inkTertiary)
                        }
                    }

                    if let comment = grade.comment, !comment.isEmpty {
                        Text(comment)
                            .font(BBCTypography.caption)
                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                            .multilineTextAlignment(.leading)
                    }
                }

                Spacer(minLength: BBCTheme.Spacing.xs)
                GradeBadge(value: grade.grade)
            }
            .padding(.horizontal, BBCTheme.Spacing.md)
            .padding(.vertical, BBCTheme.Spacing.sm)
        }
        .buttonStyle(.plain)
    }

    // MARK: - BMS Promotion Tab

    @ViewBuilder
    private var bmsPromotionContent: some View {
        let result = vm.bmsEvaluation

        if vm.allExtranetGrades.isEmpty {
            EmptyStateView(
                iconName: "checkmark.shield",
                title: l10n.bmsHeaderTitle,
                message: store.extranetConnection.isConnected ? l10n.noGradesMessage : l10n.extranetNotConnectedGrades
            )
        } else if result.subjects.isEmpty {
            EmptyStateView(
                iconName: "checklist",
                title: l10n.bmsHeaderTitle,
                message: l10n.bmsNoSubjectsMessage,
                actionTitle: l10n.bmsSelectSubjects,
                action: { isShowingBMSSubjectPicker = true }
            )
        } else {
            HeroSummaryCard(
                gradient: result.isPassed ? .victoryGreen : .inspirationalPurple,
                eyebrow: l10n.bmsHeaderTitle.uppercased(),
                title: result.isPassed ? l10n.bmsPassedTitle : l10n.bmsFailedTitle,
                subtitle: result.isPassed ? l10n.bmsPassedSubtitle : l10n.bmsFailedSubtitle,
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

            SectionContainer {
                VStack(alignment: .leading, spacing: BBCTheme.Spacing.sm) {
                    Toggle(
                        l10n.bmsRoundToggle,
                        isOn: Binding(
                            get: { store.preferences.bmsRoundToHalfGrade },
                            set: { newValue in store.updatePreferences { $0.bmsRoundToHalfGrade = newValue } }
                        )
                    )
                    .font(BBCTypography.bodyMedium)

                    HairlineDivider()

                    Button {
                        isShowingBMSSubjectPicker = true
                    } label: {
                        HStack {
                            Text(l10n.bmsSelectSubjects)
                                .font(BBCTypography.bodyMedium)
                                .foregroundStyle(BBCTheme.Colors.brandPrimary)
                            Spacer()
                            Text("\(result.subjects.count) / \(vm.distinctSubjectNames.count)")
                                .font(BBCTypography.caption)
                                .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                .bbcNumeric()
                        }
                    }
                    .buttonStyle(.plain)
                }
            }

            SectionHeader(l10n.bmsSubjectsHeader)

            SectionContainer(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(Array(result.subjects.enumerated()), id: \.element.id) { idx, subject in
                        HStack(alignment: .center, spacing: BBCTheme.Spacing.sm) {
                            SourceAccentBar(color: subject.isPassing ? BBCTheme.Colors.positive : BBCTheme.Colors.critical)
                                .padding(.vertical, 2)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(subject.subjectName)
                                    .font(BBCTypography.cardTitle)
                                    .foregroundStyle(BBCTheme.Colors.inkPrimary)

                                let examList = subject.grades.map { grade in
                                    let val = GradeBadge.format(grade.grade)
                                    if let w = vm.effectiveWeightLabel(for: grade) {
                                        return "\(val) (×\(w))"
                                    }
                                    return val
                                }.joined(separator: " · ")

                                if !examList.isEmpty {
                                    Text(examList)
                                        .font(BBCTypography.caption)
                                        .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                        .bbcNumeric()
                                }

                                HStack(spacing: BBCTheme.Spacing.xs) {
                                    Text("Ø \(String(format: "%.2f", subject.exactAverage))")
                                        .font(BBCTypography.caption)
                                        .foregroundStyle(BBCTheme.Colors.inkTertiary)
                                        .bbcNumeric()
                                    if subject.usedDefaultEqualWeights {
                                        Text("· \(l10n.bmsEqualWeightHint)")
                                            .font(BBCTypography.caption)
                                            .foregroundStyle(BBCTheme.Colors.inkTertiary)
                                    }
                                }
                            }

                            Spacer(minLength: BBCTheme.Spacing.xs)
                            GradeBadge(value: subject.effectiveGrade)
                        }
                        .padding(.horizontal, BBCTheme.Spacing.md)
                        .padding(.vertical, BBCTheme.Spacing.sm)

                        if idx < result.subjects.count - 1 {
                            HairlineDivider()
                        }
                    }
                }
            }
        }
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

    // MARK: - Sheets

    private func weightEditorSheet(for grade: ExtranetGrade) -> some View {
        VStack(alignment: .leading, spacing: BBCTheme.Spacing.md) {
            Text(grade.moduleName ?? "Module \(grade.moduleID)")
                .font(BBCTypography.sectionTitle)
                .foregroundStyle(BBCTheme.Colors.inkPrimary)

            Text("\(l10n.weightExamples)")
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

    private var bmsSubjectPickerSheet: some View {
        let activeSet = vm.activeBMSSubjectSet
        return List {
            ForEach(vm.distinctSubjectNames, id: \.self) { subject in
                let isSelected = activeSet.contains(subject)
                Button {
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
        .navigationTitle(l10n.bmsSelectSubjects)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(l10n.done) { isShowingBMSSubjectPicker = false }
                    .font(BBCTypography.controlLabel)
            }
        }
    }

    @ViewBuilder
    private var moodleGradesSection: some View {
        if !vm.moodleCourseGrades.isEmpty {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
                SectionHeader(l10n.moodleCourseTotals) {
                    SourceBadge(.moodle)
                }

                SectionContainer(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(Array(vm.moodleCourseGrades.enumerated()), id: \.element.id) { idx, item in
                            HStack(spacing: BBCTheme.Spacing.sm) {
                                Text(item.courseName ?? "Course \(item.courseID)")
                                    .font(BBCTypography.cardTitle)
                                    .foregroundStyle(BBCTheme.Colors.inkPrimary)
                                Spacer()
                                Text(item.grade ?? "")
                                    .font(BBCTypography.bodyMedium)
                                    .foregroundStyle(BBCTheme.Colors.inkPrimary)
                                    .bbcNumeric()
                            }
                            .padding(.horizontal, BBCTheme.Spacing.md)
                            .padding(.vertical, BBCTheme.Spacing.sm)

                            if idx < vm.moodleCourseGrades.count - 1 {
                                HairlineDivider()
                            }
                        }
                    }
                }
            }
        }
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
