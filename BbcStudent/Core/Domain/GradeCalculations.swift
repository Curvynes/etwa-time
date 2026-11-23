import Foundation

// MARK: - Swiss Grade Weight Parsing & Formatting

enum GradeWeight {
    /// Parses integers (`"1"`), decimals (`"0.5"`, `"0,25"`), or fractions (`"1/20"`, `"1/3"`).
    static func parse(_ raw: String) -> Double? {
        let trimmed = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard !trimmed.isEmpty else { return nil }

        if trimmed.contains("/") {
            let parts = trimmed.split(separator: "/", omittingEmptySubsequences: false)
            guard parts.count == 2,
                  let numerator = Double(parts[0].trimmingCharacters(in: .whitespaces)),
                  let denominator = Double(parts[1].trimmingCharacters(in: .whitespaces)),
                  denominator > 0 else {
                return nil
            }
            let result = numerator / denominator
            return result > 0 ? result : nil
        }

        guard let value = Double(trimmed), value > 0 else { return nil }
        return value
    }

    /// Formats a numeric weight cleanly as integer, decimal, or fraction (`"1"`, `"0.5"`, `"1/20"`).
    static func format(_ value: Double, rawDisplay: String? = nil) -> String {
        if let rawDisplay = rawDisplay?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawDisplay.isEmpty,
           parse(rawDisplay) != nil {
            return rawDisplay
        }

        // Preserve clean exact fractions such as 1/20, 1/10, 1/8, 1/6, 1/5, 1/3, 2/3, 3/20.
        let knownDenominators = [3, 4, 5, 6, 8, 10, 12, 15, 20, 25]
        if value < 1.0 {
            for denom in knownDenominators {
                let numer = (value * Double(denom)).rounded()
                if numer >= 1, abs(value - (numer / Double(denom))) < 0.0005 {
                    let n = Int(numer)
                    // Prefer decimal for clean halves/quarters (0.5, 0.25, 0.75) unless raw fraction was passed.
                    if denom == 2 || (denom == 4 && (n == 1 || n == 3)) || denom == 5 && n == 1 && abs(value - 0.2) < 0.0005 {
                        break
                    }
                    if denom == 20 || denom == 3 || denom == 6 || denom == 8 || denom == 12 || denom == 15 || denom == 25 {
                        return "\(n)/\(denom)"
                    }
                }
            }
        }

        if abs(value - value.rounded()) < 0.0005 {
            return String(Int(value.rounded()))
        }

        let formatted = String(format: "%.4f", value)
            .replacingOccurrences(of: #"0+$"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\.$"#, with: "", options: .regularExpression)
        return formatted
    }
}

// MARK: - Grade Calculator

struct WeightedGradeInput: Identifiable, Equatable, Sendable {
    let id: UUID
    var label: String
    var gradeText: String
    var weightText: String

    init(id: UUID = UUID(), label: String = "", gradeText: String = "", weightText: String = "1") {
        self.id = id
        self.label = label
        self.gradeText = gradeText
        self.weightText = weightText
    }
}

enum RequiredGradeOutcome: Equatable, Sendable {
    case needed(Double)
    case alreadySecured(Double)
    case impossible(Double)
}

enum GradeCalculator {
    /// Swiss BMV half-grade rounding (`0.5` steps, midpoint rounds away from zero).
    static func roundToHalfGrade(_ value: Double) -> Double {
        (value * 2.0).rounded(.toNearestOrAwayFromZero) / 2.0
    }

    static func weightedAverage(entries: [(grade: Double, weight: Double)]) -> Double? {
        let valid = entries.filter { $0.weight > 0 && $0.grade >= 1.0 && $0.grade <= 6.0 }
        let totalWeight = valid.reduce(0.0) { $0 + $1.weight }
        guard totalWeight > 0 else { return nil }
        let sum = valid.reduce(0.0) { $0 + ($1.grade * $1.weight) }
        return sum / totalWeight
    }

