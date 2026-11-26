import XCTest
@testable import BbcStudent

final class DomainLogicTests: XCTestCase {
    func testPKCEChallengeMatchesRFC7636Vector() {
        // RFC 7636 Appendix B test vector
        let verifier = "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"
        let expectedChallenge = "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"
        XCTAssertEqual(PKCEPair.sha256Base64URL(verifier), expectedChallenge)
    }

    func testStrictGradeWeightingRefusesUnweightedAverage() {
        let mixedGrades = [
            ExtranetGrade(id: "1", personID: "p", moduleID: "m1", grade: 5.5, weight: 0.5),
            ExtranetGrade(id: "2", personID: "p", moduleID: "m1", grade: 4.5, weight: nil)
        ]

        let missingResult = GradeWeightingSummary.evaluate(grades: mixedGrades)
        XCTAssertNil(missingResult.weightedAverage)
        XCTAssertEqual(missingResult.gradeCount, 2)

        let weightedGrades = [
            ExtranetGrade(id: "1", personID: "p", moduleID: "m1", grade: 6.0, weight: 0.25),
            ExtranetGrade(id: "2", personID: "p", moduleID: "m1", grade: 4.0, weight: 0.75)
        ]

        let validResult = GradeWeightingSummary.evaluate(grades: weightedGrades)
        XCTAssertNotNil(validResult.weightedAverage)
        XCTAssertEqual(validResult.weightedAverage ?? 0, 4.5, accuracy: 0.0001)
    }

    func testICSParserExtractsSingleAndRecurringWeeklyEvents() throws {
        let ics = """
        BEGIN:VCALENDAR\r
        VERSION:2.0\r
        BEGIN:VEVENT\r
        UID:lesson-1\r
        SUMMARY:Modul 187\\, Praxis\r
        LOCATION:Bern Room 204\r
        DTSTART;TZID=Europe/Zurich:20261123T081500\r
        DTEND;TZID=Europe/Zurich:20261123T114500\r
        RRULE:FREQ=WEEKLY;COUNT=3\r
        END:VEVENT\r
        BEGIN:VEVENT\r
        UID:holiday-1\r
        SUMMARY:Bbc Info Day\r
        DTSTART;VALUE=DATE:20261125\r
        DTEND;VALUE=DATE:20261126\r
        END:VEVENT\r
        END:VCALENDAR\r
        """

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Europe/Zurich")
        formatter.dateFormat = "yyyy-MM-dd"

        let start = try XCTUnwrap(formatter.date(from: "2026-11-20"))
        let end = try XCTUnwrap(formatter.date(from: "2026-12-20"))

        let events = ICSParser.parseEvents(from: ics, windowStart: start, windowEnd: end)
        XCTAssertEqual(events.count, 4) // 3 weekly occurrences + 1 all-day event
        XCTAssertEqual(events.first?.title, "Modul 187, Praxis")
        XCTAssertEqual(events.first?.location, "Bern Room 204")
        XCTAssertTrue(events.contains(where: { $0.isAllDay && $0.title == "Bbc Info Day" }))
    }

    func testLocalCacheRoundTripAndFreshnessEvaluation() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("BbcStudentTests_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = LocalCacheStore(directoryURL: tempDir)
        let syncedAt = Date(timeIntervalSince1970: 1_795_000_000)
        try store.save(["A", "B"], key: "sample", syncedAt: syncedAt)

        let loaded = store.load([String].self, for: "sample")
        XCTAssertEqual(loaded?.payload, ["A", "B"])
        XCTAssertEqual(loaded?.syncedAt, syncedAt)

        XCTAssertEqual(
            SyncStatus.evaluateFreshness(syncedAt: syncedAt, isFromCache: true, now: syncedAt.addingTimeInterval(300)),
            .cached(syncedAt)
        )
        XCTAssertEqual(
            SyncStatus.evaluateFreshness(syncedAt: syncedAt, isFromCache: true, now: syncedAt.addingTimeInterval(60 * 60 * 10)),
            .stale(syncedAt)
        )
    }

