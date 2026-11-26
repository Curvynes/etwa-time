import Foundation

// MARK: - Swiss Grade Weight Parsing & Formatting

enum GradeWeight {
    /// Parses integers (`"1"`), decimals (`"0.5"`, `"0,25"`), or fractions (`"1/20"`, `"1/3"`).
    static func parse(_ raw: String) -> Double? {
        let trimmed = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard !trimmed.isEmpty else { return nil }

        if trimmed.hasSuffix("%") {
            guard let value = Double(trimmed.dropLast().trimmingCharacters(in: .whitespaces)), value.isFinite, value > 0 else { return nil }
            return value / 100
        }
        if trimmed.contains("/") {
            let parts = trimmed.split(separator: "/", omittingEmptySubsequences: false)
            guard parts.count == 2,
                  let numerator = Double(parts[0].trimmingCharacters(in: .whitespaces)),
                  let denominator = Double(parts[1].trimmingCharacters(in: .whitespaces)),
                  numerator.isFinite,
                  denominator.isFinite,
                  denominator > 0 else {
                return nil
            }
            let result = numerator / denominator
            return result.isFinite && result > 0 ? result : nil
        }

        guard let value = Double(trimmed), value.isFinite, value > 0 else { return nil }
        return value
    }

    /// Formats a numeric weight cleanly as integer, decimal, or fraction (`"1"`, `"0.5"`, `"1/20"`).
    static func format(_ value: Double, rawDisplay: String? = nil) -> String {
        if let rawDisplay = rawDisplay?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawDisplay.isEmpty,
           parse(rawDisplay) != nil {
            return rawDisplay
        }

        guard value.isFinite, value > 0 else {
            return "1"
        }

        // Preserve clean reduced fractions (e.g. 1/3, 2/3, 1/6, 1/8, 1/20, 3/20)
        // while keeping clean decimals (0.5, 0.25, 0.75, 0.1, 0.2, 0.4, 0.6, 0.8) in decimal form.
        let knownDenominators = [2, 3, 4, 5, 6, 8, 10, 12, 15, 20, 25]
        let decimalPreferredDenominators: Set<Int> = [2, 4, 5, 10]
        if value < 1.0 {
            for denom in knownDenominators {
                let numer = (value * Double(denom)).rounded()
                let n = Int(numer)
                guard n >= 1, n < denom, gcd(n, denom) == 1 else { continue }
                if abs(value - (Double(n) / Double(denom))) < 0.0005 {
                    if decimalPreferredDenominators.contains(denom) {
                        break
                    }
                    return "\(n)/\(denom)"
                }
            }
        }

        let rounded = value.rounded()
        if abs(value - rounded) < 0.0005, rounded < Double(Int.max / 2) {
            return String(Int(rounded))
        }

        let formatted = String(format: "%.4f", value)
            .replacingOccurrences(of: #"0+$"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\.$"#, with: "", options: .regularExpression)
        return formatted
    }

    private static func gcd(_ a: Int, _ b: Int) -> Int {
        var x = abs(a)
        var y = abs(b)
        while y != 0 {
            let remainder = x % y
            x = y
            y = remainder
        }
        return max(1, x)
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
        guard value.isFinite else { return value }
        return (value * 2.0).rounded(.toNearestOrAwayFromZero) / 2.0
    }

    static func weightedAverage(entries: [(grade: Double, weight: Double)]) -> Double? {
        let valid = entries.filter { $0.weight.isFinite && $0.weight > 0 && $0.grade.isFinite && $0.grade >= 1.0 && $0.grade <= 6.0 }
        let totalWeight = valid.reduce(0.0) { $0 + $1.weight }
        guard totalWeight.isFinite, totalWeight > 0 else { return nil }
        let sum = valid.reduce(0.0) { $0 + ($1.grade * $1.weight) }
        guard sum.isFinite else { return nil }
        return sum / totalWeight
    }

    /// Solves: `(sum(g_i * w_i) + x * w_next) / (sum(w_i) + w_next) = targetAverage`.
    static func requiredGrade(
        currentEntries: [(grade: Double, weight: Double)],
        targetAverage: Double,
        nextWeight: Double
    ) -> RequiredGradeOutcome? {
        guard nextWeight.isFinite, nextWeight > 0,
              targetAverage.isFinite, targetAverage >= 1.0, targetAverage <= 6.0 else {
            return nil
        }

        let valid = currentEntries.filter { $0.weight.isFinite && $0.weight > 0 && $0.grade.isFinite }
        let currentWeight = valid.reduce(0.0) { $0 + $1.weight }
        let currentWeightedSum = valid.reduce(0.0) { $0 + ($1.grade * $1.weight) }
        let totalWeight = currentWeight + nextWeight
        guard currentWeight.isFinite, currentWeightedSum.isFinite, totalWeight.isFinite else {
            return nil
        }

        let required = (targetAverage * totalWeight - currentWeightedSum) / nextWeight
        guard required.isFinite else { return nil }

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
        let inst = (institutionName ?? "").lowercased()
        if !inst.isEmpty {
            if inst.contains("bms") || inst.contains("berufsmatur") {
                return true
            }
            if inst.contains("bbc") || inst.contains("ük") || inst.contains("uek")
                || inst.contains("berufsschule") || inst.contains("berufsfachschule") {
                return false
            }
        }
        let combined = "\(name) \(inst)".lowercased()
        return bmsSubjectKeywords.contains { combined.contains($0) }
    }

    static func distinctSubjectNames(from grades: [ExtranetGrade]) -> [String] {
        let names = Set(grades.map { GradeAggregationHelper.subjectName(for: $0) })
        return names.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    static func resolvedBMSSubjectNames(
        from grades: [ExtranetGrade],
        includedSubjects: Set<String>,
        excludedSubjects: Set<String>
    ) -> Set<String> {
        let eligible = grades.filter {
            let explicit = GradeAggregationHelper.explicitManualSchool(for: $0)
            return explicit == nil || explicit == .bms
        }
        let allNames = distinctSubjectNames(from: eligible)
        var selected = Set<String>()

        for name in allNames {
            if excludedSubjects.contains(name) { continue }
            if includedSubjects.contains(name) {
                selected.insert(name)
                continue
            }
            let matchingGrades = eligible.filter { GradeAggregationHelper.subjectName(for: $0) == name }
            if matchingGrades.contains(where: { GradeAggregationHelper.explicitManualSchool(for: $0) == .bms })
                || matchingGrades.first.map({ isLikelyBMSSubject(name: name, institutionName: $0.institutionName) }) == true {
                selected.insert(name)
            }
        }

        return selected
    }

    static func evaluate(
        grades: [ExtranetGrade],
        includedSubjects: Set<String>,
        excludedSubjects: Set<String>,
        customWeightsByGradeID: [String: String],
        roundSubjectsToHalfGrade: Bool
    ) -> BMSPromotionResult {
        let eligible = grades.filter {
            let explicit = GradeAggregationHelper.explicitManualSchool(for: $0)
            return explicit == nil || explicit == .bms
        }
        let activeSubjects = resolvedBMSSubjectNames(
            from: eligible,
            includedSubjects: includedSubjects,
            excludedSubjects: excludedSubjects
        )

        let grouped = Dictionary(grouping: eligible) { grade in
            GradeAggregationHelper.subjectName(for: grade)
        }

        var subjectAverages: [BMSSubjectAverage] = []
        for subjectName in activeSubjects {
            guard let subjectGrades = grouped[subjectName], !subjectGrades.isEmpty else { continue }
            let stats = GradeAggregationHelper.computeWeightedStats(
                for: subjectGrades,
                customWeightsByGradeID: customWeightsByGradeID
            )
            guard let exact = stats.exactAverage else { continue }
            let rounded = GradeCalculator.roundToHalfGrade(exact)
            let effective = roundSubjectsToHalfGrade ? rounded : exact

            subjectAverages.append(
                BMSSubjectAverage(
                    subjectName: subjectName,
                    grades: stats.sortedGrades,
                    exactAverage: exact,
                    roundedAverage: rounded,
                    effectiveGrade: effective,
                    usedDefaultEqualWeights: stats.usedEqualFallback
                )
            )
        }

        return BMSPromotionResult.evaluate(subjects: subjectAverages)
    }
}

// MARK: - School, Subject, Bbc ÜK & Berufsschule Grade Summaries

enum SchoolGradeCategory: String, CaseIterable, Codable, Identifiable, Sendable {
    case berufsschule
    case bbc
    case bms

    var id: String { rawValue }

    var institutionTag: String {
        switch self {
        case .berufsschule: return "Berufsschule"
        case .bbc: return "Bbc ÜK"
        case .bms: return "BMS"
        }
    }

    func displayLabel(language: AppLanguage) -> String {
        switch self {
        case .berufsschule: return "Berufsschule"
        case .bbc: return L10n(language).segBbcGrades
        case .bms: return "BMS"
        }
    }
}

struct SubjectAverageSummary: Identifiable, Equatable, Sendable {
    var id: String { subjectName }
    let subjectName: String
    let schoolCategory: SchoolGradeCategory
    let grades: [ExtranetGrade]
    let exactAverage: Double
    let roundedAverage: Double
    let strictWeightedAverage: Double?
    let usedDefaultEqualWeights: Bool

    var isPassing: Bool {
        exactAverage >= 4.0 - 1e-9
    }
}

struct SchoolGradeSummary: Identifiable, Equatable, Sendable {
    var id: String { category.rawValue }
    let category: SchoolGradeCategory
    let title: String
    let subjectAverages: [SubjectAverageSummary]
    let gradeCount: Int
    let overallAverage: Double?
    let strictWeightedAverage: Double?
    let failingSubjectCount: Int
}

struct BerufsschuleEvaluationResult: Equatable, Sendable {
    let subjects: [SubjectAverageSummary]
    let overallAverage: Double?
    let strictWeightedAverage: Double?
    let gradeCount: Int
    let passingCount: Int
    let failingCount: Int
}

struct SchoolCategoryEvaluationResult: Equatable, Sendable {
    let category: SchoolGradeCategory
    let subjects: [SubjectAverageSummary]
    let overallAverage: Double?
    let strictWeightedAverage: Double?
    let gradeCount: Int
    let passingCount: Int
    let failingCount: Int
}

private enum GradeAggregationHelper {
    static func subjectName(for grade: ExtranetGrade) -> String {
        if let name = grade.moduleName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            return name
        }
        return "Module \(grade.moduleID)"
    }

    static func explicitManualSchool(for grade: ExtranetGrade) -> SchoolGradeCategory? {
        guard let gb = grade.gradeBookID else { return nil }
        if gb.hasPrefix("tam-") {
            let institution = (grade.institutionName ?? "").lowercased()
            if institution.contains("bms") { return .bms }
            if institution.contains("berufsschule") { return .berufsschule }
        }
        guard gb.hasPrefix("manual-") else { return nil }
        let raw = String(gb.dropFirst("manual-".count))
        return SchoolGradeCategory(rawValue: raw)
    }

    static func extractModuleNumber(from name: String) -> String? {
        let lower = name.lowercased()
        let pattern = #"(?:^|[^a-z0-9])(?:modul[e]?\s*|m\s*)?(\d{3})(?:$|[^0-9a-z])"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: lower, range: NSRange(lower.startIndex..., in: lower)),
              let range = Range(match.range(at: 1), in: lower) else {
            return nil
        }
        return String(lower[range])
    }

    static func resolvedSubjects(
        for category: SchoolGradeCategory,
        grades: [ExtranetGrade],
        includedSubjects: Set<String>,
        excludedSubjects: Set<String>,
        autoMatch: (String, String?) -> Bool
    ) -> Set<String> {
        let eligible = grades.filter {
            let explicit = explicitManualSchool(for: $0)
            return explicit == nil || explicit == category
        }
        let allNames = BMSPromotionEvaluator.distinctSubjectNames(from: eligible)
        var selected = Set<String>()

        for name in allNames {
            if excludedSubjects.contains(name) { continue }
            if includedSubjects.contains(name) {
                selected.insert(name)
                continue
            }
            let matching = eligible.filter { subjectName(for: $0) == name }
            if matching.contains(where: { explicitManualSchool(for: $0) == category })
                || matching.first.map({ autoMatch(name, $0.institutionName) }) == true {
                selected.insert(name)
            }
        }
        return selected
    }

    static func evaluateCategory(
        _ category: SchoolGradeCategory,
        grades: [ExtranetGrade],
        includedSubjects: Set<String>,
        excludedSubjects: Set<String>,
        customWeightsByGradeID: [String: String],
        autoMatch: (String, String?) -> Bool
    ) -> SchoolCategoryEvaluationResult {
        let eligible = grades.filter {
            let explicit = explicitManualSchool(for: $0)
            return explicit == nil || explicit == category
        }
        let activeSubjects = resolvedSubjects(
            for: category,
            grades: eligible,
            includedSubjects: includedSubjects,
            excludedSubjects: excludedSubjects,
            autoMatch: autoMatch
        )
        let grouped = Dictionary(grouping: eligible) { subjectName(for: $0) }

        var summaries: [SubjectAverageSummary] = []
        for subject in activeSubjects {
            guard let subjectGrades = grouped[subject], !subjectGrades.isEmpty else { continue }
            let stats = computeWeightedStats(for: subjectGrades, customWeightsByGradeID: customWeightsByGradeID)
            guard let exact = stats.exactAverage else { continue }
            summaries.append(
                SubjectAverageSummary(
                    subjectName: subject,
                    schoolCategory: category,
                    grades: stats.sortedGrades,
                    exactAverage: exact,
                    roundedAverage: GradeCalculator.roundToHalfGrade(exact),
                    strictWeightedAverage: stats.strictAverage,
                    usedDefaultEqualWeights: stats.usedEqualFallback
                )
            )
        }

        summaries.sort { $0.subjectName.localizedCaseInsensitiveCompare($1.subjectName) == .orderedAscending }
        let allSubjectGrades = summaries.flatMap(\.grades)
        let overall = summaries.isEmpty
            ? nil
            : summaries.reduce(0.0) { $0 + $1.exactAverage } / Double(summaries.count)
        let strict = GradeWeightingSummary.evaluate(grades: allSubjectGrades, customWeights: customWeightsByGradeID).weightedAverage
        let passing = summaries.filter(\.isPassing).count
        let failing = summaries.count - passing

        return SchoolCategoryEvaluationResult(
            category: category,
            subjects: summaries,
            overallAverage: overall,
            strictWeightedAverage: strict,
            gradeCount: allSubjectGrades.count,
            passingCount: passing,
            failingCount: failing
        )
    }

    static func computeWeightedStats(
        for grades: [ExtranetGrade],
        customWeightsByGradeID: [String: String]
    ) -> (
        sortedGrades: [ExtranetGrade],
        exactAverage: Double?,
        strictAverage: Double?,
        usedEqualFallback: Bool
    ) {
        let sorted = ImportedGradeWeights.resolved(grades, customWeights: customWeightsByGradeID)
            .sorted { ($0.createdAt ?? .distantPast) > ($1.createdAt ?? .distantPast) }
        var usedEqualFallback = false
        var entries: [(grade: Double, weight: Double)] = []
        for g in sorted {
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
        let exact = GradeCalculator.weightedAverage(entries: entries)
        let strict = GradeWeightingSummary.evaluate(grades: sorted, customWeights: customWeightsByGradeID).weightedAverage
        return (sorted, exact, strict, usedEqualFallback)
    }
}

enum BBCGradeEvaluator {
    private static let bbcKeywords: [String] = [
        "bbc", "ük", "uek", "überbetrieblich", "basislehrjahr"
    ]
    private static let bbcUKModuleNumbers: Set<String> = [
        "101", "106", "187", "210", "293", "294", "295", "335"
    ]

    static func isLikelyBBCSubject(name: String, institutionName: String? = nil) -> Bool {
        let inst = (institutionName ?? "").lowercased()
        let combined = "\(name) \(inst)".lowercased()
        if let number = GradeAggregationHelper.extractModuleNumber(from: name), ["431", "162"].contains(number) { return false }
        if name.lowercased().contains("applikationsentwicklung") || name.lowercased().contains("einstieg programmierung") { return true }
        if bbcKeywords.contains(where: { combined.contains($0) }) {
            return true
        }
        if !inst.isEmpty && (inst.contains("bms") || inst.contains("berufsmatur")) {
            return false
        }
        if let moduleNumber = GradeAggregationHelper.extractModuleNumber(from: name),
           bbcUKModuleNumbers.contains(moduleNumber) {
            return true
        }
        return false
    }

    static func resolvedSubjectNames(
        from grades: [ExtranetGrade],
        includedSubjects: Set<String>,
        excludedSubjects: Set<String>
    ) -> Set<String> {
        GradeAggregationHelper.resolvedSubjects(
            for: .bbc,
            grades: grades,
            includedSubjects: includedSubjects,
            excludedSubjects: excludedSubjects,
            autoMatch: isLikelyBBCSubject(name:institutionName:)
        )
    }

    static func evaluate(
        grades: [ExtranetGrade],
        includedSubjects: Set<String>,
        excludedSubjects: Set<String>,
        customWeightsByGradeID: [String: String]
    ) -> SchoolCategoryEvaluationResult {
        GradeAggregationHelper.evaluateCategory(
            .bbc,
            grades: grades,
            includedSubjects: includedSubjects,
            excludedSubjects: excludedSubjects,
            customWeightsByGradeID: customWeightsByGradeID,
            autoMatch: isLikelyBBCSubject(name:institutionName:)
        )
    }
}

enum BerufsschuleGradeEvaluator {
    private static let berufsschuleKeywords: [String] = [
        "berufsschule", "berufsfachschule", "berufskunde", "fachkunde",
        "ict", "informatik", "applikationsentwicklung", "systemtechnik",
        "plattformentwicklung", "betriebsinformatik", "netzwerk", "datenbank",
        "abu", "allgemeinbildung", "modul ", "module ",
        "tbz", "gibb", "bbw", "bzu", "bzz", "bsb",
        "bzlt", "bfs", "bsr", "gbw", "sport"
    ]

    static func isLikelyBerufsschuleSubject(name: String, institutionName: String? = nil) -> Bool {
        if BBCGradeEvaluator.isLikelyBBCSubject(name: name, institutionName: institutionName) {
            return false
        }

        let inst = (institutionName ?? "").lowercased()
        if !inst.isEmpty {
            let instHasBMS = inst.contains("bms") || inst.contains("berufsmatur")
            let instHasBerufsschule = inst.contains("berufsschule")
                || inst.contains("berufsfachschule")
                || inst.contains("tbz")
                || inst.contains("gibb")
                || inst.contains("bbw")
                || inst.contains("bzu")
                || inst.contains("bzz")
                || inst.contains("bsb")
            if instHasBerufsschule && !instHasBMS {
                return true
            }
            if instHasBMS {
                return false
            }
        }

        let combined = "\(name) \(inst)".lowercased()
        if isModuleCodeSubject(name) || berufsschuleKeywords.contains(where: { combined.contains($0) }) {
            return true
        }
        return !BMSPromotionEvaluator.isLikelyBMSSubject(name: name, institutionName: institutionName)
    }

    private static func isModuleCodeSubject(_ name: String) -> Bool {
        GradeAggregationHelper.extractModuleNumber(from: name) != nil
    }

    static func resolvedSubjectNames(
        from grades: [ExtranetGrade],
        includedSubjects: Set<String>,
        excludedSubjects: Set<String>
    ) -> Set<String> {
        GradeAggregationHelper.resolvedSubjects(
            for: .berufsschule,
            grades: grades,
            includedSubjects: includedSubjects,
            excludedSubjects: excludedSubjects,
            autoMatch: isLikelyBerufsschuleSubject(name:institutionName:)
        )
    }

    static func evaluate(
        grades: [ExtranetGrade],
        includedSubjects: Set<String>,
        excludedSubjects: Set<String>,
        customWeightsByGradeID: [String: String]
    ) -> BerufsschuleEvaluationResult {
        let result = GradeAggregationHelper.evaluateCategory(
            .berufsschule,
            grades: grades,
            includedSubjects: includedSubjects,
            excludedSubjects: excludedSubjects,
            customWeightsByGradeID: customWeightsByGradeID,
            autoMatch: isLikelyBerufsschuleSubject(name:institutionName:)
        )
        return BerufsschuleEvaluationResult(
            subjects: result.subjects,
            overallAverage: result.overallAverage,
            strictWeightedAverage: result.strictWeightedAverage,
            gradeCount: result.gradeCount,
            passingCount: result.passingCount,
            failingCount: result.failingCount
        )
    }

    static func summarizeBySubject(
        grades: [ExtranetGrade],
        bmsIncludedSubjects: Set<String> = [],
        bmsExcludedSubjects: Set<String> = [],
        berufsschuleIncludedSubjects: Set<String> = [],
        berufsschuleExcludedSubjects: Set<String> = [],
        bbcIncludedSubjects: Set<String> = [],
        bbcExcludedSubjects: Set<String> = [],
        customWeightsByGradeID: [String: String] = [:]
    ) -> [SubjectAverageSummary] {
        let bmsSet = BMSPromotionEvaluator.resolvedBMSSubjectNames(
            from: grades,
            includedSubjects: bmsIncludedSubjects,
            excludedSubjects: bmsExcludedSubjects
        )
        let bbcSet = BBCGradeEvaluator.resolvedSubjectNames(
            from: grades,
            includedSubjects: bbcIncludedSubjects,
            excludedSubjects: bbcExcludedSubjects
        )
        let grouped = Dictionary(grouping: grades) { GradeAggregationHelper.subjectName(for: $0) }

        var summaries: [SubjectAverageSummary] = []
        for (subjectName, subjectGrades) in grouped {
            let stats = GradeAggregationHelper.computeWeightedStats(
                for: subjectGrades,
                customWeightsByGradeID: customWeightsByGradeID
            )
            guard let exact = stats.exactAverage else { continue }

            let explicit = subjectGrades.compactMap { GradeAggregationHelper.explicitManualSchool(for: $0) }.first
            let category: SchoolGradeCategory
            if let explicit {
                category = explicit
            } else if bbcIncludedSubjects.contains(subjectName) && !bbcExcludedSubjects.contains(subjectName) {
                category = .bbc
            } else if berufsschuleIncludedSubjects.contains(subjectName) && !bmsIncludedSubjects.contains(subjectName) {
                category = .berufsschule
            } else if bmsIncludedSubjects.contains(subjectName) && !bmsExcludedSubjects.contains(subjectName) {
                category = .bms
            } else if bbcSet.contains(subjectName) && !bbcExcludedSubjects.contains(subjectName) {
                category = .bbc
            } else if isLikelyBerufsschuleSubject(name: subjectName, institutionName: subjectGrades.first?.institutionName) && !berufsschuleExcludedSubjects.contains(subjectName) {
                category = .berufsschule
            } else if bmsSet.contains(subjectName) {
                category = .bms
            } else {
                category = .berufsschule
            }

            summaries.append(
                SubjectAverageSummary(
                    subjectName: subjectName,
                    schoolCategory: category,
                    grades: stats.sortedGrades,
                    exactAverage: exact,
                    roundedAverage: GradeCalculator.roundToHalfGrade(exact),
                    strictWeightedAverage: stats.strictAverage,
                    usedDefaultEqualWeights: stats.usedEqualFallback
                )
            )
        }

        return summaries.sorted { $0.subjectName.localizedCaseInsensitiveCompare($1.subjectName) == .orderedAscending }
    }

    static func summarizeBySchool(
        grades: [ExtranetGrade],
        language: AppLanguage,
        bmsIncludedSubjects: Set<String> = [],
        bmsExcludedSubjects: Set<String> = [],
        berufsschuleIncludedSubjects: Set<String> = [],
        berufsschuleExcludedSubjects: Set<String> = [],
        bbcIncludedSubjects: Set<String> = [],
        bbcExcludedSubjects: Set<String> = [],
        customWeightsByGradeID: [String: String] = [:]
    ) -> [SchoolGradeSummary] {
        let subjectSummaries = summarizeBySubject(
            grades: grades,
            bmsIncludedSubjects: bmsIncludedSubjects,
            bmsExcludedSubjects: bmsExcludedSubjects,
            berufsschuleIncludedSubjects: berufsschuleIncludedSubjects,
            berufsschuleExcludedSubjects: berufsschuleExcludedSubjects,
            bbcIncludedSubjects: bbcIncludedSubjects,
            bbcExcludedSubjects: bbcExcludedSubjects,
            customWeightsByGradeID: customWeightsByGradeID
        )

        return SchoolGradeCategory.allCases.compactMap { category in
            let subjects = subjectSummaries.filter { $0.schoolCategory == category }
            guard !subjects.isEmpty else { return nil }
            let categoryGrades = subjects.flatMap(\.grades)
            let overall = subjects.reduce(0.0) { $0 + $1.exactAverage } / Double(subjects.count)
            let strict = GradeWeightingSummary.evaluate(grades: categoryGrades, customWeights: customWeightsByGradeID).weightedAverage
            let failing = subjects.filter { !$0.isPassing }.count
            return SchoolGradeSummary(
                category: category,
                title: category.displayLabel(language: language),
                subjectAverages: subjects,
                gradeCount: categoryGrades.count,
                overallAverage: overall,
                strictWeightedAverage: strict,
                failingSubjectCount: failing
            )
        }
    }
}

/// Resolves the final component of M162 against the explicitly weighted partial assessments.
enum ImportedGradeWeights {
    static func resolved(_ grades: [ExtranetGrade], customWeights: [String: String] = [:]) -> [ExtranetGrade] {
        let eligible = grades.filter {
            !$0.id.hasPrefix("manual-") && GradeAggregationHelper.extractModuleNumber(from: $0.moduleName ?? "") == "162"
        }
        let grouped = Dictionary(grouping: eligible) { "\($0.moduleID)|\($0.semester ?? "")" }
        var replacements: [String: Double] = [:]
        for components in grouped.values {
            let remainder = components.filter { $0.weight == 1 && customWeights[$0.id] == nil }
            guard remainder.count == 1 else { continue }
            let partials = components.filter { $0.id != remainder[0].id }
            let weights = partials.compactMap { grade in
                customWeights[grade.id].flatMap(GradeWeight.parse) ?? grade.weight
            }
            guard !weights.isEmpty, weights.count == partials.count,
                  weights.allSatisfy({ $0 > 0 && $0 < 1 }) else { continue }
            let total = weights.reduce(0, +)
            guard total > 0 && total < 1 else { continue }
            replacements[remainder[0].id] = 1 - total
        }
        return grades.map { grade in
            guard let weight = replacements[grade.id] else { return grade }
            var result = grade
            result.weight = weight
            result.weightDisplay = nil
            return result
        }
    }
}

/// Extranet can mirror an exam already imported directly from TAM, using its upload date instead of its exam date.
enum GradeImportReconciler {
    static func merge(extranet: [ExtranetGrade], tam: [ExtranetGrade], manual: [ExtranetGrade]) -> [ExtranetGrade] {
        var seen = Set<String>()
        let direct = tam.filter { grade in
            let key = "\(grade.personID)|\(subjectKey(grade))|\(grade.comment ?? "")|\(grade.grade)|\(grade.weight ?? -1)|\(grade.createdAt?.timeIntervalSince1970 ?? 0)"
            return seen.insert(key).inserted
        }
        var mirroredIDs = Set<String>()
        for grade in direct {
            guard let examDate = grade.createdAt else { continue }
            let candidates = extranet.filter { copy in
                guard !mirroredIDs.contains(copy.id), subjectKey(copy) == subjectKey(grade),
                      abs(copy.grade - grade.grade) < 0.000001,
                      let weight = copy.weight, let directWeight = grade.weight,
                      abs(weight - directWeight) < 0.000001,
                      let uploaded = copy.createdAt, uploaded >= examDate,
                      uploaded.timeIntervalSince(examDate) < 180 * 86_400 else { return false }
                let institution = grade.institutionName ?? ""
                let isBMS = institution.localizedCaseInsensitiveContains("BMS")
                guard isBMS
                    ? BMSPromotionEvaluator.isLikelyBMSSubject(name: copy.moduleName ?? "", institutionName: copy.institutionName)
                    : BerufsschuleGradeEvaluator.isLikelyBerufsschuleSubject(name: copy.moduleName ?? "", institutionName: copy.institutionName) else { return false }
                let title = copy.comment?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                return title.isEmpty || title.localizedCaseInsensitiveCompare(grade.comment ?? "") == .orderedSame
            }.sorted { ($0.createdAt ?? .distantFuture) < ($1.createdAt ?? .distantFuture) }
            if let copy = candidates.first { mirroredIDs.insert(copy.id) }
        }
        var uniqueAPI = Set<String>()
        return extranet.filter { !mirroredIDs.contains($0.id) && uniqueAPI.insert($0.id).inserted } + direct + manual
    }

    private static func subjectKey(_ grade: ExtranetGrade) -> String {
        TAMIntranetService.canonicalSubject(grade.moduleName ?? grade.moduleID)
            .trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
