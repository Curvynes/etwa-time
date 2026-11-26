import XCTest
import WebKit
@testable import BbcStudent

final class MeteoSwissTAMGradesTests: XCTestCase {
    func testBBCCampusPostalCodesAndWorkplaceLabels() {
        XCTAssertEqual(BBCCampus.zurich.postalCode, "8048")
        XCTAssertEqual(BBCCampus.zurich.workplaceLabel, "8048 Zürich")
        XCTAssertEqual(BBCCampus.zurich.district, "8048 Zürich")
        XCTAssertEqual(BBCCampus.zurich.weatherPlace.name, "8048 Zürich")
        XCTAssertEqual(BBCCampus.zurich.weatherPlace.postalCode, "8048")

        XCTAssertEqual(BBCCampus.stGallen.postalCode, "9000")
        XCTAssertEqual(BBCCampus.stGallen.workplaceLabel, "9000 St. Gallen")
        XCTAssertEqual(BBCCampus.stGallen.district, "9000 St. Gallen")
        XCTAssertEqual(BBCCampus.stGallen.weatherPlace.name, "9000 St. Gallen")
        XCTAssertEqual(BBCCampus.stGallen.weatherPlace.postalCode, "9000")

        XCTAssertEqual(BBCCampus.bern.postalCode, "3018")
        XCTAssertEqual(BBCCampus.bern.workplaceLabel, "3018 Bern")
        XCTAssertEqual(BBCCampus.bern.district, "3018 Bern")
        XCTAssertEqual(BBCCampus.bern.weatherPlace.name, "3018 Bern")
        XCTAssertEqual(BBCCampus.bern.weatherPlace.postalCode, "3018")

        let legacyPlace = SavedWeatherPlace(
            id: "legacy-1",
            name: "Bern",
            region: "Bern",
            countryCode: "CH",
            latitude: 46.948,
            longitude: 7.447
        )
        XCTAssertNil(legacyPlace.postalCode)
    }