    func testCalendarAggregatorDeduplicatesMoodleAssignmentEvents() {
        let dueDate = Date(timeIntervalSince1970: 1_795_500_000)
        let assignment = MoodleAssignment(id: 42, cmid: 900, courseID: 7, name: "Abgabe Projekt", dueDate: dueDate, courseName: "M187")
        let calendarEvent = MoodleCalendarEvent(
            id: 5001,
            name: "Abgabe Projekt",
            description: nil,
            location: nil,
            startDate: dueDate,
            durationSeconds: 0,
            eventType: "due",
            moduleName: "assign",
            instanceID: 42,
            courseID: 7,
            courseName: "M187",
            url: nil
        )
        let snapshot = MoodleSnapshot(
            siteInfo: nil,
            courses: [],
            assignments: [assignment],
            announcements: [],
            calendarEvents: [calendarEvent],
            courseGrades: [],
            courseContentsByID: [:],
            partialWarnings: []
        )

        let unified = CalendarAggregator.buildUnifiedEvents(
            extranet: nil,
            moodle: snapshot,
            icsEvents: [],
            includeExtranetSchoolDays: false,
            now: dueDate
        )

        XCTAssertEqual(unified.count, 1)
        XCTAssertEqual(unified.first?.category, .deadline)
        XCTAssertEqual(unified.first?.source, .moodle)
    }

    func testGradeWeightParsingFormattingAndCustomOverride() {
        XCTAssertEqual(GradeWeight.parse("1") ?? 0, 1.0, accuracy: 0.0001)
        XCTAssertEqual(GradeWeight.parse("0.5") ?? 0, 0.5, accuracy: 0.0001)
        XCTAssertEqual(GradeWeight.parse("0,5") ?? 0, 0.5, accuracy: 0.0001)
        XCTAssertEqual(GradeWeight.parse("1/20") ?? 0, 0.05, accuracy: 0.0001)
        XCTAssertNil(GradeWeight.parse("0"))
        XCTAssertNil(GradeWeight.parse("-0.5"))
        XCTAssertNil(GradeWeight.parse("1/0"))

        XCTAssertEqual(GradeWeight.format(1.0), "1")
        XCTAssertEqual(GradeWeight.format(0.5), "0.5")
        XCTAssertEqual(GradeWeight.format(0.05), "1/20")

        let gradesWithMissingWeight = [
            ExtranetGrade(id: "g1", personID: "p", moduleID: "m1", grade: 5.5, weight: 1.0),
            ExtranetGrade(id: "g2", personID: "p", moduleID: "m1", grade: 3.5, weight: nil)
        ]
        XCTAssertNil(GradeWeightingSummary.evaluate(grades: gradesWithMissingWeight).weightedAverage)

        let overridden = GradeWeightingSummary.evaluate(
            grades: gradesWithMissingWeight,
            customWeights: ["g2": "1/20"]
        )
        XCTAssertNotNil(overridden.weightedAverage)
        let expected = (5.5 * 1.0 + 3.5 * 0.05) / 1.05
        XCTAssertEqual(overridden.weightedAverage ?? 0, expected, accuracy: 0.0001)
    }

    func testGradeCalculatorAndTargetGradeOutcomes() {
        XCTAssertEqual(GradeCalculator.roundToHalfGrade(4.24), 4.0, accuracy: 0.0001)
        XCTAssertEqual(GradeCalculator.roundToHalfGrade(4.25), 4.5, accuracy: 0.0001)
        XCTAssertEqual(GradeCalculator.roundToHalfGrade(4.74), 4.5, accuracy: 0.0001)
        XCTAssertEqual(GradeCalculator.roundToHalfGrade(4.75), 5.0, accuracy: 0.0001)

        XCTAssertEqual(
            GradeCalculator.requiredGrade(
                currentEntries: [(5.0, 1.0)],
                targetAverage: 4.5,
                nextWeight: 1.0
            ),
            .needed(4.0)
        )
        XCTAssertEqual(
            GradeCalculator.requiredGrade(
                currentEntries: [(5.5, 2.0)],
                targetAverage: 4.0,
                nextWeight: 0.5
            ),
            .alreadySecured(1.0)
        )
        XCTAssertEqual(
            GradeCalculator.requiredGrade(
                currentEntries: [(3.0, 2.0)],
                targetAverage: 5.5,
                nextWeight: 0.5
            ),
            .impossible(15.5)
        )
    }

