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