    func testMeteoSwissIconMappingAndPLZDetailDecodingAndFallback() async throws {
        // Sun, partly cloudy, overcast, fog, showers, rain, snow, storm, and night (>= 100)
        XCTAssertEqual(WeatherConditionMapper.wmoCode(fromMeteoSwissIcon: 1), 0)
        XCTAssertEqual(WeatherConditionMapper.wmoCode(fromMeteoSwissIcon: 2), 1)
        XCTAssertEqual(WeatherConditionMapper.wmoCode(fromMeteoSwissIcon: 3), 2)
        XCTAssertEqual(WeatherConditionMapper.wmoCode(fromMeteoSwissIcon: 5), 3)
        XCTAssertEqual(WeatherConditionMapper.wmoCode(fromMeteoSwissIcon: 28), 45)
        XCTAssertEqual(WeatherConditionMapper.wmoCode(fromMeteoSwissIcon: 6), 80)
        XCTAssertEqual(WeatherConditionMapper.wmoCode(fromMeteoSwissIcon: 17), 61)
        XCTAssertEqual(WeatherConditionMapper.wmoCode(fromMeteoSwissIcon: 16), 71)
        XCTAssertEqual(WeatherConditionMapper.wmoCode(fromMeteoSwissIcon: 22), 73)
        XCTAssertEqual(WeatherConditionMapper.wmoCode(fromMeteoSwissIcon: 24), 95)

        XCTAssertEqual(WeatherConditionMapper.wmoCode(fromMeteoSwissIcon: 101), 0)
        XCTAssertEqual(WeatherConditionMapper.wmoCode(fromMeteoSwissIcon: 104), 2)
        XCTAssertEqual(WeatherConditionMapper.wmoCode(fromMeteoSwissIcon: 117), 61)
        XCTAssertEqual(WeatherConditionMapper.wmoCode(fromMeteoSwissIcon: 119), 73)
        XCTAssertEqual(WeatherConditionMapper.wmoCode(fromMeteoSwissIcon: 124), 95)

        let plzJSON = """
        {
          "currentWeather": {
            "time": 1795436400000,
            "icon": 5,
            "iconV2": 17,
            "temperature": 4.2
          },
          "forecast": [
            {
              "dayDate": "2026-11-23",
              "temperatureMin": 1.0,
              "temperatureMax": 6.5,
              "precipitation": 0.0,
              "iconDay": 17,
              "iconDayV2": 17
            }
          ]
        }
        """
        let place = BBCCampus.zurich.weatherPlace
        let decoded = try OpenMeteoWeatherService.decodeMeteoSwissPLZDetail(Data(plzJSON.utf8), for: place)
        XCTAssertEqual(decoded.temperatureC, 4.2, accuracy: 0.01)
        XCTAssertEqual(decoded.weatherCode, 61)
        XCTAssertEqual(decoded.lowC ?? 0, 1.0, accuracy: 0.01)
        XCTAssertEqual(decoded.highC ?? 0, 6.5, accuracy: 0.01)
        XCTAssertEqual(decoded.precipitationProbability, 0)
        XCTAssertEqual(decoded.sourceLabel, "MeteoSwiss")

        // Geocoding result preserves matching 4-digit Swiss PLZ
        let geoJSON = """
        {
          "results": [
            {
              "id": 2657896,
              "name": "Zürich",
              "latitude": 47.36667,
              "longitude": 8.55,
              "country_code": "CH",
              "admin1": "Zürich",
              "postcodes": ["8001", "8048", "8050"]
            }
          ]
        }
        """
        let geo = try JSONDecoder().decode(OpenMeteoGeocodingResponse.self, from: Data(geoJSON.utf8))
        let saved = try XCTUnwrap(geo.results?.first?.toSavedPlace(preferredPostalCode: "8048"))
        XCTAssertEqual(saved.postalCode, "8048")
        XCTAssertEqual(geo.results?.first?.toSavedPlace().postalCode, "8001")

        // Verify live PLZ-first routing and fallback to Open-Meteo `meteoswiss_icon_seamless`
        let recordedURLs = MeteoLockedRecorder<URL>()
        StubMeteoTAMURLProtocol.handlerBox.set { request in
            let url = request.url!
            recordedURLs.append(url)
            if url.host == "app-prod-ws.meteoswiss-app.ch" {
                let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
                if url.query?.contains("plz=804800") == true {
                    return (response, Data(plzJSON.utf8))
                }
                let failResp = HTTPURLResponse(url: url, statusCode: 503, httpVersion: nil, headerFields: nil)!
                return (failResp, Data())
            }
            let openMeteoJSON = """
            {
              "current": {
                "temperature_2m": 2.1,
                "apparent_temperature": 0.4,
                "weather_code": 3,
                "wind_speed_10m": 12.0,
                "precipitation": 0.0
              },
              "daily": {
                "weather_code": [3],
                "temperature_2m_max": [5.0],
                "temperature_2m_min": [-1.0],
                "precipitation_probability_max": [15]
              }
            }
            """
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data(openMeteoJSON.utf8))
        }
        defer { StubMeteoTAMURLProtocol.handlerBox.set(nil) }

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubMeteoTAMURLProtocol.self]
        let service = OpenMeteoWeatherService(httpClient: HTTPClient(session: URLSession(configuration: config)))

        let zhWeather = try await service.fetchWeather(for: BBCCampus.zurich.weatherPlace)
        XCTAssertEqual(zhWeather.sourceLabel, "MeteoSwiss")
        XCTAssertEqual(zhWeather.temperatureC, 4.2, accuracy: 0.01)

        let sgWeather = try await service.fetchWeather(for: BBCCampus.stGallen.weatherPlace)
        XCTAssertEqual(sgWeather.sourceLabel, "MeteoSwiss")
        XCTAssertEqual(sgWeather.temperatureC, 2.1, accuracy: 0.01)

        let fallbackURL = try XCTUnwrap(recordedURLs.all().first { $0.host == "api.open-meteo.com" })
        let fallbackComps = try XCTUnwrap(URLComponents(url: fallbackURL, resolvingAgainstBaseURL: false))
        let modelItem = fallbackComps.queryItems?.first { $0.name == "models" }?.value
        XCTAssertEqual(modelItem, "meteoswiss_icon_seamless")
    }

    func testTAMIntranetAjaxTimetableAndGradesParsing() {
        let timetableJSON = """
        {
          "events": [
            {
              "id": "101",
              "subject": "Mathematik BMS",
              "date": "2026-11-23",
              "startTime": "08:15",
              "endTime": "09:45",
              "room": "Zimmer 304",
              "teacher": "Dr. Meier",
              "isCancelled": false
            },
            {
              "id": "102",
              "title": "Französisch: Grammaire",
              "start": "2026-11-23T10:00:00+01:00",
              "end": "2026-11-23T11:30:00+01:00",
              "location": "Zimmer 208",
              "className": "fc-event lesson-cancelled"
            },
            {
              "id": "103",
              "title": "Deutsch (Fällt aus)",
              "date": "2026-11-24",
              "startTime": "13:30",
              "endTime": "15:00"
            }
          ]
        }
        """

        let events = TAMIntranetService.parseAjaxTimetableResponse(Data(timetableJSON.utf8), schoolSlug: "bmz")
        XCTAssertEqual(events.count, 3)
        XCTAssertTrue(events[0].id.hasPrefix("tam-bmz-101-"))
        XCTAssertEqual(events[0].title, "Mathematik BMS")
        XCTAssertEqual(events[0].location, "Zimmer 304")
        XCTAssertEqual(events[0].notes, "Dr. Meier")
        XCTAssertFalse(events[0].isCancelled)

        XCTAssertTrue(events[1].id.hasPrefix("tam-bmz-102-"))
        XCTAssertTrue(events[1].isCancelled)

        XCTAssertTrue(events[2].id.hasPrefix("tam-bmz-103-"))
        XCTAssertTrue(events[2].isCancelled)

        let gradesJSON = """
        [
          {
            "subject": "Mathematik",
            "title": "Prüfung Integralrechnung",
            "grade": "5,25",
            "weight": "1",
            "date": "18.11.2026"
          },
          {
            "subject": "Französisch",
            "title": "Vocabulaire Unité 4",
            "grade": 3.5,
            "weight": "0.5",
            "date": "2026-11-10"
          }
        ]
        """

        let parsedGrades = TAMIntranetService.parseExtractedGradesJSON(Data(gradesJSON.utf8), schoolSlug: "bmz")
        XCTAssertEqual(parsedGrades.count, 2)
        XCTAssertTrue(parsedGrades[0].id.hasPrefix("tam-bmz-"))
        XCTAssertEqual(parsedGrades[0].institutionName, "BMS · BMZ")
        XCTAssertEqual(parsedGrades[0].moduleName, "Mathematik")
        XCTAssertEqual(parsedGrades[0].comment, "Prüfung Integralrechnung")
        XCTAssertEqual(parsedGrades[0].grade, 5.25, accuracy: 0.001)
        XCTAssertEqual(parsedGrades[0].weight ?? 0, 1.0, accuracy: 0.001)
        XCTAssertNotNil(parsedGrades[0].createdAt)

        XCTAssertEqual(parsedGrades[1].institutionName, "BMS · BMZ")
        XCTAssertEqual(parsedGrades[1].weight ?? 0, 0.5, accuracy: 0.001)

        // Stable deterministic IDs across repeated scrapes
        let parsedAgain = TAMIntranetService.parseExtractedGradesJSON(Data(gradesJSON.utf8), schoolSlug: "bmz")
        XCTAssertEqual(parsedGrades.map(\.id), parsedAgain.map(\.id))
    }

    func testThreeSchoolGradeSeparationAndManualEntries() {
        XCTAssertEqual(SchoolGradeCategory.allCases, [.berufsschule, .bbc, .bms])
        XCTAssertEqual(SchoolGradeCategory.berufsschule.institutionTag, "Berufsschule")
        XCTAssertEqual(SchoolGradeCategory.bbc.institutionTag, "Bbc ÜK")
        XCTAssertEqual(SchoolGradeCategory.bms.institutionTag, "BMS")
        XCTAssertEqual(SchoolGradeCategory.bbc.displayLabel(language: .german), "Bbc Noten")
        XCTAssertEqual(SchoolGradeCategory.bbc.displayLabel(language: .english), "Bbc Grades")

        XCTAssertTrue(BBCGradeEvaluator.isLikelyBBCSubject(name: "M187 ICT-Arbeitsplatz", institutionName: nil))
        XCTAssertTrue(BBCGradeEvaluator.isLikelyBBCSubject(name: "M106", institutionName: nil))
        XCTAssertTrue(BBCGradeEvaluator.isLikelyBBCSubject(name: "M293 Webauftritt", institutionName: nil))
        XCTAssertTrue(BBCGradeEvaluator.isLikelyBBCSubject(name: "Projektarbeit", institutionName: "Bbc Basislehrjahr"))
        XCTAssertFalse(BBCGradeEvaluator.isLikelyBBCSubject(name: "M117", institutionName: nil))

        XCTAssertFalse(BerufsschuleGradeEvaluator.isLikelyBerufsschuleSubject(name: "M187 ICT-Arbeitsplatz", institutionName: nil))
        XCTAssertTrue(BerufsschuleGradeEvaluator.isLikelyBerufsschuleSubject(name: "M117", institutionName: nil))
        XCTAssertTrue(BerufsschuleGradeEvaluator.isLikelyBerufsschuleSubject(name: "ABU", institutionName: nil))

        let date = Date(timeIntervalSince1970: 1_795_400_000)
        let manualBBC = ManualGradeEntry(
            id: "entry-1",
            school: .bbc,
            subject: "M187 (ÜK)",
            title: "LB1 Linux",
            grade: 5.5,
            weightDisplay: "0.5",
            date: date
        )
        let converted = manualBBC.toExtranetGrade()
        XCTAssertEqual(converted.id, "manual-entry-1")
        XCTAssertEqual(converted.personID, "local")
        XCTAssertEqual(converted.moduleID, "M187 (ÜK)")
        XCTAssertEqual(converted.gradeBookID, "manual-bbc")
        XCTAssertEqual(converted.grade, 5.5, accuracy: 0.001)
        XCTAssertEqual(converted.weight ?? 0, 0.5, accuracy: 0.001)
        XCTAssertEqual(converted.weightDisplay, "0.5")
        XCTAssertEqual(converted.comment, "LB1 Linux")
        XCTAssertEqual(converted.moduleName, "M187 (ÜK)")
        XCTAssertEqual(converted.institutionName, "Bbc ÜK")

        let allGrades: [ExtranetGrade] = [
            ExtranetGrade(id: "bs-1", personID: "p", moduleID: "m117", grade: 5.0, weight: 1.0, moduleName: "M117"),
            ExtranetGrade(id: "bs-2", personID: "p", moduleID: "abu", grade: 4.5, weight: 1.0, moduleName: "ABU"),
            converted,
            ExtranetGrade(id: "bbc-2", personID: "p", moduleID: "m293", grade: 5.0, weight: 1.0, moduleName: "M293"),
            ExtranetGrade(id: "bms-1", personID: "p", moduleID: "math", grade: 5.0, weight: 1.0, moduleName: "Mathematik", institutionName: "BMS · BMZ"),
            ExtranetGrade(id: "bms-2", personID: "p", moduleID: "de", grade: 4.5, weight: 1.0, moduleName: "Deutsch", institutionName: "BMS · BMZ")
        ]

        let bsEval = BerufsschuleGradeEvaluator.evaluate(
            grades: allGrades,
            includedSubjects: [],
            excludedSubjects: [],
            customWeightsByGradeID: [:]
        )
        XCTAssertEqual(bsEval.subjects.map(\.subjectName), ["ABU", "M117"])

        let bbcEval = BBCGradeEvaluator.evaluate(
            grades: allGrades,
            includedSubjects: [],
            excludedSubjects: [],
            customWeightsByGradeID: [:]
        )
        XCTAssertEqual(bbcEval.category, .bbc)
        XCTAssertEqual(bbcEval.subjects.map(\.subjectName), ["M187 (ÜK)", "M293"])
        XCTAssertEqual(bbcEval.gradeCount, 2)
        XCTAssertEqual(bbcEval.passingCount, 2)
        XCTAssertEqual(bbcEval.failingCount, 0)

        let bmsEval = BMSPromotionEvaluator.evaluate(
            grades: allGrades,
            includedSubjects: [],
            excludedSubjects: [],
            customWeightsByGradeID: [:],
            roundSubjectsToHalfGrade: true
        )
        XCTAssertEqual(bmsEval.subjects.map(\.subjectName), ["Deutsch", "Mathematik"])
        XCTAssertTrue(bmsEval.isPassed)
    }

    func testDisplayPreferencesBackwardsCompatibleDecodeForShowBMSTabAndManualGrades() throws {
        let legacyJSON = """
        {
          "language": "de",
          "appearance": "system"
        }
        """

        let decoded = try JSONDecoder().decode(DisplayPreferences.self, from: Data(legacyJSON.utf8))
        XCTAssertTrue(decoded.showBMSTab)
        XCTAssertEqual(decoded.manualGrades, [])
        XCTAssertEqual(decoded.bbcIncludedSubjects, [])
        XCTAssertEqual(decoded.bbcExcludedSubjects, [])

        var modified = decoded
        modified.showBMSTab = false
        modified.bbcIncludedSubjects = ["Workshop"]
        modified.manualGrades = [
            ManualGradeEntry(
                id: "mg-1",
                school: .berufsschule,
                subject: "M129",
                title: "LB1",
                grade: 5.0,
                weightDisplay: "1",
                date: Date(timeIntervalSince1970: 1_795_400_000)
            )
        ]

        let roundTripped = try JSONDecoder().decode(DisplayPreferences.self, from: JSONEncoder().encode(modified))
        XCTAssertFalse(roundTripped.showBMSTab)
        XCTAssertEqual(roundTripped.manualGrades.count, 1)
        XCTAssertEqual(roundTripped.manualGrades.first?.subject, "M129")
        XCTAssertEqual(roundTripped.bbcIncludedSubjects, ["Workshop"])
    }
}