    /// Solves: `(sum(g_i * w_i) + x * w_next) / (sum(w_i) + w_next) = targetAverage`.
    static func requiredGrade(
        currentEntries: [(grade: Double, weight: Double)],
        targetAverage: Double,
        nextWeight: Double
    ) -> RequiredGradeOutcome? {
        guard nextWeight > 0, targetAverage >= 1.0, targetAverage <= 6.0 else {
            return nil
        }

        let valid = currentEntries.filter { $0.weight > 0 }
        let currentWeight = valid.reduce(0.0) { $0 + $1.weight }
        let currentWeightedSum = valid.reduce(0.0) { $0 + ($1.grade * $1.weight) }

        let totalWeight = currentWeight + nextWeight
        let required = (targetAverage * totalWeight - currentWeightedSum) / nextWeight

        if required <= 1.0 {
            return .alreadySecured(max(1.0, required))
        }
        if required > 6.0 {
            return .impossible(required)
        }
        return .needed(required)
    }
}

// MARK: - BMS Semester Promotion Evaluator

struct BMSSubjectAverage: Identifiable, Equatable, Sendable {
    var id: String { subjectName }
    let subjectName: String
    let grades: [ExtranetGrade]
    let exactAverage: Double
    let roundedAverage: Double
    let effectiveGrade: Double
    let usedDefaultEqualWeights: Bool

    var deficit: Double {
        max(0.0, 4.0 - effectiveGrade)
    }

    var isPassing: Bool {
        effectiveGrade >= 4.0 - 1e-9
    }
}

struct BMSPromotionResult: Equatable, Sendable {
    let subjects: [BMSSubjectAverage]
    let overallAverage: Double
    let countBelowFour: Int
    let deficitSum: Double
    let meetsAverageCriterion: Bool
    let meetsCountCriterion: Bool
    let meetsDeficitCriterion: Bool
    let isPassed: Bool

    /// Evaluates Swiss BMS promotion rules:
    /// 1. Overall subject average >= 4.0
    /// 2. At most 2 subjects below 4.0
    /// 3. Total deficit points below 4.0 <= 2.0 (e.g. 2x 3.0 = 2.0 passes; 1x 2.0 = 2.0 passes; 2.0 + 3.5 = 2.5 fails)
    static func evaluate(subjectGrades: [(name: String, grade: Double)]) -> BMSPromotionResult {
        guard !subjectGrades.isEmpty else {
            return BMSPromotionResult(
                subjects: [],
                overallAverage: 0,
                countBelowFour: 0,
                deficitSum: 0,
                meetsAverageCriterion: false,
                meetsCountCriterion: false,
                meetsDeficitCriterion: false,
                isPassed: false
            )
        }

        let syntheticSubjects = subjectGrades.map { item in
            BMSSubjectAverage(
                subjectName: item.name,
                grades: [],
                exactAverage: item.grade,
                roundedAverage: GradeCalculator.roundToHalfGrade(item.grade),
                effectiveGrade: item.grade,
                usedDefaultEqualWeights: false
            )
        }
        return evaluate(subjects: syntheticSubjects)
    }

    static func evaluate(subjects: [BMSSubjectAverage]) -> BMSPromotionResult {
        guard !subjects.isEmpty else {
            return BMSPromotionResult(
                subjects: [],
                overallAverage: 0,
                countBelowFour: 0,
                deficitSum: 0,
                meetsAverageCriterion: false,
                meetsCountCriterion: false,
                meetsDeficitCriterion: false,
                isPassed: false
            )
        }

        let total = subjects.reduce(0.0) { $0 + $1.effectiveGrade }
        let average = total / Double(subjects.count)
        let belowCount = subjects.filter { $0.effectiveGrade < 4.0 - 1e-9 }.count
        let deficit = subjects.reduce(0.0) { $0 + max(0.0, 4.0 - $1.effectiveGrade) }

        let meetsAvg = average >= 4.0 - 1e-9
        let meetsCount = belowCount <= 2
        let meetsDeficit = deficit <= 2.0 + 1e-9

        return BMSPromotionResult(
            subjects: subjects.sorted { $0.subjectName.localizedCaseInsensitiveCompare($1.subjectName) == .orderedAscending },
            overallAverage: average,
            countBelowFour: belowCount,
            deficitSum: deficit,
            meetsAverageCriterion: meetsAvg,
            meetsCountCriterion: meetsCount,
            meetsDeficitCriterion: meetsDeficit,
            isPassed: meetsAvg && meetsCount && meetsDeficit
        )
    }
}

enum BMSPromotionEvaluator {
    private static let bmsSubjectKeywords: [String] = [
        "bms", "berufsmatur", "mathematik", "math", "französisch", "franzoesisch",
        "french", "français", "francais", "deutsch", "german", "englisch", "english",
        "geschichte", "history", "politik", "wirtschaft", "recht", "volkswirtschaft",
        "betriebswirtschaft", "finanz", "rechnungswesen", "physik", "chemie",
        "naturwissenschaft", "technik", "umwelt", "idpa", "interdisziplin"
    ]

