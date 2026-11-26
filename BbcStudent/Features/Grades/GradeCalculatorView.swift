import SwiftUI

/// Interactive Swiss weighted grade & "What grade do I need?" calculator supporting integer, decimal, and fraction weights (`1`, `0.5`, `1/20`).
struct GradeCalculatorView: View {
    @Bindable var store: AppStore
    let availableSubjects: [String]
    let allGrades: [ExtranetGrade]

    @State private var selectedSubject: String = ""
    @State private var entries: [WeightedGradeInput] = [
        WeightedGradeInput(label: "Exam 1", gradeText: "", weightText: "1"),
        WeightedGradeInput(label: "Exam 2", gradeText: "", weightText: "0.5")
    ]
    @State private var targetAverageText: String = "4.5"
    @State private var nextWeightText: String = "1"

    private var l10n: L10n {
        L10n(store.preferences.language)
    }

    private var parsedEntries: [(grade: Double, weight: Double)] {
        entries.compactMap { row in
            let gStr = row.gradeText.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
            guard let g = Double(gStr), g >= 1.0, g <= 6.0,
                  let w = GradeWeight.parse(row.weightText) else {
                return nil
            }
            return (g, w)
        }
    }

    private var currentExactAverage: Double? {
        GradeCalculator.weightedAverage(entries: parsedEntries)
    }

    private var requiredOutcome: RequiredGradeOutcome? {
        let targetStr = targetAverageText.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let target = Double(targetStr),
              let nextWeight = GradeWeight.parse(nextWeightText) else {
            return nil
        }
        return GradeCalculator.requiredGrade(
            currentEntries: parsedEntries,
            targetAverage: target,
            nextWeight: nextWeight
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: BBCTheme.Spacing.md) {
            if !availableSubjects.isEmpty {
                subjectLoaderCard
            }

            resultsSummaryCard
            entriesEditorCard
            targetCalculatorCard
        }
    }

    private var subjectLoaderCard: some View {
        SectionContainer {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
                Text(l10n.calcImportTitle)
                    .font(BBCTypography.captionBold)
                    .foregroundStyle(BBCTheme.Colors.inkSecondary)

                Menu {
                    Button(l10n.calcBlankEntry) {
                        selectedSubject = ""
                        entries = [
                            WeightedGradeInput(label: "1", gradeText: "", weightText: "1"),
                            WeightedGradeInput(label: "2", gradeText: "", weightText: "0.5")
                        ]
                    }
                    Divider()
                    ForEach(availableSubjects, id: \.self) { subject in
                        Button(subject) {
                            loadSubject(subject)
                        }
                    }
                } label: {
                    HStack {
                        Text(selectedSubject.isEmpty ? l10n.calcBlankEntry : selectedSubject)
                            .font(BBCTypography.cardTitle)
                            .foregroundStyle(BBCTheme.Colors.inkPrimary)
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(BBCTheme.Colors.brandPrimary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(BBCTheme.Colors.surfaceSubtle)
                    )
                }
            }
        }
    }

    private var resultsSummaryCard: some View {
        let exactText = currentExactAverage.map { String(format: "%.2f", $0) } ?? "-"
        let roundedText = currentExactAverage.map { String(format: "%.1f", GradeCalculator.roundToHalfGrade($0)) } ?? "-"
        let exactTone: MetricStripItem.Tone = currentExactAverage.map { $0 >= 4.0 ? .positive : .critical } ?? .neutral

        return HeroSummaryCard(
            gradient: .mysticBlue,
            eyebrow: l10n.segCalculator.uppercased(),
            title: selectedSubject.isEmpty ? nil : selectedSubject,
            metrics: [
                MetricStripItem(
                    id: "exact",
                    label: l10n.calcCurrentAverage,
                    value: exactText,
                    detail: "\(parsedEntries.count) \(l10n.segGrades.lowercased())",
                    tone: exactTone
                ),
                MetricStripItem(
                    id: "rounded",
                    label: l10n.calcHalfGradeRounded,
                    value: roundedText,
                    detail: "0.5",
                    tone: exactTone
                )
            ]
        )
    }