private final class MeteoLockedRecorder<Element: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [Element] = []

    func append(_ item: Element) {
        lock.lock()
        defer { lock.unlock() }
        items.append(item)
    }

    func all() -> [Element] {
        lock.lock()
        defer { lock.unlock() }
        return items
    }
}

private final class MeteoStubHandlerBox: @unchecked Sendable {
    private let lock = NSLock()
    private var handler: (@Sendable (URLRequest) throws -> (HTTPURLResponse, Data))?

    func set(_ newHandler: (@Sendable (URLRequest) throws -> (HTTPURLResponse, Data))?) {
        lock.lock()
        defer { lock.unlock() }
        handler = newHandler
    }

    func get() -> (@Sendable (URLRequest) throws -> (HTTPURLResponse, Data))? {
        lock.lock()
        defer { lock.unlock() }
        return handler
    }
}

private final class StubMeteoTAMURLProtocol: URLProtocol {
    static let handlerBox = MeteoStubHandlerBox()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handlerBox.get() else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }

        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

extension MeteoSwissTAMGradesTests {
    func testTimetablePreservesMondayAndTuesdayWithSameLessonID() {
        let json = #"[{"id":"math","subject":"Mathematik","date":"2026-11-23","startTime":"08:15"},{"id":"math","subject":"Mathematik","date":"2026-11-24","startTime":"08:15"}]"#
        let events = TAMIntranetService.parseAjaxTimetableResponse(Data(json.utf8), schoolSlug: "bmz")
        XCTAssertEqual(events.count, 2)
        XCTAssertEqual(Set(events.map(\.id)).count, 2)
    }

