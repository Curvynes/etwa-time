import XCTest
@testable import BbcStudent

final class ExtranetDecodingTests: XCTestCase {
    func testDecodesExtranetJWTClaimsWithExtraPerson() {
        let header = PKCEPair.base64URLEncode(Data(#"{"alg":"RS256","typ":"JWT"}"#.utf8))
        let payload = PKCEPair.base64URLEncode(
            Data(#"{"sub":"user-123","extra_person":"4298","name":"Max Muster","exp":1900000000}"#.utf8)
        )
        let jwt = "\(header).\(payload).signature"

        let claims = ExtranetJWTClaims.parse(from: jwt)
        XCTAssertNotNil(claims)
        XCTAssertEqual(claims?.subject, "user-123")
        XCTAssertEqual(claims?.extranetPersonID, "4298")
        XCTAssertEqual(claims?.name, "Max Muster")
    }

    func testDecodesExtranetPersonProfileAndSchoolDay() throws {
        let json = """
        {
          "pid": "4298",
          "forename": "Lea",
          "surname": "Keller",
          "type": "student",
          "bbcLocation": "BE",
          "apprenticeshipYear": 1,
          "schoolDay": {
            "id": 2,
            "technicalName": "MON_TUE",
            "name": "Montag / Dienstag"
          },
          "relatedResources": {
            "gradebookUrl": "/gradebook/show/4298"
          }
        }
        """

        let profile = try JSONDecoder().decode(ExtranetPersonProfile.self, from: Data(json.utf8))
        XCTAssertEqual(profile.id, "4298")
        XCTAssertEqual(profile.fullName, "Lea Keller")
        XCTAssertEqual(profile.bbcLocation, "BE")
        XCTAssertEqual(profile.schoolDay?.weekdays, [2, 3])
        XCTAssertEqual(profile.gradebookURL, "/gradebook/show/4298")
    }

    func testDecodesGradesAndMonthlyCompletionsWithSeconds() throws {
        let gradeJSON = """
        [
          {
            "id": 91,
            "personId": "4298",
            "moduleId": "m-187",
            "grade": 5.5,
            "createdAt": "2026-11-18T14:30:00+01:00"
          },
          {
            "id": 92,
            "personId": "4298",
            "moduleId": "m-117",
            "grade": 3.5,
            "weight": 0.5,
            "createdAt": "2026-11-12"
          }
        ]
        """

        let grades = try JSONDecoder().decode([ExtranetGrade].self, from: Data(gradeJSON.utf8))
        XCTAssertEqual(grades.count, 2)
        XCTAssertTrue(grades[0].isPassing)
        XCTAssertFalse(grades[1].isPassing)
        XCTAssertNil(grades[0].weight)
        XCTAssertEqual(grades[1].weight, 0.5)
        XCTAssertNotNil(grades[0].createdAt)
        XCTAssertNotNil(grades[1].createdAt)

        let completionJSON = """
        [
          {
            "id": "comp-1",
            "affectingDate": "2026-10-01",
            "state": "released",
            "completedAt": "2026-11-01T09:00:00Z",
            "releasedAt": "2026-11-03T10:15:00Z",
            "reportUrl": "/api/timesheet/v1/completion/comp-1/report",
            "accounts": [
              { "pid": "a1", "type": "worktime", "computed": 14400, "corrections": [] },
              { "pid": "a2", "type": "vacation", "computed": 432000, "corrections": [] },
              { "pid": "a3", "type": "compensation", "computed": 86400, "corrections": [] }
            ]
          }
        ]
        """

        let completions = try JSONDecoder().decode([MonthlyCompletion].self, from: Data(completionJSON.utf8))
        XCTAssertEqual(completions.count, 1)
        XCTAssertEqual(completions[0].state, .released)
        XCTAssertEqual(completions[0].workTimeAccount?.computedSeconds, 14_400)
        XCTAssertEqual(WorkingHoursSummary.formatSeconds(14_400), "+4h 00m")
        XCTAssertEqual(WorkingHoursSummary.formatDays(fromSeconds: 432_000), "5 days")
        XCTAssertEqual(WorkingHoursSummary.formatDays(fromSeconds: 86_400), "1 day")
    }

    func testTimesheetRecordDurationAndCalculationBase() throws {
        let recordJSON = """
        [
          {
            "id": "rec-1",
            "date": "2026-11-23",
            "interval": { "from": "08:00", "to": "12:15", "manualFrom": false, "manualTo": false }
          },
          {
            "id": "rec-2",
            "date": "2026-11-23",
            "interval": { "from": "13:00", "to": "17:00", "manualFrom": false, "manualTo": false }
          }
        ]
        """

        let records = try JSONDecoder().decode([TimesheetRecord].self, from: Data(recordJSON.utf8))
        XCTAssertEqual(records[0].durationMinutes(), 255)
        XCTAssertEqual(records[1].durationMinutes(), 240)
        XCTAssertFalse(records[0].isOpenInterval)

        let baseJSON = """
        {
          "id": "cb-1",
          "workModelName": "42h Woche Basislehrjahr",
          "workTimePercentage": 100,
          "timebaseInMinutes": 504,
          "numberOfVacationDaysPerYear": 25,
          "startOfYearMonth": 8
        }
        """

        let base = try JSONDecoder().decode(CalculationBase.self, from: Data(baseJSON.utf8))
        XCTAssertEqual(base.dailyTargetMinutes, 504)
        XCTAssertEqual(base.weeklyTargetMinutes, 2_520)

        let fallbackSummary = WorkingHoursSummary(
            todayMinutes: 492,
            hasOpenIntervalToday: false,
            weekMinutes: 1_230,
            monthMinutes: 4_920,
            activeCalculationBase: nil,
            latestCompletion: nil
        )
        XCTAssertEqual(WorkingHoursSummary.defaultDailyTargetMinutes, 492)
        XCTAssertEqual(WorkingHoursSummary.defaultWeeklyTargetMinutes, 2_460)
        XCTAssertEqual(fallbackSummary.effectiveDailyTargetMinutes, 492)
        XCTAssertEqual(fallbackSummary.effectiveWeeklyTargetMinutes, 2_460)
        XCTAssertEqual(WorkingHoursSummary.formatMinutes(fallbackSummary.effectiveDailyTargetMinutes), "8h 12m")
        XCTAssertEqual(WorkingHoursSummary.formatDays(fromSeconds: 432_000, language: .german), "5 Tage")
        XCTAssertEqual(WorkingHoursSummary.formatDays(fromSeconds: 86_400, language: .german), "1 Tag")
    }

    func testDecodesStringFractionAndFactorWeights() throws {
        let json = """
        [
          {
            "id": "g-1",
            "personId": "4298",
            "moduleId": "bms-math",
            "moduleName": "Mathematik",
            "grade": 5.25,
            "weight": "1/20"
          },
          {
            "id": "g-2",
            "personId": "4298",
            "moduleId": "bms-fr",
            "moduleName": "Französisch",
            "grade": 4.5,
            "weighting": "0,5"
          },
          {
            "id": "g-3",
            "personId": "4298",
            "moduleId": "bms-de",
            "moduleName": "Deutsch",
            "grade": 5.0,
            "factor": 2
          }
        ]
        """

        let decoded = try JSONDecoder().decode([ExtranetGrade].self, from: Data(json.utf8))
        XCTAssertEqual(decoded.count, 3)
        XCTAssertEqual(decoded[0].weight ?? 0, 0.05, accuracy: 0.0001)
        XCTAssertEqual(decoded[0].weightDisplay, "1/20")
        XCTAssertEqual(decoded[1].weight ?? 0, 0.5, accuracy: 0.0001)
        XCTAssertEqual(decoded[1].weightDisplay, "0,5")
        XCTAssertEqual(decoded[2].weight ?? 0, 2.0, accuracy: 0.0001)
    }
}

extension ExtranetDecodingTests {
    func testSemesterReferencesAreNotDisplayedAndPercentWeightsDecode() throws {
        let json = #"{"id":"g","grade":5.5,"semester":4053,"weight":"25%"}"#
        let grade = try JSONDecoder().decode(ExtranetGrade.self, from: Data(json.utf8))
        XCTAssertNil(grade.semester)
        XCTAssertEqual(grade.weight, 0.25)
        let enriched = ExtranetService.enrichGrades([
            ExtranetGrade(id: "g", personID: "p", moduleID: "m", gradeBookID: "b", grade: 5, semester: "4053")
        ], with: [ExtranetGradeBook(id: "b", semester: 1)])
        XCTAssertEqual(enriched.first?.semester, "Semester 1")
    }

    func testFutureMonthlyAccountsAndFutureHoursAreExcluded() throws {
        let now = try XCTUnwrap(FlexibleDateParser.parse("2026-11-23T12:00:00+01:00"))
        let past = MonthlyCompletion(id: "oct", affectingDate: FlexibleDateParser.parse("2026-10-01"), state: .completed)
        let current = MonthlyCompletion(id: "nov", affectingDate: FlexibleDateParser.parse("2026-11-01"), state: .open,
            accounts: [TimesheetAccount(type: .worktime, computedSeconds: 3600)])
        let future = MonthlyCompletion(id: "dec", affectingDate: FlexibleDateParser.parse("2026-12-01"), state: .open,
            accounts: [TimesheetAccount(type: .worktime, computedSeconds: -7_293_600)])
        let snapshot = ExtranetDashboardSnapshot(profile: nil, grades: [], gradeBooks: [], todayRecords: [],
            periodRecords: [TimesheetRecord(id: "future", date: FlexibleDateParser.parse("2026-11-30"),
                interval: TimesheetInterval(from: "08:00", to: "17:00"))],
            monthlyCompletions: [future, past, current], calculationBases: [], notifications: [], partialWarnings: [])
        let summary = ExtranetService.summarizeWorkingHours(from: snapshot, now: now)
        XCTAssertEqual(summary.latestCompletion?.id, "nov")
        XCTAssertEqual(summary.flextimeSeconds, Double(-16 * 492 * 60)) // No credits recorded against the 16 elapsed weekdays.
        XCTAssertEqual(summary.latestCompletion?.workTimeAccount?.computedSeconds, 3600)
        XCTAssertEqual(summary.monthMinutes, 0)
        XCTAssertEqual(ExtranetService.visibleMonthlyCompletions(snapshot.monthlyCompletions, now: now).map(\.id), ["nov", "oct"])
    }

    @MainActor
    func testSemesterInferenceUsesAcademicYear() throws {
        let now = try XCTUnwrap(FlexibleDateParser.parse("2026-11-23"))
        XCTAssertEqual(GradesViewModel.inferredSemester(gradeDate: now, apprenticeshipYear: 1, now: now), "Semester 1")
        let spring = try XCTUnwrap(FlexibleDateParser.parse("2027-03-01"))
        XCTAssertEqual(GradesViewModel.inferredSemester(gradeDate: spring, apprenticeshipYear: 1, now: spring), "Semester 2")
    }
}

extension ExtranetDecodingTests {
    func testReportedM431GradeHasIndependentUnitWeight() throws {
        let data = Data(#"{"id":"m431-exam","moduleId":"431","moduleName":"Modul 431","grade":4.0,"weight":1.0,"semester":1}"#.utf8)
        let grade = try JSONDecoder().decode(ExtranetGrade.self, from: data)
        XCTAssertEqual(grade.grade, 4.0)
        XCTAssertEqual(grade.weight, 1.0)
        XCTAssertEqual(grade.semester, "Semester 1")
        XCTAssertTrue(BerufsschuleGradeEvaluator.isLikelyBerufsschuleSubject(name: grade.moduleName!))
        let imported = TAMIntranetService.parseExtractedGradesJSON(Data(#"[{"subject":"Modul 431","title":"Prüfung","grade":"4.0","weight":"1.0"}]"#.utf8), schoolSlug: "tbz")
        XCTAssertEqual(imported.first?.weight, 1.0)
        XCTAssertEqual(imported.first?.grade, 4.0)
    }
}

extension ExtranetDecodingTests {
    func testExtranetWeightTicksNormalizeOnceAndCacheRoundTrips() throws {
        let decoder = JSONDecoder()
        decoder.userInfo[.extranetWeightTicks] = true
        let data = Data(#"[{"id":"431","moduleName":"431","grade":4,"weight":60},{"id":"162","grade":6,"weight":12},{"id":"half","grade":4,"weight":30}]"#.utf8)
        let grades = try decoder.decode([ExtranetGrade].self, from: data)
        XCTAssertEqual(grades.map(\.weight), [1.0, 0.2, 0.5])
        let cached = try JSONEncoder().encode(grades)
        let decodedAgain = try decoder.decode([ExtranetGrade].self, from: cached)
        XCTAssertEqual(decodedAgain.map(\.weight), [1.0, 0.2, 0.5])
    }

    @MainActor
    func testSemesterCanUseFirstRecordedSchoolYearWhenProfileOmitsYear() throws {
        let first = try XCTUnwrap(FlexibleDateParser.parse("2026-08-19"))
        let november = try XCTUnwrap(FlexibleDateParser.parse("2026-11-16"))
        let march = try XCTUnwrap(FlexibleDateParser.parse("2027-03-01"))
        XCTAssertEqual(GradesViewModel.semesterSinceFirstGrade(gradeDate: november, firstGradeDate: first), "Semester 1")
        XCTAssertEqual(GradesViewModel.semesterSinceFirstGrade(gradeDate: march, firstGradeDate: first), "Semester 2")
    }
}

extension ExtranetDecodingTests {
    func testWorkingHoursCountsDayBasedSchoolCreditsAndHalfDays() throws {
        let rows = Data(#"[{"id":"school","category":"school","date":"2026-11-02T00:00:00+01:00","interval":{"type":"days","amount":1}},{"id":"half","interval":{"type":"days","amount":0.5}}]"#.utf8)
        let records = try JSONDecoder().decode([TimesheetRecord].self, from: rows)
        XCTAssertEqual(records[0].durationMinutes(), 492)
        XCTAssertEqual(records[1].durationMinutes(), 246)
        XCTAssertEqual(records[0].durationMinutes(dailyTargetMinutes: 480), 480)
        let encoded = try JSONEncoder().encode(records)
        let cached = try JSONDecoder().decode([TimesheetRecord].self, from: encoded)
        XCTAssertEqual(cached[0].interval.amount, 1)
        XCTAssertEqual(cached[0].durationMinutes(), 492)
    }
}

extension ExtranetDecodingTests {
    func testTodaySchoolCreditIsCountedWhenPunchEndpointIsEmpty() throws {
        let now = try XCTUnwrap(FlexibleDateParser.parse("2026-11-23T12:00:00+01:00"))
        let day = try XCTUnwrap(FlexibleDateParser.parse("2026-11-23T00:00:00+01:00"))
        let snapshot = ExtranetDashboardSnapshot(profile: nil, grades: [], gradeBooks: [], todayRecords: [],
            periodRecords: [TimesheetRecord(id: "school", date: day, interval: TimesheetInterval(type: "days", amount: 1), category: "school")],
            monthlyCompletions: [], calculationBases: [], notifications: [], partialWarnings: [])
        let summary = ExtranetService.summarizeWorkingHours(from: snapshot, now: now)
        XCTAssertEqual(summary.todayMinutes, 492)
        XCTAssertEqual(summary.weekMinutes, 492)
        XCTAssertEqual(summary.monthMinutes, 492)
    }
}

extension ExtranetDecodingTests {
    func testCurrentFlexBalanceUsesOnlyElapsedDaysAndCarriesPreviousClosingBalance() throws {
        let now = try XCTUnwrap(FlexibleDateParser.parse("2026-11-03T18:00:00+01:00"))
        let records = try JSONDecoder().decode([TimesheetRecord].self, from: Data(#"[{"id":"monday","date":"2026-11-02T00:00:00+01:00","interval":{"type":"days","amount":1}},{"id":"tuesday","date":"2026-11-03T00:00:00+01:00","interval":{"type":"days","amount":1}},{"id":"future","date":"2026-11-04T00:00:00+01:00","interval":{"type":"days","amount":1}}]"#.utf8))
        let prior = MonthlyCompletion(id: "oct", affectingDate: FlexibleDateParser.parse("2026-10-31T00:00:00+01:00"), state: .released,
            accounts: [TimesheetAccount(type: .worktime, computedSeconds: -2640)])
        let current = MonthlyCompletion(id: "nov", affectingDate: FlexibleDateParser.parse("2026-11-30T00:00:00+01:00"), state: .open,
            accounts: [TimesheetAccount(type: .worktime, computedSeconds: -593040)])
        let snapshot = ExtranetDashboardSnapshot(profile: nil, grades: [], gradeBooks: [], todayRecords: [], periodRecords: records,
            monthlyCompletions: [current, prior], calculationBases: [], notifications: [], partialWarnings: [])
        let summary = ExtranetService.summarizeWorkingHours(from: snapshot, now: now)
        XCTAssertEqual(summary.monthMinutes, 984)
        XCTAssertEqual(summary.flextimeSeconds, -2640)
        XCTAssertEqual(summary.latestCompletion?.workTimeAccount?.computedSeconds, -593040) // Original month-end value stays intact.
        let nextDay = try XCTUnwrap(FlexibleDateParser.parse("2026-11-04T18:00:00+01:00"))
        XCTAssertEqual(ExtranetService.summarizeWorkingHours(from: snapshot, now: nextDay).flextimeSeconds, -2640)
    }

    func testFlexTargetsRespectWeekendsAndKeepClosedMonthBalances() throws {
        let now = try XCTUnwrap(FlexibleDateParser.parse("2026-11-01T12:00:00+01:00")) // Sunday; no November target is due.
        let current = MonthlyCompletion(id: "nov", affectingDate: FlexibleDateParser.parse("2026-11-30"), state: .open,
            accounts: [TimesheetAccount(type: .worktime, computedSeconds: -593040)])
        let prior = MonthlyCompletion(id: "oct", affectingDate: FlexibleDateParser.parse("2026-10-31"), state: .released,
            accounts: [TimesheetAccount(type: .worktime, computedSeconds: 600)])
        let snapshot = ExtranetDashboardSnapshot(profile: nil, grades: [], gradeBooks: [], todayRecords: [], periodRecords: [],
            monthlyCompletions: [current, prior], calculationBases: [], notifications: [], partialWarnings: [])
        XCTAssertEqual(ExtranetService.summarizeWorkingHours(from: snapshot, now: now).flextimeSeconds, 600)
    }
}