    static func isLikelyBMSSubject(name: String, institutionName: String? = nil) -> Bool {
        let combined = "\(name) \(institutionName ?? "")".lowercased()
        return bmsSubjectKeywords.contains { combined.contains($0) }
    }

    static func distinctSubjectNames(from grades: [ExtranetGrade]) -> [String] {
        let names = Set(grades.map { grade in
            if let name = grade.moduleName, !name.isEmpty { return name }
            return "Module \(grade.moduleID)"
        })
        return names.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    static func resolvedBMSSubjectNames(
        from grades: [ExtranetGrade],
        includedSubjects: Set<String>,
        excludedSubjects: Set<String>
    ) -> Set<String> {
        let allNames = distinctSubjectNames(from: grades)
        var selected = Set<String>()

        for name in allNames {
            if excludedSubjects.contains(name) { continue }
            if includedSubjects.contains(name) {
                selected.insert(name)
                continue
            }
            let sampleGrade = grades.first { ($0.moduleName ?? "Module \($0.moduleID)") == name }
            if isLikelyBMSSubject(name: name, institutionName: sampleGrade?.institutionName) {
                selected.insert(name)
            }
        }

        // If user has no explicit excludes/includes and zero keyword matches (e.g. non-standard BMS naming),
        // fall back to including all subjects rather than showing an empty screen when toggled/selected.
        return selected
    }

    static func evaluate(
        grades: [ExtranetGrade],
        includedSubjects: Set<String>,
        excludedSubjects: Set<String>,
        customWeightsByGradeID: [String: String],
        roundSubjectsToHalfGrade: Bool
    ) -> BMSPromotionResult {
        let activeSubjects = resolvedBMSSubjectNames(
            from: grades,
            includedSubjects: includedSubjects,
            excludedSubjects: excludedSubjects
        )

        let grouped = Dictionary(grouping: grades) { grade in
            if let name = grade.moduleName, !name.isEmpty { return name }
            return "Module \(grade.moduleID)"
        }

        var subjectAverages: [BMSSubjectAverage] = []
        for subjectName in activeSubjects {
            guard let subjectGrades = grouped[subjectName], !subjectGrades.isEmpty else { continue }

            var usedEqualFallback = false
            var entries: [(grade: Double, weight: Double)] = []
            for g in subjectGrades {
                if let customRaw = customWeightsByGradeID[g.id],
                   let customWeight = GradeWeight.parse(customRaw) {
                    entries.append((g.grade, customWeight))
                } else if let apiWeight = g.weight, apiWeight > 0 {
                    entries.append((g.grade, apiWeight))
                } else {
                    usedEqualFallback = true
                    entries.append((g.grade, 1.0))
                }
            }

            guard let exact = GradeCalculator.weightedAverage(entries: entries) else { continue }
            let rounded = GradeCalculator.roundToHalfGrade(exact)
            let effective = roundSubjectsToHalfGrade ? rounded : exact

            subjectAverages.append(
                BMSSubjectAverage(
                    subjectName: subjectName,
                    grades: subjectGrades.sorted { ($0.createdAt ?? .distantPast) > ($1.createdAt ?? .distantPast) },
                    exactAverage: exact,
                    roundedAverage: rounded,
                    effectiveGrade: effective,
                    usedDefaultEqualWeights: usedEqualFallback
                )
            )
        }

        return BMSPromotionResult.evaluate(subjects: subjectAverages)
    }
}