    private var entriesEditorCard: some View {
        VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
            SectionHeader(l10n.calcEntriesTitle) {
                Button {
                    entries.append(WeightedGradeInput(label: "\(entries.count + 1)", gradeText: "", weightText: "1"))
                } label: {
                    Label(l10n.calcAddEntry, systemImage: "plus")
                        .font(BBCTypography.captionBold)
                        .foregroundStyle(BBCTheme.Colors.brandPrimary)
                }
            }

            SectionContainer(padding: 0) {
                let lastEntryID = entries.last?.id
                VStack(spacing: 0) {
                    ForEach($entries) { $entry in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: BBCTheme.Spacing.xs) {
                                TextField(
                                    l10n.calcGradePlaceholder,
                                    text: $entry.gradeText
                                )
                                .keyboardType(.decimalPad)
                                .font(BBCTypography.cardTitle)
                                .bbcNumeric()
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(BBCTheme.Colors.surfaceSubtle)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                                TextField(
                                    l10n.calcWeightPlaceholder,
                                    text: $entry.weightText
                                )
                                .keyboardType(.numbersAndPunctuation)
                                .font(BBCTypography.cardTitle)
                                .bbcNumeric()
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(BBCTheme.Colors.surfaceSubtle)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                                if entries.count > 1 {
                                    Button {
                                        entries.removeAll { $0.id == entry.id }
                                    } label: {
                                        Image(systemName: "minus.circle")
                                            .font(.system(size: 17))
                                            .foregroundStyle(BBCTheme.Colors.inkTertiary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }

                            HStack(spacing: 6) {
                                Text("\(l10n.weightLabel):")
                                    .font(BBCTypography.caption)
                                    .foregroundStyle(BBCTheme.Colors.inkTertiary)

                                ForEach(["1", "0.5", "0.25", "1/20", "2"], id: \.self) { preset in
                                    Button(preset) {
                                        entry.weightText = preset
                                    }
                                    .font(BBCTypography.badge)
                                    .bbcNumeric()
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .foregroundStyle(entry.weightText == preset ? Color.white : BBCTheme.Colors.inkSecondary)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .fill(entry.weightText == preset ? BBCTheme.Colors.brandPrimary : BBCTheme.Colors.surfaceSubtle)
                                    )
                                }
                            }
                        }
                        .padding(.horizontal, BBCTheme.Spacing.md)
                        .padding(.vertical, BBCTheme.Spacing.sm)

                        if entry.id != lastEntryID {
                            HairlineDivider()
                        }
                    }
                }
            }
        }
    }

    private var targetCalculatorCard: some View {
        VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
            SectionHeader(l10n.calcTargetTitle)

            SectionContainer {
                VStack(alignment: .leading, spacing: BBCTheme.Spacing.sm) {
                    HStack(spacing: BBCTheme.Spacing.sm) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(l10n.calcTargetGradeLabel)
                                .font(BBCTypography.caption)
                                .foregroundStyle(BBCTheme.Colors.inkSecondary)
                            TextField("4.5", text: $targetAverageText)
                                .keyboardType(.decimalPad)
                                .font(BBCTypography.cardTitle)
                                .bbcNumeric()
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(BBCTheme.Colors.surfaceSubtle)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text(l10n.calcNextWeightLabel)
                                .font(BBCTypography.caption)
                                .foregroundStyle(BBCTheme.Colors.inkSecondary)
                            TextField("1", text: $nextWeightText)
                                .keyboardType(.numbersAndPunctuation)
                                .font(BBCTypography.cardTitle)
                                .bbcNumeric()
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(BBCTheme.Colors.surfaceSubtle)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }

                    HairlineDivider()

                    HStack {
                        Text(l10n.calcRequiredLabel)
                            .font(BBCTypography.bodyMedium)
                            .foregroundStyle(BBCTheme.Colors.inkPrimary)
                        Spacer()
                        requiredOutcomeView
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var requiredOutcomeView: some View {
        switch requiredOutcome {
        case .needed(let grade):
            Text(String(format: "%.2f", grade))
                .font(BBCTypography.metricMedium)
                .bbcNumeric()
                .foregroundStyle(grade <= 5.5 ? BBCTheme.Colors.brandPrimary : BBCTheme.Colors.warning)
        case .alreadySecured(let minNeeded):
            Text(l10n.calcAlreadySecured(String(format: "%.2f", minNeeded)))
                .font(BBCTypography.captionBold)
                .bbcNumeric()
                .foregroundStyle(BBCTheme.Colors.positive)
        case .impossible(let needed):
            Text(l10n.calcImpossible(String(format: "%.2f", needed)))
                .font(BBCTypography.captionBold)
                .bbcNumeric()
                .foregroundStyle(BBCTheme.Colors.critical)
        case nil:
            Text("-")
                .font(BBCTypography.metricMedium)
                .foregroundStyle(BBCTheme.Colors.inkTertiary)
        }
    }

    private func loadSubject(_ subject: String) {
        selectedSubject = subject
        let matching = allGrades.filter {
            let name: String
            if let rawName = $0.moduleName?.trimmingCharacters(in: .whitespacesAndNewlines), !rawName.isEmpty {
                name = rawName
            } else {
                name = "Module \($0.moduleID)"
            }
            return name == subject
        }

        let loaded = matching.map { grade in
            let custom = store.preferences.customWeightsByGradeID[grade.id]
            let weightText: String
            if let custom, GradeWeight.parse(custom) != nil {
                weightText = custom
            } else if let w = grade.weight, w > 0 {
                weightText = GradeWeight.format(w, rawDisplay: grade.weightDisplay)
            } else {
                weightText = "1"
            }

            return WeightedGradeInput(
                label: grade.comment ?? subject,
                gradeText: GradeBadge.format(grade.grade),
                weightText: weightText
            )
        }

        entries = loaded.isEmpty ? [WeightedGradeInput(label: "1", gradeText: "", weightText: "1")] : loaded
    }
}
