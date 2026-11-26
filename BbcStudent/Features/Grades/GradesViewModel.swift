import Foundation

enum GradesSectionTab: String, CaseIterable, Identifiable {
    case berufsschule
    case bbc
    case bms

    var id: String { rawValue }

    var schoolCategory: SchoolGradeCategory {
        switch self {
        case .berufsschule: return .berufsschule
        case .bbc: return .bbc
        case .bms: return .bms
        }
    }

    func title(_ l10n: L10n) -> String {
        switch self {
        case .berufsschule: return l10n.segBerufsschule
        case .bbc: return l10n.segBbcGrades
        case .bms: return l10n.segBMS
        }
    }
}

struct SubjectCardItem: Identifiable, Equatable {
    var id: String { subjectName }
    let subjectName: String
    let grades: [ExtranetGrade]
    let exactAverage: Double
    let roundedAverage: Double
    let displayGrade: Double
    let isPassing: Bool
    let usedDefaultEqualWeights: Bool
}

struct SchoolTabSummary: Equatable {
    let subjects: [SubjectCardItem]
    let overallAverage: Double?
    let gradeCount: Int
    let passingCount: Int
    let failingCount: Int
}

@MainActor
struct GradesViewModel {
    let store: AppStore

    var l10n: L10n {
        L10n(store.preferences.language)
    }

    var visibleTabs: [GradesSectionTab] {
        store.preferences.showBMSTab ? [.berufsschule, .bbc, .bms] : [.berufsschule, .bbc]
    }

    /// Combines synced Extranet grades, TAM imported grades, and user-entered manual grades, newest first.
    var combinedGrades: [ExtranetGrade] {
        let extranet = ExtranetService.enrichGrades(store.extranetSnapshot?.grades ?? [], with: store.extranetSnapshot?.gradeBooks ?? [])
        var seenTAM = Set<String>()
        let tam = store.tamImportedGrades.compactMap { grade -> ExtranetGrade? in
            var grade = grade
            grade.moduleName = TAMIntranetService.canonicalSubject(grade.moduleName ?? grade.moduleID)
            let subject = grade.moduleName ?? ""
            // Discard legacy duplicates made from a nested table's entire text content.
            guard !subject.lowercased().contains("titelwertdatumgewichtung") else { return nil }
            guard !["noten", "notenübersicht", "übersicht", "durchschnitt", "total"].contains(subject.lowercased()) else { return nil }
            let key = "\(grade.personID)|\(subject.lowercased())|\(grade.comment?.lowercased() ?? "")|\(grade.grade)|\(grade.createdAt?.timeIntervalSince1970 ?? 0)|\(grade.weight ?? -1)"
            guard seenTAM.insert(key).inserted else { return nil }
            // Correct the legacy importer that tagged every TAM portal as BMS.
            if grade.personID == "tam-\(store.preferences.tam.vocationalSchoolSlug)",
               store.preferences.tam.vocationalSchoolSlug != store.preferences.tam.schoolSlug {
                grade.institutionName = "Berufsschule · \(store.preferences.tam.vocationalSchoolSlug.uppercased())"
            }
            return grade
        }
        let manual = store.preferences.manualGrades.map { $0.toExtranetGrade() }
        let reconciled = GradeImportReconciler.merge(extranet: extranet, tam: tam, manual: manual)
        return ImportedGradeWeights.resolved(reconciled, customWeights: store.preferences.customWeightsByGradeID).map { grade in
            var grade = grade
            if ExtranetGrade.semesterLabel(grade.semester) == nil {
                if let year = store.extranetSnapshot?.profile?.apprenticeshipYear {
                    grade.semester = Self.inferredSemester(gradeDate: grade.createdAt, apprenticeshipYear: year)
                } else {
                    // For profiles without an apprenticeship year, anchor terms to the first recorded school year.
                    let firstDate = extranet.compactMap(\.createdAt).min()
                    grade.semester = Self.semesterSinceFirstGrade(gradeDate: grade.createdAt, firstGradeDate: firstDate)
                }
            }
            return grade
        }
            .sorted { ($0.createdAt ?? .distantPast) > ($1.createdAt ?? .distantPast) }
    }

    static func inferredSemester(gradeDate: Date?, apprenticeshipYear: Int?, now: Date = Date()) -> String? {
        guard let apprenticeshipYear, (1...6).contains(apprenticeshipYear), let gradeDate, gradeDate <= now else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Zurich")!
        func academicYear(_ date: Date) -> Int {
            calendar.component(.year, from: date) - (calendar.component(.month, from: date) < 8 ? 1 : 0)
        }
        let year = apprenticeshipYear + academicYear(gradeDate) - academicYear(now)
        let month = calendar.component(.month, from: gradeDate)
        let term = 2 * year - ((month >= 8 || month == 1) ? 1 : 0)
        return ExtranetGrade.semesterLabel(String(term))
    }

    static func semesterSinceFirstGrade(gradeDate: Date?, firstGradeDate: Date?) -> String? {
        guard let gradeDate, let firstGradeDate else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Zurich")!
        let firstMonth = calendar.component(.month, from: firstGradeDate)
        let startYear = calendar.component(.year, from: firstGradeDate) - (firstMonth < 8 ? 1 : 0)
        let month = calendar.component(.month, from: gradeDate)
        let year = calendar.component(.year, from: gradeDate) - (month < 8 ? 1 : 0)
        return ExtranetGrade.semesterLabel(String((year - startYear) * 2 + ((month >= 8 || month == 1) ? 1 : 2)))
    }