    func testTAMRejectsBogusGradesAndMergesSubjectAliasesAndDuplicateRows() {
        let json = #"[{"id":"1","subject":"MA","title":"Algebra","grade":"5,5","weight":"50%","date":"2026-11-23"},{"id":"2","subject":"Mathematik","title":"Algebra","grade":"5,5","weight":"50%","date":"2026-11-23"},{"subject":"Notenübersicht","grade":5},{"subject":"Deutsch","grade":"Prüfung 4"}]"#
        let grades = TAMIntranetService.parseExtractedGradesJSON(Data(json.utf8), schoolSlug: "bmz")
        XCTAssertEqual(grades.count, 1)
        XCTAssertEqual(grades.first?.moduleName, "Mathematik")
        XCTAssertEqual(grades.first?.weight, 0.5)
        let vocational = TAMIntranetService.parseExtractedGradesJSON(Data(json.utf8), schoolSlug: "tbz")
        XCTAssertTrue(vocational.first?.institutionName?.contains("Berufsschule") == true)
    }

    func testReportedModulesBelongToSeparateSchools() {
        for name in ["106", "187", "Applikationsentwicklung", "Einstieg Programmierung"] {
            XCTAssertTrue(BBCGradeEvaluator.isLikelyBBCSubject(name: name))
            XCTAssertFalse(BerufsschuleGradeEvaluator.isLikelyBerufsschuleSubject(name: name))
        }
        for name in ["431", "Modul 162"] {
            XCTAssertFalse(BBCGradeEvaluator.isLikelyBBCSubject(name: name, institutionName: "Bbc"))
            XCTAssertTrue(BerufsschuleGradeEvaluator.isLikelyBerufsschuleSubject(name: name, institutionName: "Bbc"))
        }
    }

