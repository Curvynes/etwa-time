import Foundation

enum GradesSectionTab: String, CaseIterable, Identifiable {
    case grades
    case bms
    case calculator

    var id: String { rawValue }

    func title(_ l10n: L10n) -> String {
        switch self {
        case .grades: return l10n.segGrades
        case .bms: return l10n.segBMS
        case .calculator: return l10n.segCalculator
        }
    }
}

enum GradesGroupingMode: String, CaseIterable, Identifiable {
    case chronological
    case byModule

    var id: String { rawValue }

    func title(_ l10n: L10n) -> String {
        switch self {
        case .chronological: return l10n.modeChronological
        case .byModule: return l10n.modeByModule
        }
    }
}

struct ModuleGradeGroup: Identifiable, Equatable {
    var id: String { moduleName }
    let moduleName: String
    let grades: [ExtranetGrade]
    let weightingSummary: GradeWeightingSummary
}

@MainActor
struct GradesViewModel {
    let store: AppStore

    var l10n: L10n {
        L10n(store.preferences.language)
    }

    var allExtranetGrades: [ExtranetGrade] {
        (store.extranetSnapshot?.grades ?? [])
            .sorted { ($0.createdAt ?? .distantPast) > ($1.createdAt ?? .distantPast) }
    }

    var distinctSubjectNames: [String] {
        BMSPromotionEvaluator.distinctSubjectNames(from: allExtranetGrades)
    }

    var overallWeightingSummary: GradeWeightingSummary {
        GradeWeightingSummary.evaluate(
            grades: allExtranetGrades,
            customWeights: store.preferences.customWeightsByGradeID
        )
    }

    var groupedByModule: [ModuleGradeGroup] {
        let grouped = Dictionary(grouping: allExtranetGrades) { grade in
            if let name = grade.moduleName, !name.isEmpty {
                return name
            }
            return "Module \(grade.moduleID)"
        }
        return grouped.map { moduleName, items in
            let sortedItems = items.sorted { ($0.createdAt ?? .distantPast) > ($1.createdAt ?? .distantPast) }
            return ModuleGradeGroup(
                moduleName: moduleName,
                grades: sortedItems,
                weightingSummary: GradeWeightingSummary.evaluate(
                    grades: sortedItems,
                    customWeights: store.preferences.customWeightsByGradeID
                )
            )
        }
        .sorted { $0.moduleName.localizedCaseInsensitiveCompare($1.moduleName) == .orderedAscending }
    }

    var bmsEvaluation: BMSPromotionResult {
        BMSPromotionEvaluator.evaluate(
            grades: allExtranetGrades,
            includedSubjects: Set(store.preferences.bmsIncludedSubjects),
            excludedSubjects: Set(store.preferences.bmsExcludedSubjects),
            customWeightsByGradeID: store.preferences.customWeightsByGradeID,
            roundSubjectsToHalfGrade: store.preferences.bmsRoundToHalfGrade
        )
    }

    var activeBMSSubjectSet: Set<String> {
        BMSPromotionEvaluator.resolvedBMSSubjectNames(
            from: allExtranetGrades,
            includedSubjects: Set(store.preferences.bmsIncludedSubjects),
            excludedSubjects: Set(store.preferences.bmsExcludedSubjects)
        )
    }

    var moodleCourseGrades: [MoodleCourseGrade] {
        (store.moodleSnapshot?.courseGrades ?? []).filter {
            let text = ($0.grade ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return !text.isEmpty && text != "-"
        }
    }

    var summaryMetrics: [MetricStripItem] {
        let grades = allExtranetGrades
        let countText = grades.isEmpty ? "—" : "\(grades.count)"
        let latestText = grades.first.map { GradeBadge.format($0.grade) } ?? "—"
        let avgItem: MetricStripItem

        if let avg = overallWeightingSummary.weightedAverage {
            avgItem = MetricStripItem(
                id: "average",
                label: l10n.weightedAvgLabel,
                value: String(format: "%.2f", avg),
                detail: nil,
                tone: avg >= 4.0 ? .positive : .critical
            )
        } else {
            avgItem = MetricStripItem(
                id: "average",
                label: l10n.averageLabel,
                value: "N/A",
                detail: l10n.rulesInWeb,
                tone: .neutral
            )
        }

        return [
            MetricStripItem(
                id: "count",
                label: l10n.recordedLabel,
                value: countText,
                detail: "Extranet",
                tone: .neutral
            ),
            MetricStripItem(
                id: "latest",
                label: l10n.latestLabel,
                value: latestText,
                detail: Self.conciseSubjectLabel(from: grades.first?.moduleName),
                tone: grades.first.map { $0.isPassing ? .positive : .critical } ?? .neutral
            ),
            avgItem
        ]
    }

    /// Condenses verbose Extranet module titles (e.g. `"Modul 187: ICT-..."`) for compact metric boxes.
    static func conciseSubjectLabel(from raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }

        let lower = trimmed.lowercased()
        let digitSource: Substring?
        if lower.hasPrefix("modul ") {
            digitSource = trimmed.dropFirst(6).drop(while: { $0.isWhitespace })
        } else if lower.hasPrefix("module ") {
            digitSource = trimmed.dropFirst(7).drop(while: { $0.isWhitespace })
        } else if lower.hasPrefix("m"),
                  let second = trimmed.dropFirst().first,
                  second.isNumber {
            digitSource = trimmed.dropFirst()
        } else {
            digitSource = nil
        }

        if let digitSource {
            let digits = digitSource.prefix(while: { $0.isNumber })
            let remainder = digitSource.dropFirst(digits.count)
            if !digits.isEmpty,
               remainder.isEmpty || remainder.first?.isLetter != true {
                return "M\(digits)"
            }
        }

        if let colonIndex = trimmed.firstIndex(of: ":") {
            let prefix = trimmed[..<colonIndex].trimmingCharacters(in: .whitespacesAndNewlines)
            if !prefix.isEmpty {
                return prefix
            }
        }

        return trimmed
    }

    func effectiveWeightLabel(for grade: ExtranetGrade) -> String? {
        if let custom = store.preferences.customWeightsByGradeID[grade.id],
           let parsed = GradeWeight.parse(custom) {
            return GradeWeight.format(parsed, rawDisplay: custom)
        }
        if let weight = grade.weight, weight > 0 {
            return GradeWeight.format(weight, rawDisplay: grade.weightDisplay)
        }
        return nil
    }
}