    var allExtranetGrades: [ExtranetGrade] {
        combinedGrades
    }

    var distinctSubjectNames: [String] {
        BMSPromotionEvaluator.distinctSubjectNames(from: combinedGrades)
    }

    var berufsschuleSummary: SchoolTabSummary {
        let result = BerufsschuleGradeEvaluator.evaluate(
            grades: combinedGrades,
            includedSubjects: Set(store.preferences.berufsschuleIncludedSubjects),
            excludedSubjects: Set(store.preferences.berufsschuleExcludedSubjects),
            customWeightsByGradeID: store.preferences.customWeightsByGradeID
        )
        return SchoolTabSummary(
            subjects: Self.cardItems(from: result.subjects),
            overallAverage: result.overallAverage,
            gradeCount: result.gradeCount,
            passingCount: result.passingCount,
            failingCount: result.failingCount
        )
    }

    var activeBerufsschuleSubjectSet: Set<String> {
        BerufsschuleGradeEvaluator.resolvedSubjectNames(
            from: combinedGrades,
            includedSubjects: Set(store.preferences.berufsschuleIncludedSubjects),
            excludedSubjects: Set(store.preferences.berufsschuleExcludedSubjects)
        )
    }

    var bbcEvaluation: SchoolCategoryEvaluationResult {
        BBCGradeEvaluator.evaluate(
            grades: combinedGrades,
            includedSubjects: Set(store.preferences.bbcIncludedSubjects),
            excludedSubjects: Set(store.preferences.bbcExcludedSubjects),
            customWeightsByGradeID: store.preferences.customWeightsByGradeID
        )
    }

    var bbcSummary: SchoolTabSummary {
        let result = bbcEvaluation
        return SchoolTabSummary(
            subjects: Self.cardItems(from: result.subjects),
            overallAverage: result.overallAverage,
            gradeCount: result.gradeCount,
            passingCount: result.passingCount,
            failingCount: result.failingCount
        )
    }

    var activeBBCSubjectSet: Set<String> {
        BBCGradeEvaluator.resolvedSubjectNames(
            from: combinedGrades,
            includedSubjects: Set(store.preferences.bbcIncludedSubjects),
            excludedSubjects: Set(store.preferences.bbcExcludedSubjects)
        )
    }

    var bmsEvaluation: BMSPromotionResult {
        BMSPromotionEvaluator.evaluate(
            grades: combinedGrades,
            includedSubjects: Set(store.preferences.bmsIncludedSubjects),
            excludedSubjects: Set(store.preferences.bmsExcludedSubjects),
            customWeightsByGradeID: store.preferences.customWeightsByGradeID,
            roundSubjectsToHalfGrade: store.preferences.bmsRoundToHalfGrade
        )
    }

    var activeBMSSubjectSet: Set<String> {
        BMSPromotionEvaluator.resolvedBMSSubjectNames(
            from: combinedGrades,
            includedSubjects: Set(store.preferences.bmsIncludedSubjects),
            excludedSubjects: Set(store.preferences.bmsExcludedSubjects)
        )
    }

    func subjectItems(for tab: GradesSectionTab, searchQuery: String) -> [SubjectCardItem] {
        let items: [SubjectCardItem]
        switch tab {
        case .berufsschule:
            items = berufsschuleSummary.subjects
        case .bbc:
            items = bbcSummary.subjects
        case .bms:
            items = bmsEvaluation.subjects.map { subject in
                SubjectCardItem(
                    subjectName: subject.subjectName,
                    grades: subject.grades,
                    exactAverage: subject.exactAverage,
                    roundedAverage: subject.roundedAverage,
                    displayGrade: subject.effectiveGrade,
                    isPassing: subject.isPassing,
                    usedDefaultEqualWeights: subject.usedDefaultEqualWeights
                )
            }
        }

        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return items }
        return items.filter { subject in
            subject.subjectName.localizedCaseInsensitiveContains(trimmed)
                || subject.grades.contains {
                    ($0.comment ?? "").localizedCaseInsensitiveContains(trimmed)
                        || ($0.semester ?? "").localizedCaseInsensitiveContains(trimmed)
                }
        }
    }

    var moodleCourseGrades: [MoodleCourseGrade] {
        (store.moodleSnapshot?.courseGrades ?? []).filter {
            let text = ($0.grade ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return !text.isEmpty && text != "-"
        }
    }

    private static func cardItems(from subjects: [SubjectAverageSummary]) -> [SubjectCardItem] {
        subjects.map { subject in
            SubjectCardItem(
                subjectName: subject.subjectName,
                grades: subject.grades,
                exactAverage: subject.exactAverage,
                roundedAverage: subject.roundedAverage,
                displayGrade: subject.exactAverage,
                isPassing: subject.isPassing,
                usedDefaultEqualWeights: subject.usedDefaultEqualWeights
            )
        }
    }

    /// Condenses verbose Extranet module titles (e.g. `"Modul 187: ICT-..."`) for compact labels.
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