    func testOldTAMSettingsDecodeWithIndependentSecondAccount() throws {
        let settings = try JSONDecoder().decode(TAMPreferences.self, from: Data(#"{"schoolSlug":"bmz","isConnected":true}"#.utf8))
        XCTAssertEqual(settings.schoolSlug, "bmz")
        XCTAssertEqual(settings.vocationalSchoolSlug, "tbz")
        XCTAssertFalse(settings.vocationalIsConnected)
    }
}

extension MeteoSwissTAMGradesTests {
    func testSameSubjectFromTwoTAMAccountsStaysInItsSchool() {
        let grades = [
            ExtranetGrade(id: "bms", personID: "tam-bmz", moduleID: "math", gradeBookID: "tam-bmz", grade: 5, moduleName: "Mathematik", institutionName: "BMS · BMZ"),
            ExtranetGrade(id: "voc", personID: "tam-tbz", moduleID: "math", gradeBookID: "tam-tbz", grade: 3, moduleName: "Mathematik", institutionName: "Berufsschule · TBZ")
        ]
        let bms = BMSPromotionEvaluator.evaluate(grades: grades, includedSubjects: [], excludedSubjects: [], customWeightsByGradeID: [:], roundSubjectsToHalfGrade: false)
        let vocational = BerufsschuleGradeEvaluator.evaluate(grades: grades, includedSubjects: [], excludedSubjects: [], customWeightsByGradeID: [:])
        XCTAssertEqual(bms.subjects.first?.grades.map(\.id), ["bms"])
        XCTAssertEqual(vocational.subjects.first?.grades.map(\.id), ["voc"])
    }

    func testTwoAccountsCanUseTheSameTAMSchoolWithoutOverwritingLessons() throws {
        let date = try XCTUnwrap(FlexibleDateParser.parse("2026-11-23"))
        let event = ICSEvent(id: "1", title: "Mathematik", location: nil, notes: nil, startDate: date, endDate: date, isAllDay: true)
        let bms = TAMIntranetService.scopedEvents([event], slug: "tbz", vocational: false)
        let vocational = TAMIntranetService.scopedEvents([event], slug: "tbz", vocational: true)
        XCTAssertNotEqual(bms.first?.id, vocational.first?.id)
    }
}

extension MeteoSwissTAMGradesTests {
    func testCalendarRemovesDuplicateLessonImportsButKeepsNextDay() throws {
        let start = try XCTUnwrap(FlexibleDateParser.parse("2026-11-23T08:00:00+01:00"))
        let rows = [
            ICSEvent(id: "one", title: "Mathematik", location: "101", notes: nil, startDate: start, endDate: start.addingTimeInterval(2700), isAllDay: false),
            ICSEvent(id: "duplicate", title: "Mathematik", location: "101", notes: nil, startDate: start, endDate: start.addingTimeInterval(2700), isAllDay: false),
            ICSEvent(id: "next", title: "Mathematik", location: "101", notes: nil, startDate: start.addingTimeInterval(86400), endDate: start.addingTimeInterval(89100), isAllDay: false)
        ]
        let events = CalendarAggregator.buildUnifiedEvents(extranet: nil, moodle: nil, icsEvents: [], includeExtranetSchoolDays: false, tamEvents: rows)
        XCTAssertEqual(events.count, 2)
    }
}

@MainActor
extension MeteoSwissTAMGradesTests {
    func testRenderedTAMKendoGradesUseSeparateHeaderAndMasterCourseName() async throws {
        let html = """
        <html><body><h1>Notenbuch</h1><div class="k-grid"><div class="k-grid-content"><table><tbody>
        <tr class="k-master-row"><td class="k-hierarchy-cell"></td><td>Geschichte und Politik (BIN26a)</td></tr>
        <tr class="k-detail-row"><td></td><td class="k-detail-cell"><div class="k-grid no-scrollbar">
        <div class="k-grid-header"><table><thead><tr><th>Titel</th><th>Wert</th><th>Datum</th><th>Gewichtung</th></tr></thead></table></div>
        <div class="k-grid-content"><table><tbody>
        <tr><td>Prüfung 1</td><td>4.9</td><td>28.09.2026</td><td>1</td></tr>
        <tr><td>Prüfung 2</td><td>5.5</td><td>09.11.2026</td><td>0.5</td></tr>
        <tr><td>Schnitt</td><td>5.1</td><td></td><td></td></tr>
        </tbody></table></div></div></td></tr></tbody></table></div></div></body></html>
        """
        let grades = try await extractTAMFixture(html)
        XCTAssertEqual(grades.count, 2)
        XCTAssertEqual(Set(grades.compactMap(\.moduleName)), ["Geschichte und Politik"])
        XCTAssertEqual(grades.map(\.weight), [1, 0.5])
        XCTAssertEqual(grades.map(\.comment), ["Prüfung 1", "Prüfung 2"])
        XCTAssertNotNil(grades.first?.createdAt)
    }

    func testGradeWithUnrecognisedHeadingStillImportsWithoutInventingSubject() async throws {
        let html = """
        <html><body><table><tr><th>Titel</th><th>Wert</th><th>Datum</th><th>Gewichtung</th></tr>
        <tr><td>Algebra</td><td>5,5</td><td>23.11.2026</td><td>1/2</td></tr></table></body></html>
        """
        let grades = try await extractTAMFixture(html)
        XCTAssertEqual(grades.count, 1)
        XCTAssertEqual(grades.first?.moduleName, "Nicht zugeordnet")
        XCTAssertEqual(grades.first?.comment, "Algebra")
        XCTAssertEqual(grades.first?.weight, 0.5)
    }

    private func extractTAMFixture(_ html: String) async throws -> [ExtranetGrade] {
        let webView = WKWebView()
        let loader = TAMFixtureLoader()
        webView.navigationDelegate = loader
        try await withCheckedThrowingContinuation { continuation in
            loader.continuation = continuation
            webView.loadHTMLString(html, baseURL: URL(string: "https://fixture.example/"))
        }
        let result = try await webView.callAsyncJavaScript(TAMPageExtractor.javaScript,
            arguments: ["schoolSlug": "bmz", "includeRemoteFetches": false], in: nil, contentWorld: .page)
        let dictionary = try XCTUnwrap(result as? [String: Any])
        let json = try XCTUnwrap(dictionary["gradesJSON"] as? String)
        return TAMIntranetService.parseExtractedGradesJSON(Data(json.utf8), schoolSlug: "bmz")
    }
}

@MainActor
private final class TAMFixtureLoader: NSObject, WKNavigationDelegate {
    var continuation: CheckedContinuation<Void, Error>?
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        continuation?.resume()
        continuation = nil
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        continuation?.resume(throwing: error)
        continuation = nil
    }
}

extension MeteoSwissTAMGradesTests {
    func testSchoolQuarterGroupsBothWeekdaysAndDoesNotChangeAtNewYear() throws {
        func lesson(_ id: String, _ date: String, title: String = "Mathematik", cancelled: Bool = false) throws -> UnifiedCalendarEvent {
            let start = try XCTUnwrap(FlexibleDateParser.parse(date))
            return UnifiedCalendarEvent(id: id, title: title, subtitle: nil, location: "101", startDate: start,
                endDate: start.addingTimeInterval(2700), isAllDay: false, source: .tamIntranet, category: .lesson,
                courseID: nil, url: nil, isCancelled: cancelled)
        }
        let events = try [lesson("m1", "2026-11-23T08:00:00+01:00"),
                          lesson("t1", "2026-11-24T08:00:00+01:00", title: "M431"),
                          lesson("m2", "2027-01-04T08:00:00+01:00"),
                          lesson("t2", "2027-01-05T08:00:00+01:00", title: "M431"),
                          lesson("new", "2027-02-22T08:00:00+01:00", title: "Physik"),
                          lesson("cancelled", "2026-11-30T08:00:00+01:00", cancelled: true)]
        let starts = ["2026-10-19", "2027-02-22", "2027-05-10"].compactMap { FlexibleDateParser.parse($0 + "T00:00:00+01:00") }
        let quarters = QuarterlyTimetable.build(from: events, quarterStarts: starts)
        XCTAssertEqual(quarters.count, 2)
        XCTAssertEqual(quarters[0].days.map(\.weekday), [2, 3])
        XCTAssertEqual(quarters[0].days.map { $0.lessons.count }, [1, 1])
        XCTAssertEqual(quarters[1].days.first?.lessons.first?.title, "Physik")
        XCTAssertFalse(QuarterlyTimetable.isRegularSchoolLesson(events.last!))
        let customStart = try XCTUnwrap(FlexibleDateParser.parse("2026-11-30T00:00:00+01:00"))
        let custom = QuarterlyTimetable.build(from: events, quarterStarts: [quarters[0].start, customStart, quarters[1].end])
        XCTAssertEqual(custom.count, 2)
    }
}

extension MeteoSwissTAMGradesTests {
    func testDefaultQuartersUseThreeCalendarMonthsUntilSchoolDatesAreConfigured() throws {
        let december = try XCTUnwrap(FlexibleDateParser.parse("2026-12-28T08:00:00+01:00"))
        let january = try XCTUnwrap(FlexibleDateParser.parse("2027-01-04T08:00:00+01:00"))
        let before = try XCTUnwrap(SchoolQuarterCalendar.interval(containing: december, starts: SchoolQuarterCalendar.defaultStarts))
        let after = try XCTUnwrap(SchoolQuarterCalendar.interval(containing: january, starts: SchoolQuarterCalendar.defaultStarts))
        XCTAssertNotEqual(before.start, after.start)
        XCTAssertEqual(before.end, after.start)
    }
}

extension MeteoSwissTAMGradesTests {
    func testM162RemainderWeightIsSeventyPercentAndAppliedOnce() throws {
        let grades = [
            ExtranetGrade(id: "partial1", personID: "p", moduleID: "m162", grade: 6, weight: 0.2, moduleName: "162 Daten analysieren"),
            ExtranetGrade(id: "partial2", personID: "p", moduleID: "m162", grade: 4.75, weight: 0.05, moduleName: "162 Daten analysieren"),
            ExtranetGrade(id: "partial3", personID: "p", moduleID: "m162", grade: 4.5, weight: 0.05, moduleName: "162 Daten analysieren"),
            ExtranetGrade(id: "rest", personID: "p", moduleID: "m162", grade: 5.25, weight: 1, moduleName: "162 Daten analysieren")
        ]
        let resolved = ImportedGradeWeights.resolved(grades)
        XCTAssertEqual(resolved.last?.weight ?? 0, 0.7, accuracy: 0.000001)
        XCTAssertEqual(resolved.compactMap(\.weight).reduce(0, +), 1, accuracy: 0.000001)
        XCTAssertEqual(ImportedGradeWeights.resolved(resolved), resolved)
        XCTAssertEqual(GradeWeightingSummary.evaluate(grades: grades).weightedAverage ?? 0, 5.3375, accuracy: 0.000001)
        let override = ImportedGradeWeights.resolved(grades, customWeights: ["rest": "0.9"])
        XCTAssertEqual(override.last?.weight, 1) // Explicit user override takes precedence in evaluation.
        let ordinary = [ExtranetGrade(id: "other", personID: "p", moduleID: "m431", grade: 4, weight: 1, moduleName: "431 Aufträge")]
        XCTAssertEqual(ImportedGradeWeights.resolved(ordinary), ordinary)
    }

