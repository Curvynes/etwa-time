import XCTest
@testable import BbcStudent

final class BackendAuditNotificationTests: XCTestCase {
    func testICSParserDetectsCancelledStatusAndKeywords() throws {
        let ics = """
        BEGIN:VCALENDAR\r
        VERSION:2.0\r
        BEGIN:VEVENT\r
        UID:cancel-status-1\r
        SUMMARY:Mathematik BMS\r
        STATUS:CANCELLED\r
        DTSTART;TZID=Europe/Zurich:20261123T081500\r
        DTEND;TZID=Europe/Zurich:20261123T094500\r
        END:VEVENT\r
        BEGIN:VEVENT\r
        UID:cancel-kw-de-1\r
        SUMMARY:Deutsch - Fällt aus\r
        DTSTART;TZID=Europe/Zurich:20261123T100000\r
        DTEND;TZID=Europe/Zurich:20261123T113000\r
        END:VEVENT\r
        BEGIN:VEVENT\r
        UID:cancel-kw-desc-1\r
        SUMMARY:Englisch\r
        DESCRIPTION:Unterricht entfällt wegen Prüfungsvorbereitung\r
        DTSTART;TZID=Europe/Zurich:20261124T133000\r
        DTEND;TZID=Europe/Zurich:20261124T150000\r
        END:VEVENT\r
        BEGIN:VEVENT\r
        UID:normal-lesson-1\r
        SUMMARY:Geschichte\r
        DTSTART;TZID=Europe/Zurich:20261124T151500\r
        DTEND;TZID=Europe/Zurich:20261124T164500\r
        END:VEVENT\r
        END:VCALENDAR\r
        """

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Europe/Zurich")
        formatter.dateFormat = "yyyy-MM-dd"

        let start = try XCTUnwrap(formatter.date(from: "2026-11-20"))
        let end = try XCTUnwrap(formatter.date(from: "2026-11-30"))

        let events = ICSParser.parseEvents(from: ics, windowStart: start, windowEnd: end)
        XCTAssertEqual(events.count, 4)

        let byID = Dictionary(uniqueKeysWithValues: events.map { ($0.id, $0) })
        XCTAssertEqual(byID["cancel-status-1"]?.isCancelled, true)
        XCTAssertEqual(byID["cancel-kw-de-1"]?.isCancelled, true)
        XCTAssertEqual(byID["cancel-kw-desc-1"]?.isCancelled, true)
        XCTAssertEqual(byID["normal-lesson-1"]?.isCancelled, false)

        // Backwards-compatible decoding without `isCancelled` key.
        let legacyICSJSON = """
        {
          "id": "legacy-1",
          "title": "M187",
          "location": "Bern",
          "notes": null,
          "startDate": "2026-11-23T08:15:00Z",
          "endDate": "2026-11-23T09:45:00Z",
          "isAllDay": false
        }
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decodedLegacy = try decoder.decode(ICSEvent.self, from: Data(legacyICSJSON.utf8))
        XCTAssertFalse(decodedLegacy.isCancelled)
    }

    func testSBBCategoryStyleAndCancellationFlags() throws {
        XCTAssertEqual(SBBConnection.categoryStyle(for: "IC 8"), .longDistance)
        XCTAssertEqual(SBBConnection.categoryStyle(for: "IR 15"), .longDistance)
        XCTAssertEqual(SBBConnection.categoryStyle(for: "EC 6"), .longDistance)
        XCTAssertEqual(SBBConnection.categoryStyle(for: "ICE 72"), .longDistance)
        XCTAssertEqual(SBBConnection.categoryStyle(for: "TGV 9206"), .longDistance)
        XCTAssertEqual(SBBConnection.categoryStyle(for: "RJX 165"), .longDistance)
        XCTAssertEqual(SBBConnection.categoryStyle(for: "PE 30"), .longDistance)

        XCTAssertEqual(SBBConnection.categoryStyle(for: "S3"), .sBahn)
        XCTAssertEqual(SBBConnection.categoryStyle(for: "S8"), .sBahn)
        XCTAssertEqual(SBBConnection.categoryStyle(for: "S12"), .sBahn)
        XCTAssertEqual(SBBConnection.categoryStyle(for: "S 12"), .sBahn)
        XCTAssertEqual(SBBConnection.categoryStyle(for: "SN1"), .sBahn)

        XCTAssertEqual(SBBConnection.categoryStyle(for: "RE 4"), .regional)
        XCTAssertEqual(SBBConnection.categoryStyle(for: "R 12"), .regional)
        XCTAssertEqual(SBBConnection.categoryStyle(for: "Bus 32"), .regional)
        XCTAssertEqual(SBBConnection.categoryStyle(for: "Tram 9"), .regional)

        let json = """
        {
          "connections": [
            {
              "from": {
                "station": { "id": "8507000", "name": "Bern" },
                "departure": "2026-11-23T07:05:00+0100",
                "departureTimestamp": 1795413900,
                "cancelled": false
              },
              "to": {
                "station": { "id": "8504416", "name": "Zollikofen" },
                "arrival": "2026-11-23T07:14:00+0100",
                "arrivalTimestamp": 1795414440
              },
              "duration": "00d00:09:00",
              "transfers": 0,
              "products": ["S3"],
              "cancelled": true
            },
            {
              "from": {
                "station": { "id": "8507000", "name": "Bern" },
                "departure": "2026-11-23T07:15:00+0100",
                "departureTimestamp": 1795414500
              },
              "to": {
                "station": { "id": "8504416", "name": "Zollikofen" },
                "arrival": "2026-11-23T07:24:00+0100",
                "arrivalTimestamp": 1795415040
              },
              "duration": "00d00:09:00",
              "transfers": 0,
              "products": ["S8"],
              "sections": [
                {
                  "journey": { "name": "S8", "category": "S", "number": "8", "to": "Jegenstorf" },
                  "departure": {
                    "station": { "id": "8507000", "name": "Bern" },
                    "cancelled": true
                  },
                  "arrival": {
                    "station": { "id": "8504416", "name": "Zollikofen" }
                  }
                }
              ]
            },
            {
              "from": {
                "station": { "id": "8507000", "name": "Bern" },
                "departure": "2026-11-23T07:20:00+0100",
                "departureTimestamp": 1795414800
              },
              "to": {
                "station": { "id": "8504416", "name": "Zollikofen" },
                "arrival": "2026-11-23T07:29:00+0100",
                "arrivalTimestamp": 1795415340
              },
              "duration": "00d00:09:00",
              "transfers": 0,
              "products": ["S3"]
            }
          ]
        }
        """

        let decoded = try JSONDecoder().decode(SBBConnectionsResponse.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.connections.count, 3)
        XCTAssertTrue(decoded.connections[0].isCancelled)
        XCTAssertTrue(decoded.connections[1].isCancelled)
        XCTAssertFalse(decoded.connections[2].isCancelled)
    }

    func testSBBTransportServiceZurichDateRollover() async throws {
        let zurichTZ = try XCTUnwrap(TimeZone(identifier: "Europe/Zurich"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zurichTZ

        let beforeTarget = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 23, hour: 7, minute: 0)))
        let withinGrace = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 23, hour: 7, minute: 54)))
        let pastGrace = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 23, hour: 7, minute: 55)))
        let yearEndAfternoon = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 14, minute: 30)))

        XCTAssertEqual(
            SBBTransportService.targetZurichDateString(forTargetHHmm: "07:39", now: beforeTarget, timeZone: zurichTZ),
            "2026-11-23"
        )
        XCTAssertEqual(
            SBBTransportService.targetZurichDateString(forTargetHHmm: "07:39", now: withinGrace, timeZone: zurichTZ),
            "2026-11-23"
        )
        XCTAssertEqual(
            SBBTransportService.targetZurichDateString(forTargetHHmm: "07:39", now: pastGrace, timeZone: zurichTZ),
            "2026-11-24"
        )
        XCTAssertEqual(
            SBBTransportService.targetZurichDateString(forTargetHHmm: "07:39", now: yearEndAfternoon, timeZone: zurichTZ),
            "2027-01-01"
        )

        let recordedURLs = AuditLockedRecorder<URL>()
        StubBackendAuditURLProtocol.handlerBox.set { request in
            if let url = request.url {
                recordedURLs.append(url)
            }
            let response = HTTPURLResponse(
                url: request.url ?? URL(string: "https://transport.opendata.ch/v1/connections")!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["Content-Type": "application/json"]
            )!
            return (response, Data(#"{"connections":[]}"#.utf8))
        }
        defer { StubBackendAuditURLProtocol.handlerBox.set(nil) }

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubBackendAuditURLProtocol.self]
        let service = SBBTransportService(httpClient: HTTPClient(session: URLSession(configuration: config)))

        _ = try await service.fetchConnections(
            from: "Bern",
            to: "Zürich HB",
            time: "07:39",
            isArrivalTime: true,
            limit: 5,
            now: pastGrace
        )

        let requestURL = try XCTUnwrap(recordedURLs.all().first)
        let components = try XCTUnwrap(URLComponents(url: requestURL, resolvingAgainstBaseURL: false))
        let query = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(query["date"], "2026-11-24")
        XCTAssertEqual(query["time"], "07:39")
        XCTAssertEqual(query["isArrivalTime"], "1")
    }

    func testTAMSchoolCatalogAndPortalURLs() {
        XCTAssertEqual(TAMSchoolCatalog.berufsfachschulen.count, 20)

        let bmz = TAMSchoolCatalog.school(forSlug: "bmz")
        XCTAssertEqual(bmz.slug, "bmz")
        XCTAssertEqual(bmz.name, "Berufsmaturitätsschule Zürich")
        XCTAssertEqual(bmz.baseURL?.absoluteString, "https://intranet.tam.ch/bmz/")

        let tbz = TAMSchoolCatalog.school(forSlug: "TBZ ")
        XCTAssertEqual(tbz.slug, "tbz")
        XCTAssertEqual(tbz.name, "Technische Berufsschule Zürich")
        XCTAssertEqual(tbz.baseURL?.absoluteString, "https://intranet.tam.ch/tbz/")

        let custom = TAMSchoolCatalog.school(forSlug: "https://intranet.tam.ch/gibb/")
        XCTAssertEqual(custom.slug, "gibb")
        XCTAssertEqual(custom.category, "Custom")
        XCTAssertEqual(custom.baseURL?.absoluteString, "https://intranet.tam.ch/gibb/")

        let service = TAMIntranetService(icsFeedService: ICSFeedService(httpClient: HTTPClient()))
        let destination = service.webDestination(schoolSlug: "bmz", section: .grades, language: .german)
        XCTAssertEqual(destination?.url.absoluteString, "https://intranet.tam.ch/bmz/")
        XCTAssertEqual(destination?.sourceLabel, "TAM Intranet")
    }

    func testExtranetGradeEnrichmentAndPerPage200() async throws {
        let gradesInput = [
            ExtranetGrade(id: "g1", personID: "4298", moduleID: "m1", gradeBookID: "gb-bms", grade: 5.5, moduleName: "Mathematik"),
            ExtranetGrade(id: "g2", personID: "4298", moduleID: "m2", gradeBookID: "gb-bbc", grade: 5.0, moduleName: "M187", institutionName: "BBC Berufsschule")
        ]
        let gradeBooks = [
            ExtranetGradeBook(id: "gb-bms", personID: "4298", name: "BMZ Berufsmaturitätsschule", semester: 1, average: 5.5),
            ExtranetGradeBook(id: "gb-bbc", personID: "4298", name: "Fallback Name", semester: 1, average: 5.0)
        ]

        let enriched = ExtranetService.enrichGrades(gradesInput, with: gradeBooks)
        XCTAssertEqual(enriched[0].institutionName, "BMZ Berufsmaturitätsschule")
        XCTAssertEqual(enriched[1].institutionName, "BBC Berufsschule")

        let recordedURLs = AuditLockedRecorder<URL>()
        StubBackendAuditURLProtocol.handlerBox.set { request in
            let url = request.url!
            recordedURLs.append(url)
            let response = HTTPURLResponse(
                url: url,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["Content-Type": "application/json"]
            )!
            let path = url.path
            if path.hasSuffix("/api/gradebook/v1/grade") {
                let body = """
                [{"id":"g1","personId":"4298","moduleId":"m1","gradeBookId":"gb-1","grade":5.25}]
                """
                return (response, Data(body.utf8))
            } else if path.hasSuffix("/api/gradebook/v1/module") {
                let body = """
                [{"id":"m1","name":"Mathematik"}]
                """
                return (response, Data(body.utf8))
            } else if path.hasSuffix("/api/gradebook/v1/gradebook") {
                let body = """
                [{"id":"gb-1","personId":"4298","name":"Berufsmaturitätsschule Zürich"}]
                """
                return (response, Data(body.utf8))
            } else if path.contains("/api/person/v1/person/4298") {
                let body = """
                {"pid":"4298","forename":"Lea","surname":"Keller"}
                """
                return (response, Data(body.utf8))
            }
            return (response, Data("[]".utf8))
        }
        defer { StubBackendAuditURLProtocol.handlerBox.set(nil) }

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubBackendAuditURLProtocol.self]
        let httpClient = HTTPClient(session: URLSession(configuration: config))
        let keychain = InMemoryAuditKeychain()
        let jwtHeader = PKCEPair.base64URLEncode(Data(#"{"alg":"RS256"}"#.utf8))
        let jwtPayload = PKCEPair.base64URLEncode(Data(#"{"extra_person":"4298"}"#.utf8))
        let token = ExtranetToken(
            accessToken: "\(jwtHeader).\(jwtPayload).sig",
            refreshToken: "refresh-1",
            idToken: nil,
            tokenType: "Bearer",
            scope: "openid",
            expiresAt: Date().addingTimeInterval(3600)
        )
        try keychain.saveCodable(token, for: "extranet.oauth.token")

        let authService = ExtranetAuthService(httpClient: httpClient, keychain: keychain)
        let apiClient = ExtranetAPIClient(httpClient: httpClient, authService: authService)
        let service = ExtranetService(apiClient: apiClient, authService: authService)

        let fetched = try await service.fetchGradesWithModules(personID: "4298")
        XCTAssertEqual(fetched.count, 1)
        XCTAssertEqual(fetched.first?.moduleName, "Mathematik")
        XCTAssertEqual(fetched.first?.institutionName, "Berufsmaturitätsschule Zürich")

        let snapshot = try await service.fetchSnapshot()
        XCTAssertEqual(snapshot.profile?.fullName, "Lea Keller")
        XCTAssertEqual(snapshot.grades.first?.institutionName, "Berufsmaturitätsschule Zürich")

        let gradeRequestURL = try XCTUnwrap(recordedURLs.all().first { $0.path.hasSuffix("/api/gradebook/v1/grade") })
        let comps = try XCTUnwrap(URLComponents(url: gradeRequestURL, resolvingAgainstBaseURL: false))
        let query = Dictionary(uniqueKeysWithValues: (comps.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(query["per_page"], "200")
    }

    func testMoodleFetchCalendarEventsRethrowsUnauthorized() async throws {
        StubBackendAuditURLProtocol.handlerBox.set { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["Content-Type": "application/json"]
            )!
            let invalidTokenPayload = """
            {"exception":"moodle_exception","errorcode":"invalidtoken","message":"Invalid token"}
            """
            return (response, Data(invalidTokenPayload.utf8))
        }
        defer { StubBackendAuditURLProtocol.handlerBox.set(nil) }

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubBackendAuditURLProtocol.self]
        let httpClient = HTTPClient(session: URLSession(configuration: config))
        let keychain = InMemoryAuditKeychain()
        let authService = MoodleAuthService(httpClient: httpClient, keychain: keychain)
        authService.saveSession(MoodleSession(token: "expired-token", privateToken: nil, userID: 1, username: "lea", fullName: "Lea", siteName: "Moodle"))
        let apiClient = MoodleAPIClient(httpClient: httpClient, authService: authService)
        let service = MoodleService(apiClient: apiClient, authService: authService)

        do {
            _ = try await service.fetchCalendarEvents(courseNameMap: [:])
            XCTFail("Expected HTTPError.unauthorized to be thrown")
        } catch let error as HTTPError {
            XCTAssertEqual(error, .unauthorized)
        }
    }

    func testSyncChangeDetectorAlertsAcrossAllCategories() throws {
        let notifPrefs = NotificationPreferences(
            isEnabled: true,
            notifyNewGrades: true,
            notifyCancelledSchoolLessons: true,
            notifyCancelledTrains: true,
            notifyExtranetApprovals: true,
            notifyMonthlyTimeSubmission: true,
            notifyPersonalReminders: true
        )

        // 1. Extranet: new grade, released monthly completion, and Notenabzug/Notenauszug notification.
        let prevSnapshot = ExtranetDashboardSnapshot(
            profile: nil,
            grades: [
                ExtranetGrade(id: "g-old", personID: "1", moduleID: "m1", grade: 5.0, moduleName: "Mathematik")
            ],
            gradeBooks: [],
            todayRecords: [],
            periodRecords: [],
            monthlyCompletions: [
                MonthlyCompletion(id: "comp-1", affectingDate: Date(timeIntervalSince1970: 1_795_000_000), rawAffectingDate: "2026-10-01", state: .completed)
            ],
            calculationBases: [],
            notifications: [],
            partialWarnings: []
        )
        let currSnapshot = ExtranetDashboardSnapshot(
            profile: nil,
            grades: [
                ExtranetGrade(id: "g-old", personID: "1", moduleID: "m1", grade: 5.0, moduleName: "Mathematik"),
                ExtranetGrade(id: "g-new", personID: "1", moduleID: "m2", grade: 5.5, moduleName: "M187")
            ],
            gradeBooks: [],
            todayRecords: [],
            periodRecords: [],
            monthlyCompletions: [
                MonthlyCompletion(id: "comp-1", affectingDate: Date(timeIntervalSince1970: 1_795_000_000), rawAffectingDate: "2026-10-01", state: .released)
            ],
            calculationBases: [],
            notifications: [
                ExtranetNotification(id: "n-1", title: "Notenauszug freigegeben", message: "Dein Notenabzug steht bereit.", seen: false)
            ],
            partialWarnings: []
        )

        let extranetAlerts = SyncChangeDetector.detectExtranetChanges(
            previous: prevSnapshot,
            current: currSnapshot,
            preferences: notifPrefs,
            language: .german
        )
        XCTAssertEqual(extranetAlerts.filter { $0.category == .newGrade }.count, 1)
        XCTAssertTrue(extranetAlerts.contains { $0.category == .newGrade && $0.title.contains("M187") })
        XCTAssertEqual(extranetAlerts.filter { $0.category == .extranetApproval }.count, 2)
        XCTAssertTrue(extranetAlerts.contains { $0.id == "completion-released-comp-1" })
        XCTAssertTrue(extranetAlerts.contains { $0.id == "extranet-notif-n-1" })

        // 2. Cancelled Mon/Tue lessons (2026-11-23 is Monday, 2026-11-25 is Wednesday).
        let zurichTZ = try XCTUnwrap(TimeZone(identifier: "Europe/Zurich"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zurichTZ
        let monStart = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 23, hour: 8, minute: 15)))
        let wedStart = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 25, hour: 8, minute: 15)))

        let prevLessons = [
            ICSEvent(id: "mon-1", title: "Mathematik", location: "B201", notes: nil, startDate: monStart, endDate: monStart.addingTimeInterval(5400), isAllDay: false, isCancelled: false)
        ]
        let currLessons = [
            ICSEvent(id: "mon-1", title: "Mathematik", location: "B201", notes: nil, startDate: monStart, endDate: monStart.addingTimeInterval(5400), isAllDay: false, isCancelled: true),
            ICSEvent(id: "wed-1", title: "Workshop", location: "Bbc", notes: nil, startDate: wedStart, endDate: wedStart.addingTimeInterval(5400), isAllDay: false, isCancelled: true)
        ]

        let lessonAlerts = SyncChangeDetector.detectCancelledLessons(
            previous: prevLessons,
            current: currLessons,
            schoolWeekdays: [2, 3],
            preferences: notifPrefs,
            language: .german
        )
        XCTAssertEqual(lessonAlerts.count, 1)
        XCTAssertEqual(lessonAlerts.first?.category, .cancelledSchoolLesson)
        XCTAssertTrue(lessonAlerts.first?.title.contains("Mathematik") == true)

        // 3. Cancelled SBB train & severe delay.
        let normalSBB = SBBConnection(
            from: SBBCheckpoint(station: SBBStation(id: "1", name: "Bern"), departureTimestamp: 1_795_413_000, delay: 0),
            to: SBBCheckpoint(station: SBBStation(id: "2", name: "Zollikofen"), arrivalTimestamp: 1_795_413_540, delay: 0),
            products: ["S3"]
        )
        let cancelledSBB = SBBConnection(
            from: SBBCheckpoint(station: SBBStation(id: "1", name: "Bern"), departureTimestamp: 1_795_413_000, delay: 0, cancelled: true),
            to: SBBCheckpoint(station: SBBStation(id: "2", name: "Zollikofen"), arrivalTimestamp: 1_795_413_540, delay: 0),
            products: ["S3"]
        )
        let delayedSBB = SBBConnection(
            from: SBBCheckpoint(station: SBBStation(id: "1", name: "Bern"), departureTimestamp: 1_795_414_000, delay: 8),
            to: SBBCheckpoint(station: SBBStation(id: "2", name: "Zollikofen"), arrivalTimestamp: 1_795_414_540, delay: 8),
            products: ["IC 8"]
        )

        let trainAlerts = SyncChangeDetector.detectSBBDisruptions(
            previous: [normalSBB],
            current: [cancelledSBB, delayedSBB],
            preferences: notifPrefs,
            language: .german
        )
        XCTAssertEqual(trainAlerts.count, 2)
        XCTAssertTrue(trainAlerts.allSatisfy { $0.category == .cancelledOrDelayedTrain })

        // 4. Disabled notifications produce zero alerts.
        var disabledPrefs = notifPrefs
        disabledPrefs.isEnabled = false
        XCTAssertTrue(SyncChangeDetector.detectExtranetChanges(previous: prevSnapshot, current: currSnapshot, preferences: disabledPrefs, language: .german).isEmpty)
        XCTAssertTrue(SyncChangeDetector.detectCancelledLessons(previous: prevLessons, current: currLessons, preferences: disabledPrefs, language: .german).isEmpty)
        XCTAssertTrue(SyncChangeDetector.detectSBBDisruptions(previous: [normalSBB], current: [cancelledSBB], preferences: disabledPrefs, language: .german).isEmpty)

        // 5. Scheduled specs for personal reminders & monthly time submission.
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 15, hour: 10, minute: 0)))
        let reminderDue = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 20, hour: 17, minute: 0)))
        let prefs = DisplayPreferences(
            reminders: [
                PersonalReminder(id: "rem-1", title: "Notenauszug abgeben", dueDate: reminderDue, isCompleted: false, notifyAtDeadline: true, subject: "BMS")
            ],
            notifications: notifPrefs
        )
        let specs = SyncChangeDetector.buildScheduledSpecs(preferences: prefs, now: now, timeZone: zurichTZ)
        XCTAssertTrue(specs.contains { $0.id == "bbc.reminder.rem-1" && $0.category == .personalReminder })
        XCTAssertEqual(specs.filter { $0.category == .monthlyTimeSubmission }.count, 3)
    }

    func testDisplayPreferencesBackwardsCompatibleDecodeWithNewFields() throws {
        let legacyJSON = """
        {
          "language": "de",
          "appearance": "system",
          "defaultCalendarMode": "agenda",
          "icsTimetableURL": "https://example.com/cal.ics",
          "showExtranetSchoolDays": true
        }
        """

        let decoded = try JSONDecoder().decode(DisplayPreferences.self, from: Data(legacyJSON.utf8))
        XCTAssertFalse(decoded.hasCompletedOnboarding)
        XCTAssertEqual(decoded.tam.schoolSlug, "bmz")
        XCTAssertEqual(decoded.tam.stundenplanICSURL, "")
        XCTAssertFalse(decoded.tam.isConnected)
        XCTAssertEqual(decoded.schoolWeekdays, [2, 3])
        XCTAssertTrue(decoded.smartWeekdayCalendarSplit)
        XCTAssertEqual(decoded.berufsschuleIncludedSubjects, [])
        XCTAssertEqual(decoded.berufsschuleExcludedSubjects, [])
        XCTAssertEqual(decoded.reminders, [])
        XCTAssertFalse(decoded.notifications.isEnabled)
        XCTAssertTrue(decoded.notifications.notifyNewGrades)
        XCTAssertTrue(decoded.notifications.notifyCancelledSchoolLessons)
        XCTAssertTrue(decoded.notifications.notifyCancelledTrains)
        XCTAssertTrue(decoded.notifications.notifyExtranetApprovals)
        XCTAssertTrue(decoded.notifications.notifyMonthlyTimeSubmission)
        XCTAssertTrue(decoded.notifications.notifyPersonalReminders)
        XCTAssertTrue(decoded.dashboardWidgets.contains { $0.kind == .reminders })

        var updated = decoded
        updated.hasCompletedOnboarding = true
        updated.tam = TAMPreferences(schoolSlug: "tbz", stundenplanICSURL: "https://intranet.tam.ch/tbz/feed.ics", isConnected: true)
        updated.notifications.isEnabled = true
        updated.reminders = [
            PersonalReminder(id: "r1", title: "Lernbericht", dueDate: Date(timeIntervalSince1970: 1_795_600_000), isCompleted: false, notifyAtDeadline: true, subject: "Bbc")
        ]

        let roundTripped = try JSONDecoder().decode(DisplayPreferences.self, from: JSONEncoder().encode(updated))
        XCTAssertEqual(roundTripped, updated)
    }

    func testLocalCacheStoreConcurrentSavesAndLoads() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("BbcAuditCache_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = LocalCacheStore(directoryURL: tempDir)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for idx in 0..<20 {
                group.addTask {
                    try store.save(["item-\(idx)"], key: "key_\(idx % 5)")
                    _ = store.load([String].self, for: "key_\(idx % 5)")
                }
            }
            try await group.waitForAll()
        }
        XCTAssertGreaterThan(store.totalByteCount(), 0)
    }
}

private final class InMemoryAuditKeychain: KeychainStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String: Data] = [:]

    func saveData(_ data: Data, for key: String) throws {
        lock.lock()
        defer { lock.unlock() }
        storage[key] = data
    }

    func loadData(for key: String) throws -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return storage[key]
    }

    func deleteValue(for key: String) throws {
        lock.lock()
        defer { lock.unlock() }
        storage.removeValue(forKey: key)
    }
}

private final class AuditLockedRecorder<Element: Sendable>: @unchecked Sendable {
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

private final class AuditStubHandlerBox: @unchecked Sendable {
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

private final class StubBackendAuditURLProtocol: URLProtocol {
    static let handlerBox = AuditStubHandlerBox()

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

extension BackendAuditNotificationTests {
    func testWorkingHoursReadsAllPagesEvenWhenServerCapsPageSize() async throws {
        StubBackendAuditURLProtocol.handlerBox.set { request in
            let url = request.url!
            let page = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "page" }?.value ?? "1"
            let body = page == "1" ? #"[{"id":"r1","date":"2026-11-02","from":"08:00","to":"16:00"}]"# :
                page == "2" ? #"[{"id":"r2","date":"2026-11-03","from":"08:00","to":"16:00"}]"# : "[]"
            return (HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!, Data(body.utf8))
        }
        defer { StubBackendAuditURLProtocol.handlerBox.set(nil) }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubBackendAuditURLProtocol.self]
        let http = HTTPClient(session: URLSession(configuration: config))
        let keychain = InMemoryAuditKeychain()
        let token = ExtranetToken(accessToken: "test-token", refreshToken: "refresh", idToken: nil, tokenType: "Bearer", scope: "openid", expiresAt: Date().addingTimeInterval(3600))
        try keychain.saveCodable(token, for: "extranet.oauth.token")
        let auth = ExtranetAuthService(httpClient: http, keychain: keychain)
        let service = ExtranetService(apiClient: ExtranetAPIClient(httpClient: http, authService: auth), authService: auth)
        let records = try await service.fetchCurrentMonthAndWeekRecords(personID: "4298")
        XCTAssertEqual(records.map(\.id), ["r1", "r2"])
        XCTAssertEqual(records.compactMap { $0.durationMinutes() }.reduce(0, +), 960)
    }
}