    func testBMSPromotionCriteria() {
        // Two subjects with 3.0 -> 2 below 4.0, deficit = 2.0, avg = 4.6 -> PASS
        let twoThrees = BMSPromotionResult.evaluate(subjectGrades: [
            ("Mathematik", 5.5),
            ("Deutsch", 5.5),
            ("Französisch", 3.0),
            ("Englisch", 3.0),
            ("Geschichte", 6.0)
        ])
        XCTAssertTrue(twoThrees.isPassed)
        XCTAssertEqual(twoThrees.countBelowFour, 2)
        XCTAssertEqual(twoThrees.deficitSum, 2.0, accuracy: 0.0001)

        // One subject with 2.0 -> 1 below 4.0, deficit = 2.0, avg = 4.625 -> PASS
        let oneTwo = BMSPromotionResult.evaluate(subjectGrades: [
            ("Mathematik", 2.0),
            ("Deutsch", 5.5),
            ("Französisch", 5.5),
            ("Englisch", 5.5)
        ])
        XCTAssertTrue(oneTwo.isPassed)
        XCTAssertEqual(oneTwo.countBelowFour, 1)
        XCTAssertEqual(oneTwo.deficitSum, 2.0, accuracy: 0.0001)

        // 2.0 + 3.5 -> deficit = 2.5 (> 2.0) -> FAIL
        let deficitExceeded = BMSPromotionResult.evaluate(subjectGrades: [
            ("Mathematik", 2.0),
            ("Französisch", 3.5),
            ("Deutsch", 5.5),
            ("Englisch", 5.5)
        ])
        XCTAssertFalse(deficitExceeded.isPassed)
        XCTAssertFalse(deficitExceeded.meetsDeficitCriterion)

        // Three subjects with 3.5 -> countBelowFour = 3 (> 2) -> FAIL
        let threeLow = BMSPromotionResult.evaluate(subjectGrades: [
            ("Mathematik", 3.5),
            ("Französisch", 3.5),
            ("Deutsch", 3.5),
            ("Englisch", 6.0),
            ("Geschichte", 6.0)
        ])
        XCTAssertFalse(threeLow.isPassed)
        XCTAssertFalse(threeLow.meetsCountCriterion)

        // Overall average < 4.0 -> FAIL
        let avgTooLow = BMSPromotionResult.evaluate(subjectGrades: [
            ("Mathematik", 3.5),
            ("Französisch", 3.5),
            ("Deutsch", 4.0),
            ("Englisch", 4.5)
        ])
        XCTAssertFalse(avgTooLow.isPassed)
        XCTAssertFalse(avgTooLow.meetsAverageCriterion)

        XCTAssertEqual(L10n(.german).bmsFailedTitle, "Du bestehst dieses Semester nicht")
        XCTAssertEqual(L10n(.english).bmsFailedTitle, "You will not pass this semester")
    }

    func testBMSPromotionEvaluatorExtractsBMSSubjectsFromGrades() {
        let grades = [
            ExtranetGrade(id: "m1", personID: "p", moduleID: "bms-1", grade: 5.2, weight: 1.0, moduleName: "Mathematik"),
            ExtranetGrade(id: "m2", personID: "p", moduleID: "bms-1", grade: 4.4, weight: 0.5, moduleName: "Mathematik"),
            ExtranetGrade(id: "f1", personID: "p", moduleID: "bms-2", grade: 3.0, weight: 1.0, moduleName: "Französisch"),
            ExtranetGrade(id: "d1", personID: "p", moduleID: "bms-3", grade: 4.5, weight: 1.0, moduleName: "Deutsch"),
            ExtranetGrade(id: "e1", personID: "p", moduleID: "bms-4", grade: 3.0, weight: 1.0, moduleName: "Englisch"),
            ExtranetGrade(id: "it1", personID: "p", moduleID: "m187", grade: 5.5, weight: 1.0, moduleName: "M187 ICT-Arbeitsplatz")
        ]

        let result = BMSPromotionEvaluator.evaluate(
            grades: grades,
            includedSubjects: [],
            excludedSubjects: [],
            customWeightsByGradeID: [:],
            roundSubjectsToHalfGrade: true
        )

        XCTAssertEqual(result.subjects.count, 4)
        XCTAssertFalse(result.subjects.contains { $0.subjectName.contains("M187") })
        let math = result.subjects.first { $0.subjectName == "Mathematik" }
        XCTAssertEqual(math?.exactAverage ?? 0, (5.2 + 4.4 * 0.5) / 1.5, accuracy: 0.0001) // ~4.9333 -> rounds to 5.0
        XCTAssertEqual(math?.effectiveGrade ?? 0, 5.0, accuracy: 0.0001)
        XCTAssertEqual(result.countBelowFour, 2)
        XCTAssertEqual(result.deficitSum, 2.0, accuracy: 0.0001)
        XCTAssertEqual(result.overallAverage, 3.875, accuracy: 0.0001)
        XCTAssertFalse(result.isPassed) // The overall average must also be at least 4.0.
    }
}