    func testTAMMirrorsAppearOnceWithoutCollapsingSeparateExamsOrManualEntries() throws {
        let exam = try XCTUnwrap(FlexibleDateParser.parse("2026-09-28"))
        let laterExam = try XCTUnwrap(FlexibleDateParser.parse("2026-10-27"))
        let uploaded = try XCTUnwrap(FlexibleDateParser.parse("2026-11-04"))
        let direct = [
            ExtranetGrade(id: "tam-one", personID: "tam-bmz", moduleID: "fr", gradeBookID: "tam-bmz", grade: 5, weight: 1, comment: "Oral", createdAt: exam, moduleName: "Französisch", institutionName: "BMS"),
            ExtranetGrade(id: "tam-two", personID: "tam-bmz", moduleID: "fr", gradeBookID: "tam-bmz", grade: 5, weight: 1, comment: "Written", createdAt: laterExam, moduleName: "Französisch", institutionName: "BMS")
        ]
        let api = [
            ExtranetGrade(id: "mirror", personID: "p", moduleID: "fr", grade: 5, weight: 1, createdAt: uploaded, moduleName: "Französisch"),
            ExtranetGrade(id: "separate", personID: "p", moduleID: "fr", grade: 5, weight: 1, comment: "Different exam", createdAt: uploaded, moduleName: "Französisch")
        ]
        let manual = ExtranetGrade(id: "manual-one", personID: "manual", moduleID: "fr", gradeBookID: "manual-bms", grade: 5, weight: 1, createdAt: exam, moduleName: "Französisch", institutionName: "BMS")
        let result = GradeImportReconciler.merge(extranet: api, tam: direct + [direct[0]], manual: [manual])
        XCTAssertEqual(Set(result.map(\.id)), ["tam-one", "tam-two", "separate", "manual-one"])
        XCTAssertEqual(result.count, 4)
    }

    @MainActor
    func testTimetableRemovesWeekendsWithoutRemovingPersonalWeekendEvents() throws {
        let date = try XCTUnwrap(FlexibleDateParser.parse("2026-12-26T12:00:00+01:00"))
        func event(_ source: DataSourceKind) -> UnifiedCalendarEvent {
            UnifiedCalendarEvent(id: source.rawValue, title: "Event", subtitle: nil, location: nil, startDate: date,
                endDate: date.addingTimeInterval(3600), isAllDay: true, source: source, category: .lesson, courseID: nil, url: nil)
        }
        XCTAssertTrue(CalendarViewModel.isWeekendTimetableEvent(event(.tamIntranet)))
        XCTAssertTrue(CalendarViewModel.isWeekendTimetableEvent(event(.icsTimetable)))
        XCTAssertFalse(CalendarViewModel.isWeekendTimetableEvent(event(.deviceCalendar)))
    }
}

extension MeteoSwissTAMGradesTests {
    func testM162RecalculatesWhenUpcomingExamAndWebsiteWeightsArrive() throws {
        let decoder = JSONDecoder()
        decoder.userInfo[.extranetWeightTicks] = true
        let published = Data(#"[{"id":"a","moduleId":"162","moduleName":"162 Daten analysieren","grade":6,"weight":12},{"id":"b","moduleId":"162","moduleName":"162 Daten analysieren","grade":4.75,"weight":3},{"id":"c","moduleId":"162","moduleName":"162 Daten analysieren","grade":4.5,"weight":3},{"id":"rest","moduleId":"162","moduleName":"162 Daten analysieren","grade":5.25,"weight":60},{"id":"new-exam","moduleId":"162","moduleName":"162 Daten analysieren","grade":5,"weight":18}]"#.utf8)
        let imported = try decoder.decode([ExtranetGrade].self, from: published)
        let resolved = ImportedGradeWeights.resolved(imported)
        XCTAssertEqual(imported.first { $0.id == "new-exam" }?.weight, 0.3)
        XCTAssertEqual(resolved.first { $0.id == "rest" }?.weight ?? 0, 0.4, accuracy: 0.000001)
        XCTAssertEqual(imported.first { $0.id == "rest" }?.weight, 1) // Raw import remains authoritative and unmodified.
        var explicit = imported
        explicit[3].weight = 0.4 // If the website publishes the final component explicitly, preserve it.
        XCTAssertEqual(ImportedGradeWeights.resolved(explicit), explicit)
    }
}
