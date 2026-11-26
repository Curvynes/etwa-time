import BackgroundTasks
import Foundation
import UserNotifications
import XCTest
@testable import BbcStudent

final class ProductionHardeningTests: XCTestCase {
    // MARK: - DisplayPreferences.userDisplayName & L10n.greeting

    func testDisplayPreferencesUserDisplayNameBackwardsCompatibleDecodeAndWidgetDedup() throws {
        let legacyJSON = """
        {
          "language": "de",
          "appearance": "system"
        }
        """
        let decodedLegacy = try JSONDecoder().decode(DisplayPreferences.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decodedLegacy.userDisplayName, "")

        let nullNameJSON = """
        {
          "language": "en",
          "userDisplayName": null,
          "dashboardWidgets": [
            { "kind": "summary", "isEnabled": false },
            { "kind": "summary", "isEnabled": true },
            { "kind": "weather", "isEnabled": true }
          ]
        }
        """
        let decodedNull = try JSONDecoder().decode(DisplayPreferences.self, from: Data(nullNameJSON.utf8))
        XCTAssertEqual(decodedNull.userDisplayName, "")
        XCTAssertEqual(decodedNull.dashboardWidgets.count, DashboardWidgetKind.defaultOrder.count)
        XCTAssertEqual(Set(decodedNull.dashboardWidgets.map(\.kind)).count, DashboardWidgetKind.defaultOrder.count)
        XCTAssertEqual(decodedNull.dashboardWidgets.first?.kind, .summary)
        XCTAssertEqual(decodedNull.dashboardWidgets.first?.isEnabled, false)

        var configured = decodedNull
        configured.userDisplayName = "Lea Keller"
        let encoded = try JSONEncoder().encode(configured)
        let roundTripped = try JSONDecoder().decode(DisplayPreferences.self, from: encoded)
        XCTAssertEqual(roundTripped.userDisplayName, "Lea Keller")
        XCTAssertEqual(roundTripped, configured)
    }

    func testL10nGreetingAndFileUnavailableStrings() {
        let de = L10n(.german)
        let en = L10n(.english)

        XCTAssertEqual(de.greeting("Lea"), "Hallo, Lea")
        XCTAssertEqual(en.greeting("Lea"), "Hello, Lea")
        XCTAssertEqual(de.greeting(nil), "Hallo")
        XCTAssertEqual(de.greeting(""), "Hallo")
        XCTAssertEqual(en.greeting(nil), "Hello")
        XCTAssertEqual(en.greeting(""), "Hello")

        XCTAssertEqual(de.fileUnavailableTitle, "Datei nicht verfügbar")
        XCTAssertEqual(en.fileUnavailableTitle, "File Unavailable")
        XCTAssertFalse(de.fileUnavailableMessage.isEmpty)
        XCTAssertFalse(en.fileUnavailableMessage.isEmpty)
    }

    // MARK: - KeychainStore Accessibility & CRUD

    func testKeychainStoreAccessibilityAttributesAndCRUD() throws {
        XCTAssertFalse(KeychainStore.backgroundAccessibilityValue.isEmpty)
        XCTAssertEqual(
            KeychainStore.defaultAccessibility as String,
            KeychainStore.backgroundAccessibilityValue
        )

        let payload = Data("token-secret".utf8)
        let attrs = KeychainStore.saveAttributes(data: payload)
        XCTAssertTrue(attrs.values.contains { ($0 as? Data) == payload })
        XCTAssertTrue(attrs.values.contains { ($0 as? String) == KeychainStore.backgroundAccessibilityValue })

        XCTAssertNotNil(KeychainError.unexpectedStatus(-25300).errorDescription)
        XCTAssertNotNil(KeychainError.encodingFailed.errorDescription)

        let service = "ch.bbcag.student.tests.\(UUID().uuidString)"
        let store = KeychainStore(service: service)
        let key = "oauth.token"
        defer { try? store.deleteValue(for: key) }

        do {
            try store.saveData(Data("first-secret".utf8), for: key)
        } catch KeychainError.unexpectedStatus(let status) where status == -34018 {
            throw XCTSkip("Keychain entitlement unavailable in this test runner (\(status))")
        }

        XCTAssertEqual(try store.loadData(for: key), Data("first-secret".utf8))

        // Overwrite existing entry and confirm update semantics.
        try store.saveData(Data("second-secret".utf8), for: key)
        XCTAssertEqual(try store.loadData(for: key), Data("second-secret".utf8))

        // Codable round-trip.
        let session = MoodleSession(
            token: "ws-abc",
            privateToken: "priv-xyz",
            userID: 7,
            username: "l.keller",
            fullName: "Lea Keller",
            siteName: "Bbc Moodle"
        )
        try store.saveCodable(session, for: key)
        XCTAssertEqual(try store.loadCodable(MoodleSession.self, for: key), session)

        // Delete and verify idempotent re-delete does not throw.
        try store.deleteValue(for: key)
        XCTAssertNil(try store.loadData(for: key))
        XCTAssertNoThrow(try store.deleteValue(for: key))
    }

    // MARK: - MoodleAPIClient, MoodleService & MoodleAuthService

    func testMoodleAPIClientURLSafetySanitizationAndErrorMapping() async throws {
        let recordedRequests = HardeningLockedRecorder<URLRequest>()
        StubHardeningURLProtocol.handlerBox.set { request in
            recordedRequests.append(request)
            let url = request.url ?? URL(fileURLWithPath: "/")
            if url.path.contains("pluginfile.php") {
                return (Self.httpResponse(url: url, status: 200), Data("PDF-BYTES".utf8))
            }
            let body = StubHardeningURLProtocol.bodyString(for: request)
            if body.contains("core_webservice_get_site_info") {
                let json = """
                {"exception":"moodle_exception","errorcode":"accessexception","message":"Forbidden WS"}
                """
                return (Self.httpResponse(url: url, status: 200), Data(json.utf8))
            }
            return (Self.httpResponse(url: url, status: 200), Data("{}".utf8))
        }
        defer { StubHardeningURLProtocol.handlerBox.set(nil) }

        let client = Self.makeStubbedHTTPClient()
        let keychain = InMemoryHardeningKeychain()
        let authService = MoodleAuthService(httpClient: client, keychain: keychain)
        let apiClient = MoodleAPIClient(httpClient: client, authService: authService)

        // Empty or missing session token cannot build authenticated file URL or perform WS calls.
        XCTAssertNil(apiClient.authenticatedFileURL(from: "https://moodle.bbcag.ch/pluginfile.php/1/file.pdf"))
        authService.saveSession(MoodleSession(token: "", privateToken: nil, userID: nil, username: nil, fullName: nil, siteName: nil))
        XCTAssertNil(apiClient.authenticatedFileURL(from: "https://moodle.bbcag.ch/pluginfile.php/1/file.pdf"))

        do {
            _ = try await apiClient.call(MoodleSiteInfo.self, function: "core_webservice_get_site_info")
            XCTFail("Expected HTTPError.unauthorized for empty token")
        } catch let error as HTTPError {
            XCTAssertEqual(error, .unauthorized)
        }

        // Valid session replaces existing `token` param without duplication.
        authService.saveSession(MoodleSession(token: "fresh-ws-token", privateToken: nil, userID: 42, username: "lea", fullName: "Lea", siteName: "Moodle"))
        let fileURL = try XCTUnwrap(
            apiClient.authenticatedFileURL(from: "https://moodle.bbcag.ch/webservice/pluginfile.php/1/mod_resource/file.pdf?token=old-token&forcedownload=1")
        )
        let comps = try XCTUnwrap(URLComponents(url: fileURL, resolvingAgainstBaseURL: false))
        let tokenItems = (comps.queryItems ?? []).filter { $0.name == "token" }
        XCTAssertEqual(tokenItems.map(\.value), ["fresh-ws-token"])
        XCTAssertEqual(comps.queryItems?.first(where: { $0.name == "forcedownload" })?.value, "1")

        // Traversal filename `..` or `.` or empty sanitizes safely into `MoodleFiles/resource`.
        let downloaded = try await apiClient.downloadFile(
            from: "https://moodle.bbcag.ch/webservice/pluginfile.php/1/mod_resource/file.pdf",
            suggestedFilename: ".."
        )
        defer { try? FileManager.default.removeItem(at: downloaded) }
        XCTAssertEqual(downloaded.deletingLastPathComponent().lastPathComponent, "MoodleFiles")
        XCTAssertEqual(downloaded.lastPathComponent, "resource")
        XCTAssertEqual(try Data(contentsOf: downloaded), Data("PDF-BYTES".utf8))

        // Moodle HTTP-200 accessexception maps to HTTPError.forbidden.
        do {
            _ = try await apiClient.call(MoodleSiteInfo.self, function: "core_webservice_get_site_info")
            XCTFail("Expected HTTPError.forbidden")
        } catch let error as HTTPError {
            XCTAssertEqual(error, .forbidden)
        }
    }

    func testMoodleServiceHandlesDuplicateCourseIDsAndSubFetchUnauthorized() async throws {
        StubHardeningURLProtocol.handlerBox.set { request in
            let url = request.url ?? URL(fileURLWithPath: "/")
            let body = StubHardeningURLProtocol.bodyString(for: request)

            if body.contains("core_webservice_get_site_info") {
                let json = """
                {"sitename":"Bbc Moodle","username":"lea","fullname":"Lea Keller","userid":101}
                """
                return (Self.httpResponse(url: url, status: 200), Data(json.utf8))
            }
            if body.contains("core_enrol_get_users_courses") {
                // Duplicate course ID 88 should not trap Dictionary(uniqueKeysWithValues:).
                let json = """
                [
                  {"id":88,"shortname":"M187","fullname":"Modul 187 A"},
                  {"id":88,"shortname":"M187","fullname":"Modul 187 B"}
                ]
                """
                return (Self.httpResponse(url: url, status: 200), Data(json.utf8))
            }
            if body.contains("mod_assign_get_assignments") {
                let json = """
                {"exception":"moodle_exception","errorcode":"expiredtoken","message":"Expired"}
                """
                return (Self.httpResponse(url: url, status: 200), Data(json.utf8))
            }
            if body.contains("mod_forum_get_forums_by_courses") {
                return (Self.httpResponse(url: url, status: 200), Data("[]".utf8))
            }
            if body.contains("core_calendar_get_calendar_upcoming_view") {
                return (Self.httpResponse(url: url, status: 200), Data(#"{"events":[]}"#.utf8))
            }
            if body.contains("core_calendar_get_calendar_monthly_view") {
                return (Self.httpResponse(url: url, status: 200), Data(#"{"weeks":[]}"#.utf8))
            }
            if body.contains("gradereport_overview_get_course_grades") {
                return (Self.httpResponse(url: url, status: 200), Data(#"{"grades":[]}"#.utf8))
            }
            return (Self.httpResponse(url: url, status: 200), Data("[]".utf8))
        }
        defer { StubHardeningURLProtocol.handlerBox.set(nil) }

        let client = Self.makeStubbedHTTPClient()
        let keychain = InMemoryHardeningKeychain()
        let authService = MoodleAuthService(httpClient: client, keychain: keychain)
        authService.saveSession(MoodleSession(token: "ws-token", privateToken: nil, userID: 101, username: "lea", fullName: "Lea", siteName: "Moodle"))
        let apiClient = MoodleAPIClient(httpClient: client, authService: authService)
        let service = MoodleService(apiClient: apiClient, authService: authService)

        do {
            _ = try await service.fetchSnapshot()
            XCTFail("Expected HTTPError.unauthorized from expired assignment sub-fetch")
        } catch let error as HTTPError {
            XCTAssertEqual(error, .unauthorized)
        }

        // Now return valid empty assignments so duplicate course IDs succeed cleanly.
        StubHardeningURLProtocol.handlerBox.set { request in
            let url = request.url ?? URL(fileURLWithPath: "/")
            let body = StubHardeningURLProtocol.bodyString(for: request)
            if body.contains("core_webservice_get_site_info") {
                return (Self.httpResponse(url: url, status: 200), Data(#"{"sitename":"Bbc Moodle","username":"lea","fullname":"Lea Keller","userid":101}"#.utf8))
            }
            if body.contains("core_enrol_get_users_courses") {
                return (Self.httpResponse(url: url, status: 200), Data(#"[{"id":88,"shortname":"M187","fullname":"Modul 187 A"},{"id":88,"shortname":"M187","fullname":"Modul 187 B"}]"#.utf8))
            }
            if body.contains("mod_assign_get_assignments") {
                return (Self.httpResponse(url: url, status: 200), Data(#"{"courses":[]}"#.utf8))
            }
            if body.contains("mod_forum_get_forums_by_courses") {
                return (Self.httpResponse(url: url, status: 200), Data("[]".utf8))
            }
            if body.contains("core_calendar_get_calendar_upcoming_view") {
                return (Self.httpResponse(url: url, status: 200), Data(#"{"events":[]}"#.utf8))
            }
            if body.contains("core_calendar_get_calendar_monthly_view") {
                return (Self.httpResponse(url: url, status: 200), Data(#"{"weeks":[]}"#.utf8))
            }
            return (Self.httpResponse(url: url, status: 200), Data(#"{"grades":[]}"#.utf8))
        }

        let snapshot = try await service.fetchSnapshot()
        XCTAssertEqual(snapshot.courses.count, 2)
    }

    func testMoodleAuthServiceParseSSOCallbackStripsFragmentAndRejectsMissingToken() throws {
        let passport = "555123456"
        let siteURL = "https://moodle.bbcag.ch"
        let sig = PKCEPair.md5Hex(siteURL + "/" + passport)
        let payload = "\(sig):::ws_secret_999:::priv_111"
        let encoded = Data(payload.utf8).base64EncodedString()
        let urlWithFragment = try XCTUnwrap(URL(string: "bbcstudent://token=\(encoded)#_=_"))

        let parsed = try MoodleAuthService.parseSSOCallback(
            url: urlWithFragment,
            expectedPassport: passport,
            siteURL: "\(siteURL)/"
        )
        XCTAssertEqual(parsed.token, "ws_secret_999")
        XCTAssertEqual(parsed.privateToken, "priv_111")

        let emptyTokenSig = PKCEPair.md5Hex(siteURL + passport)
        let emptyPayload = Data("\(emptyTokenSig):::".utf8).base64EncodedString()
        let emptyURL = try XCTUnwrap(URL(string: "bbcstudent://token=\(emptyPayload)"))
        XCTAssertThrowsError(
            try MoodleAuthService.parseSSOCallback(url: emptyURL, expectedPassport: passport, siteURL: siteURL)
        ) { error in
            XCTAssertEqual(error as? MoodleAuthError, .missingToken)
        }
    }

    // MARK: - ExtranetAuthService, ExtranetAPIClient, ExtranetService & PKCEPair

    func testExtranetAuthRejectsInsecureConfigCoalesces401RefreshAndPropagatesErrors() async throws {
        let tokenHits = HardeningLockedRecorder<URL>()
        StubHardeningURLProtocol.handlerBox.set { request in
            let url = request.url ?? URL(fileURLWithPath: "/")
            if url.path.hasSuffix("/assets/config/config.json") {
                // Insecure HTTP authProvider must be rejected in favor of ExtranetConfig.default.
                let badConfig = """
                {
                  "authProvider": "http://insecure.example.com",
                  "apiBaseUrl": "https://api.extranet.bbcag.ch",
                  "clientId": "evil",
                  "legacyFrontendUrl": "https://legacy.extranet.bbcag.ch",
                  "accountFrontendUrl": "https://account.bbcag.ch",
                  "host": "https://extranet.bbcag.ch"
                }
                """
                return (Self.httpResponse(url: url, status: 200), Data(badConfig.utf8))
            }
            if url.path.hasSuffix("/oauth/token") {
                tokenHits.append(url)
                let jwt = Self.makeExtranetJWT(personID: "4298")
                let json = """
                {"access_token":"\(jwt)","refresh_token":"refresh-2","token_type":"Bearer","expires_in":3600}
                """
                return (Self.httpResponse(url: url, status: 200), Data(json.utf8))
            }
            if url.path.hasSuffix("/api/person/v1/notification") {
                let auth = request.value(forHTTPHeaderField: "Authorization") ?? ""
                if auth == "Bearer expired-access" {
                    return (Self.httpResponse(url: url, status: 401), Data())
                }
                return (Self.httpResponse(url: url, status: 200), Data("[]".utf8))
            }
            return (Self.httpResponse(url: url, status: 200), Data("[]".utf8))
        }
        defer { StubHardeningURLProtocol.handlerBox.set(nil) }

        let client = Self.makeStubbedHTTPClient()
        let keychain = InMemoryHardeningKeychain()
        let initialToken = ExtranetToken(
            accessToken: "expired-access",
            refreshToken: "refresh-1",
            idToken: nil,
            tokenType: "Bearer",
            scope: "openid",
            expiresAt: Date().addingTimeInterval(3600)
        )
        try keychain.saveCodable(initialToken, for: "extranet.oauth.token")

        let authService = ExtranetAuthService(httpClient: client, keychain: keychain)
        await authService.refreshRuntimeConfigIfPossible()
        let currentCfg = await authService.currentConfig()
        XCTAssertEqual(currentCfg, ExtranetConfig.default)

        let apiClient = ExtranetAPIClient(httpClient: client, authService: authService)
        async let firstCall: [ExtranetNotification] = apiClient.get([ExtranetNotification].self, path: "/api/person/v1/notification")
        async let secondCall: [ExtranetNotification] = apiClient.get([ExtranetNotification].self, path: "/api/person/v1/notification")
        let (r1, r2) = try await (firstCall, secondCall)
        XCTAssertEqual(r1, [])
        XCTAssertEqual(r2, [])
        // Coalesced refresh: at most 1 /oauth/token call even when two concurrent 401s occurred.
        XCTAssertEqual(tokenHits.all().count, 1)

        // Logout during an in-flight refresh must prevent the completed response from re-persisting a token.
        let logoutKeychain = InMemoryHardeningKeychain()
        let staleToken = ExtranetToken(
            accessToken: Self.makeExtranetJWT(personID: "4298"),
            refreshToken: "refresh-stale",
            idToken: nil,
            tokenType: "Bearer",
            scope: "openid",
            expiresAt: Date().addingTimeInterval(-600)
        )
        try logoutKeychain.saveCodable(staleToken, for: "extranet.oauth.token")
        StubHardeningURLProtocol.handlerBox.set { request in
            let url = request.url ?? URL(fileURLWithPath: "/")
            if url.path.hasSuffix("/oauth/token") {
                Thread.sleep(forTimeInterval: 0.08)
                let jwt = Self.makeExtranetJWT(personID: "4298")
                let json = """
                {"access_token":"\(jwt)","refresh_token":"refresh-revived","token_type":"Bearer","expires_in":3600}
                """
                return (Self.httpResponse(url: url, status: 200), Data(json.utf8))
            }
            return (Self.httpResponse(url: url, status: 200), Data("[]".utf8))
        }
        let logoutAuth = ExtranetAuthService(httpClient: client, keychain: logoutKeychain)
        let inFlightRefresh = Task {
            try await logoutAuth.refreshAccessToken()
        }
        try await Task.sleep(nanoseconds: 15_000_000)
        await logoutAuth.logout()
        _ = try? await inFlightRefresh.value
        let tokenAfterLogout = await logoutAuth.currentToken()
        XCTAssertNil(tokenAfterLogout)
        XCTAssertNil(try logoutKeychain.loadData(for: "extranet.oauth.token"))

        // Missing refresh token error propagates cleanly from fetchBackgroundAlertSnapshot.
        let expiredNoRefreshKeychain = InMemoryHardeningKeychain()
        let expiredNoRefreshToken = ExtranetToken(
            accessToken: Self.makeExtranetJWT(personID: "4298"),
            refreshToken: nil,
            idToken: nil,
            tokenType: "Bearer",
            scope: "openid",
            expiresAt: Date().addingTimeInterval(-600)
        )
        try expiredNoRefreshKeychain.saveCodable(expiredNoRefreshToken, for: "extranet.oauth.token")
        let noRefreshAuth = ExtranetAuthService(httpClient: client, keychain: expiredNoRefreshKeychain)
        let noRefreshService = ExtranetService(
            apiClient: ExtranetAPIClient(httpClient: client, authService: noRefreshAuth),
            authService: noRefreshAuth
        )

        do {
            _ = try await noRefreshService.fetchBackgroundAlertSnapshot(
                includeGrades: true,
                includeApprovals: false,
                mergingWith: nil
            )
            XCTFail("Expected ExtranetAuthError.missingRefreshToken")
        } catch let error as ExtranetAuthError {
            XCTAssertEqual(error, .missingRefreshToken)
        }

        // Neither grades nor approvals requested returns existing snapshot with 0 network calls.
        let preserved = ExtranetDashboardSnapshot(
            profile: ExtranetPersonProfile(id: "4298", forename: "Lea", surname: "Keller"),
            grades: [],
            gradeBooks: [],
            todayRecords: [],
            periodRecords: [],
            monthlyCompletions: [],
            calculationBases: [],
            notifications: [],
            partialWarnings: []
        )
        let untouched = try await noRefreshService.fetchBackgroundAlertSnapshot(
            includeGrades: false,
            includeApprovals: false,
            mergingWith: preserved
        )
        XCTAssertEqual(untouched, preserved)
        XCTAssertFalse(PKCEPair.randomState(byteCount: 0).isEmpty)
        XCTAssertFalse(PKCEPair.randomState(byteCount: -5).isEmpty)
    }

    // MARK: - TAMIntranetService & TAMSchoolCatalog Edge Cases

    func testTAMIntranetServiceURLSafetyDateKeyedTimetableAndGradeEdgeCases() throws {
        XCTAssertEqual(TAMSchoolCatalog.normalizedSlug("../../evil"), "bmz")
        XCTAssertEqual(TAMSchoolCatalog.normalizedSlug("https://intranet.tam.ch/tbz/calendar?x=1"), "tbz")
        XCTAssertEqual(
            TAMIntranetService.portalURL(schoolSlug: " BMZ ", section: .grades)?.absoluteString,
            "https://intranet.tam.ch/bmz/"
        )

        // Date-keyed map, millisecond epoch timestamps, all-day fallback (+1 Zurich day), nested room & teachers array, deduplicated IDs.
        let ajaxJSON = """
        {
          "schedule": {
            "2026-11-23": [
              {
                "id": "dup-1",
                "title": "Physik",
                "startTime": "08:15",
                "endTime": "09:45",
                "room": { "name": "B402" },
                "teachers": [{ "name": "Dr. Schmid" }, { "name": "M. Frei" }],
                "classNames": ["fc-event", "strike-through"]
              },
              {
                "id": "dup-1",
                "title": "Physik Duplikat",
                "startTime": "08:15",
                "endTime": "09:45"
              },
              {
                "title": "Projekttag",
                "date": "2026-11-24",
                "isAllDay": true
              }
            ]
          }
        }
        """
        let events = TAMIntranetService.parseAjaxTimetableResponse(Data(ajaxJSON.utf8), schoolSlug: "bmz")
        XCTAssertEqual(events.count, 2)
        XCTAssertEqual(events[0].location, "B402")
        XCTAssertEqual(events[0].notes, "Dr. Schmid, M. Frei")
        XCTAssertTrue(events[0].isCancelled)
        XCTAssertTrue(events[1].isAllDay)
        XCTAssertEqual(events[1].endDate.timeIntervalSince(events[1].startDate), 86_400, accuracy: 3600)

        let gradesJSON = """
        {
          "grades": [
            {
              "subject": "Physik",
              "title": "Optik",
              "grade": "4,75*",
              "weight": "25%",
              "date": "23.11.2026"
            },
            {
              "subject": "Ungültig Hoch",
              "grade": 7.5
            },
            {
              "subject": "Ungültig Tief",
              "grade": 0.5
            }
          ]
        }
        """
        let grades = TAMIntranetService.parseExtractedGradesJSON(Data(gradesJSON.utf8), schoolSlug: "tbz")
        XCTAssertEqual(grades.count, 1)
        XCTAssertEqual(grades[0].institutionName, "Berufsschule · TBZ")
        XCTAssertEqual(grades[0].grade, 4.75, accuracy: 0.001)
        XCTAssertEqual(grades[0].weight ?? 0, 0.25, accuracy: 0.001)
        XCTAssertNotNil(grades[0].createdAt)
    }

    // MARK: - BackgroundRefreshPolicy, BackgroundRefreshManager & NotificationManager

    func testBackgroundRefreshMidnightWraparoundDSTClockSkewAndTAMCooldown() async throws {
        let tz = try XCTUnwrap(TimeZone(identifier: "Europe/Zurich"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = tz

        // 1. Midnight wraparound (early morning arrival 00:30 -> rangeStart = -60 -> Sunday 23:30..23:59 valid for Monday commute).
        let earlyMorningCommute = CommutePreferences(
            mode: .sbbAPI,
            homeStation: "Bern",
            workplaceStation: "Zürich Altstetten",
            morningArrivalTime: "00:30",
            eveningDepartureTime: "17:00"
        )
        let lateEveningCommute = CommutePreferences(
            mode: .sbbAPI,
            homeStation: "Bern",
            workplaceStation: "Zürich Altstetten",
            morningArrivalTime: "07:30",
            eveningDepartureTime: "23:45"
        )
        let sunday2345 = try Self.zurichDate(year: 2026, month: 11, day: 22, hour: 23, minute: 45)
        let friday2345 = try Self.zurichDate(year: 2026, month: 11, day: 27, hour: 23, minute: 45)
        let tuesday0015 = try Self.zurichDate(year: 2026, month: 11, day: 24, hour: 0, minute: 15)
        let saturday0015 = try Self.zurichDate(year: 2026, month: 11, day: 28, hour: 0, minute: 15)
        let sunday0015 = try Self.zurichDate(year: 2026, month: 11, day: 29, hour: 0, minute: 15)

        XCTAssertEqual(
            BackgroundRefreshPolicy.activeCommuteWindow(now: sunday2345, commute: earlyMorningCommute, timeZone: tz),
            .morning
        )
        XCTAssertNil(
            BackgroundRefreshPolicy.activeCommuteWindow(now: friday2345, commute: earlyMorningCommute, timeZone: tz)
        )
        XCTAssertEqual(
            BackgroundRefreshPolicy.activeCommuteWindow(now: tuesday0015, commute: earlyMorningCommute, timeZone: tz),
            .morning
        )
        XCTAssertEqual(
            BackgroundRefreshPolicy.activeCommuteWindow(now: friday2345, commute: lateEveningCommute, timeZone: tz),
            .evening
        )
        XCTAssertEqual(
            BackgroundRefreshPolicy.activeCommuteWindow(now: tuesday0015, commute: lateEveningCommute, timeZone: tz),
            .evening
        )
        XCTAssertEqual(
            BackgroundRefreshPolicy.activeCommuteWindow(now: saturday0015, commute: lateEveningCommute, timeZone: tz),
            .evening
        )
        XCTAssertNil(
            BackgroundRefreshPolicy.activeCommuteWindow(now: sunday0015, commute: lateEveningCommute, timeZone: tz)
        )

        // When both windows overlap, the scheduler deliberately checks morning first.
        var overlappingCommute = earlyMorningCommute
        overlappingCommute.eveningDepartureTime = "23:45"
        XCTAssertEqual(
            BackgroundRefreshPolicy.activeCommuteWindow(now: tuesday0015, commute: overlappingCommute, timeZone: tz),
            .morning
        )

        // 2. Zurich Spring & Fall DST transition nextEarliestBeginDate targets exact 06:00 local wall clock.
        let notifOnPrefs = DisplayPreferences(
            notifications: NotificationPreferences(isEnabled: true)
        )
        let springNight = try Self.zurichDate(year: 2026, month: 3, day: 29, hour: 1, minute: 30)
        let springMorning = try XCTUnwrap(
            BackgroundRefreshPolicy.nextEarliestBeginDate(from: springNight, preferences: notifOnPrefs, timeZone: tz)
        )
        XCTAssertEqual(calendar.component(.hour, from: springMorning), 6)
        XCTAssertEqual(calendar.component(.minute, from: springMorning), 0)
        XCTAssertTrue(springMorning > springNight)

        let fallNight = try Self.zurichDate(year: 2026, month: 10, day: 24, hour: 23, minute: 30)
        let fallMorning = try XCTUnwrap(
            BackgroundRefreshPolicy.nextEarliestBeginDate(from: fallNight, preferences: notifOnPrefs, timeZone: tz)
        )
        XCTAssertEqual(calendar.component(.day, from: fallMorning), 25)
        XCTAssertEqual(calendar.component(.hour, from: fallMorning), 6)
        XCTAssertEqual(calendar.component(.minute, from: fallMorning), 0)
        XCTAssertTrue(fallMorning > fallNight)

        // 3. Clock-skew healing: future lastCheckAt (> now) must not suppress refresh forever.
        let monday0710 = try Self.zurichDate(year: 2026, month: 11, day: 23, hour: 7, minute: 10)
        let futureStamp = monday0710.addingTimeInterval(3600)
        let skewPrefs = DisplayPreferences(
            icsTimetableURL: "https://school.example.ch/timetable.ics",
            commute: CommutePreferences(mode: .sbbAPI, homeStation: "Bern", workplaceStation: "Zürich HB"),
            schoolWeekdays: [2, 3],
            notifications: NotificationPreferences(
                isEnabled: true,
                notifyNewGrades: true,
                notifyCancelledSchoolLessons: true,
                notifyCancelledTrains: true,
                notifyExtranetApprovals: false,
                notifyMonthlyTimeSubmission: false,
                notifyPersonalReminders: false
            )
        )
        let skewPlan = BackgroundRefreshPolicy.evaluate(
            context: BackgroundRefreshContext(
                now: monday0710,
                timeZone: tz,
                isLowPowerModeEnabled: false,
                isOffline: false,
                notificationAuthGranted: true,
                hasExtranetToken: true,
                preferences: skewPrefs,
                lastExtranetCheckAt: futureStamp,
                lastLessonsCheckAt: futureStamp,
                lastSBBCheckAt: futureStamp
            )
        )
        XCTAssertTrue(skewPlan.shouldRun)
        XCTAssertTrue(skewPlan.fetchExtranetGrades)
        XCTAssertTrue(skewPlan.fetchLessonICS)
        XCTAssertTrue(skewPlan.fetchSBBCommute)

        // 4. Notification specs: timezone attached, sorted by due date, capped at 60, and NaN grade safe formatting.
        let baseNow = try Self.zurichDate(year: 2026, month: 11, day: 15, hour: 10, minute: 0)
        let reminders = (0..<65).reversed().map { idx in
            PersonalReminder(
                id: "r-\(idx)",
                title: "Reminder \(idx)",
                dueDate: baseNow.addingTimeInterval(TimeInterval((idx + 1) * 3600)),
                isCompleted: false,
                notifyAtDeadline: true
            )
        }
        let cappedPrefs = DisplayPreferences(
            reminders: reminders,
            notifications: NotificationPreferences(
                isEnabled: true,
                notifyNewGrades: true,
                notifyCancelledSchoolLessons: false,
                notifyCancelledTrains: false,
                notifyExtranetApprovals: false,
                notifyMonthlyTimeSubmission: true,
                notifyPersonalReminders: true
            )
        )
        let specs = SyncChangeDetector.buildScheduledSpecs(preferences: cappedPrefs, now: baseNow, timeZone: tz)
        XCTAssertEqual(specs.count, 60)
        XCTAssertTrue(specs.allSatisfy { $0.triggerDateComponents.timeZone == tz })
        let reminderSpecs = specs.filter { $0.category == .personalReminder }
        XCTAssertEqual(reminderSpecs.count, 57)
        XCTAssertEqual(reminderSpecs.first?.id, "bbc.reminder.r-0")
        XCTAssertEqual(reminderSpecs.last?.id, "bbc.reminder.r-56")

        let prevEmpty = ExtranetDashboardSnapshot(
            profile: nil, grades: [], gradeBooks: [], todayRecords: [], periodRecords: [],
            monthlyCompletions: [], calculationBases: [], notifications: [], partialWarnings: []
        )
        let currNaNGrade = ExtranetDashboardSnapshot(
            profile: nil,
            grades: [ExtranetGrade(id: "g-nan", personID: "p", moduleID: "m1", grade: .nan, moduleName: "Mathematik")],
            gradeBooks: [], todayRecords: [], periodRecords: [],
            monthlyCompletions: [], calculationBases: [], notifications: [], partialWarnings: []
        )
        let nanAlerts = SyncChangeDetector.detectExtranetChanges(
            previous: prevEmpty,
            current: currNaNGrade,
            preferences: cappedPrefs.notifications,
            language: .german
        )
        XCTAssertEqual(nanAlerts.count, 1)
        XCTAssertTrue(nanAlerts.first?.body.contains("-") == true)

        // 5. BackgroundRefreshManager TAM ICS refresh, cooldown, and task cancellation.
        let upcomingMonday = try Self.nextMondayDate(from: Date(), hour: 9, minute: 0, timeZone: tz)
        let icsFmt = DateFormatter()
        icsFmt.locale = Locale(identifier: "en_US_POSIX")
        icsFmt.timeZone = tz
        icsFmt.dateFormat = "yyyyMMdd'T'HHmmss"
        let lessonStartICS = icsFmt.string(from: upcomingMonday)
        let lessonEndICS = icsFmt.string(from: upcomingMonday.addingTimeInterval(5400))

        StubHardeningURLProtocol.handlerBox.set { request in
            let url = request.url ?? URL(fileURLWithPath: "/")
            let ics = [
                "BEGIN:VCALENDAR",
                "VERSION:2.0",
                "BEGIN:VEVENT",
                "UID:tam-mon-1",
                "SUMMARY:Chemie BMS",
                "STATUS:CANCELLED",
                "DTSTART;TZID=Europe/Zurich:\(lessonStartICS)",
                "DTEND;TZID=Europe/Zurich:\(lessonEndICS)",
                "END:VEVENT",
                "END:VCALENDAR"
            ].joined(separator: "\r\n")
            return (Self.httpResponse(url: url, status: 200, contentType: "text/calendar"), Data(ics.utf8))
        }
        defer { StubHardeningURLProtocol.handlerBox.set(nil) }

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("BbcHardeningBG_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let cacheStore = LocalCacheStore(directoryURL: tempDir)
        let suite = "ch.bbcag.student.tests.hardeningBG.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let httpClient = Self.makeStubbedHTTPClient()
        let keychain = InMemoryHardeningKeychain()
        let extAuth = ExtranetAuthService(httpClient: httpClient, keychain: keychain)
        let extService = ExtranetService(apiClient: ExtranetAPIClient(httpClient: httpClient, authService: extAuth), authService: extAuth)
        let icsService = ICSFeedService(httpClient: httpClient)
        let tamService = TAMIntranetService(icsFeedService: icsService)
        let sbbService = SBBTransportService(httpClient: httpClient)
        let notifManager = NotificationManager()
        let bgManager = BackgroundRefreshManager(
            cacheStore: cacheStore,
            extranetAuthService: extAuth,
            extranetService: extService,
            icsFeedService: icsService,
            tamIntranetService: tamService,
            sbbTransportService: sbbService,
            notificationManager: notifManager,
            userDefaults: defaults
        )

        let tamOnlyPrefs = DisplayPreferences(
            icsTimetableURL: "",
            tam: TAMPreferences(schoolSlug: "bmz", stundenplanICSURL: "https://intranet.tam.ch/bmz/rest/ics/abc/calendar.ics", isConnected: true),
            schoolWeekdays: [2, 3],
            notifications: NotificationPreferences(
                isEnabled: true,
                notifyNewGrades: false,
                notifyCancelledSchoolLessons: true,
                notifyCancelledTrains: false,
                notifyExtranetApprovals: false,
                notifyMonthlyTimeSubmission: false,
                notifyPersonalReminders: false
            )
        )

        let tamResult = await bgManager.performBackgroundRefresh(
            preferences: tamOnlyPrefs,
            now: upcomingMonday,
            timeZone: tz,
            isLowPowerModeEnabled: false,
            isOffline: false,
            notificationAuthGranted: true,
            deliverNotifications: false
        )
        XCTAssertTrue(tamResult.fetchedTAMICS)
        XCTAssertFalse(tamResult.fetchedICS)
        XCTAssertTrue(tamResult.completedWithoutError)
        XCTAssertEqual(tamResult.scheduledPayloads.map(\.category), [.cancelledSchoolLesson])

        let cooldownResult = await bgManager.performBackgroundRefresh(
            preferences: tamOnlyPrefs,
            now: upcomingMonday.addingTimeInterval(60),
            timeZone: tz,
            isLowPowerModeEnabled: false,
            isOffline: false,
            notificationAuthGranted: true,
            deliverNotifications: false
        )
        XCTAssertEqual(cooldownResult.plan.bailoutReason, .nothingScheduledOrDue)
        XCTAssertFalse(cooldownResult.fetchedTAMICS)

        let cancelledTask = Task {
            await bgManager.performBackgroundRefresh(
                preferences: tamOnlyPrefs,
                now: upcomingMonday.addingTimeInterval(3600),
                timeZone: tz,
                isLowPowerModeEnabled: false,
                isOffline: false,
                notificationAuthGranted: true,
                deliverNotifications: false
            )
        }
        cancelledTask.cancel()
        let cancelledResult = await cancelledTask.value
        XCTAssertTrue(cancelledResult.didCancel)
        XCTAssertFalse(cancelledResult.completedWithoutError)
    }

    // MARK: - GradeCalculations, ICSParser, ICSFeedService, CalendarAggregator, SBB, Timesheet & Cache

    func testGradeCalculationsNonFiniteOverflowAndSchoolCategorization() {
        XCTAssertNil(GradeWeight.parse("NaN"))
        XCTAssertNil(GradeWeight.parse("inf"))
        XCTAssertNil(GradeWeight.parse("infinity"))
        XCTAssertNil(GradeWeight.parse("-1/2"))
        XCTAssertNil(GradeWeight.parse("0/5"))

        XCTAssertEqual(GradeWeight.format(0.5), "0.5")
        XCTAssertEqual(GradeWeight.format(0.1), "0.1")
        XCTAssertEqual(GradeWeight.format(0.25), "0.25")
        XCTAssertEqual(GradeWeight.format(0.4), "0.4")
        XCTAssertEqual(GradeWeight.format(1.0 / 3.0), "1/3")
        XCTAssertEqual(GradeWeight.format(0.15), "3/20")
        XCTAssertEqual(GradeWeight.format(.nan), "1")
        XCTAssertEqual(GradeWeight.format(.infinity), "1")
        XCTAssertFalse(GradeWeight.format(1e30).isEmpty)

        XCTAssertTrue(GradeCalculator.roundToHalfGrade(.nan).isNaN)
        XCTAssertEqual(GradeCalculator.roundToHalfGrade(.infinity), .infinity)
        XCTAssertNil(GradeCalculator.weightedAverage(entries: [(5.0, .nan), (5.0, .infinity)]))
        XCTAssertNil(GradeCalculator.requiredGrade(currentEntries: [(5.0, 1.0)], targetAverage: .nan, nextWeight: 1.0))
        XCTAssertNil(GradeCalculator.requiredGrade(currentEntries: [(5.0, 1.0)], targetAverage: 5.0, nextWeight: 0.0))
        XCTAssertNil(GradeCalculator.requiredGrade(currentEntries: [(5.0, 1.0)], targetAverage: 7.0, nextWeight: 1.0))

        let grades: [ExtranetGrade] = [
            ExtranetGrade(id: "g1", personID: "p", moduleID: "m117", grade: 5.0, weight: 1.0, moduleName: "M117"),
            ExtranetGrade(id: "g2", personID: "p", moduleID: "m187", grade: 5.5, weight: 1.0, moduleName: "M187"),
            ExtranetGrade(id: "g3", personID: "p", moduleID: "math", grade: 4.5, weight: 1.0, moduleName: "Mathematik", institutionName: "BMS · BMZ")
        ]
        let bySubject = BerufsschuleGradeEvaluator.summarizeBySubject(grades: grades)
        XCTAssertEqual(Dictionary(uniqueKeysWithValues: bySubject.map { ($0.subjectName, $0.schoolCategory) }), [
            "M117": .berufsschule,
            "M187": .bbc,
            "Mathematik": .bms
        ])
        let bySchool = BerufsschuleGradeEvaluator.summarizeBySchool(grades: grades, language: .german)
        XCTAssertEqual(bySchool.map(\.category), [.berufsschule, .bbc, .bms])
    }

    func testICSParserBOMBlankUIDUTCAllDayAndICSFeedServiceLatin1() async throws {
        let icsWithBOM = "\u{FEFF}" + [
            "BEGIN:VCALENDAR",
            "VERSION:2.0",
            "BEGIN:VEVENT",
            "UID:   ",
            "SUMMARY:First Event",
            "DTSTART;TZID=UTC:20261123T080000",
            "DTEND;TZID=UTC:20261123T090000",
            "END:VEVENT",
            "BEGIN:VEVENT",
            "UID:",
            "SUMMARY:Second All-Day",
            "DTSTART;VALUE=DATE:20261124",
            "END:VEVENT",
            "END:VCALENDAR"
        ].joined(separator: "\r\n")

        let tz = try XCTUnwrap(TimeZone(identifier: "Europe/Zurich"))
        let start = try Self.zurichDate(year: 2026, month: 11, day: 20, hour: 0, minute: 0)
        let end = try Self.zurichDate(year: 2026, month: 11, day: 30, hour: 0, minute: 0)
        let parsed = ICSParser.parseEvents(from: icsWithBOM, windowStart: start, windowEnd: end)

        XCTAssertEqual(parsed.count, 2)
        XCTAssertNotEqual(parsed[0].id, parsed[1].id)

        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        XCTAssertEqual(utcCal.component(.hour, from: parsed[0].startDate), 8)

        var zurichCal = Calendar(identifier: .gregorian)
        zurichCal.timeZone = tz
        XCTAssertTrue(parsed[1].isAllDay)
        XCTAssertEqual(zurichCal.dateComponents([.day], from: parsed[1].startDate, to: parsed[1].endDate).day, 1)

        // ICSFeedService rejects non-HTTPS URLs and falls back to ISO-8859-1 decoding.
        let httpClient = Self.makeStubbedHTTPClient()
        let feedService = ICSFeedService(httpClient: httpClient)
        do {
            _ = try await feedService.fetchEvents(from: "http://example.com/cal.ics")
            XCTFail("Expected ICSFeedError.invalidHTTPSURL")
        } catch let error as ICSFeedError {
            XCTAssertEqual(error, .invalidHTTPSURL)
        }

        let dayStr = { () -> String in
            let fmt = DateFormatter()
            fmt.locale = Locale(identifier: "en_US_POSIX")
            fmt.timeZone = tz
            fmt.dateFormat = "yyyyMMdd"
            return fmt.string(from: Date().addingTimeInterval(86_400))
        }()
        let latinICS = [
            "BEGIN:VCALENDAR",
            "VERSION:2.0",
            "BEGIN:VEVENT",
            "UID:latin-1",
            "SUMMARY:Prüfung Zürich",
            "DTSTART;VALUE=DATE:\(dayStr)",
            "END:VEVENT",
            "END:VCALENDAR"
        ].joined(separator: "\r\n")
        let latinData = try XCTUnwrap(latinICS.data(using: .isoLatin1))

        StubHardeningURLProtocol.handlerBox.set { request in
            let url = request.url ?? URL(fileURLWithPath: "/")
            return (Self.httpResponse(url: url, status: 200, contentType: "text/calendar"), latinData)
        }
        defer { StubHardeningURLProtocol.handlerBox.set(nil) }

        let fetchedEvents = try await feedService.fetchEvents(from: "https://example.com/latin.ics")
        XCTAssertEqual(fetchedEvents.first?.title, "Prüfung Zürich")
    }

    func testCalendarAggregatorSBBEdgeCasesTimesheetMinutesAndCacheKeySanitization() async throws {
        let now = Date(timeIntervalSince1970: 1_795_400_000)
        let invertedDevice = DeviceCalendarEvent(
            id: "inv-1",
            calendarID: "cal-1",
            calendarTitle: "Kalender",
            title: "Inverted Event",
            location: nil,
            notes: nil,
            startDate: now,
            endDate: now.addingTimeInterval(-600),
            isAllDay: false,
            isOutlookSource: false,
            url: nil
        )
        let dupA = ICSEvent(id: "dup-id", title: "Lektion A", location: nil, notes: nil, startDate: now, endDate: now.addingTimeInterval(3600), isAllDay: false)
        let dupB = ICSEvent(id: "dup-id", title: "Lektion B", location: nil, notes: nil, startDate: now.addingTimeInterval(60), endDate: now.addingTimeInterval(3660), isAllDay: false)

        let unified = CalendarAggregator.buildUnifiedEvents(
            extranet: nil,
            moodle: nil,
            icsEvents: [dupA, dupB],
            includeExtranetSchoolDays: false,
            deviceEvents: [invertedDevice],
            now: now
        )
        XCTAssertEqual(Set(unified.map(\.id)).count, unified.count)
        let clampedDevice = try XCTUnwrap(unified.first { $0.title == "Inverted Event" })
        XCTAssertGreaterThanOrEqual(clampedDevice.endDate, clampedDevice.startDate)

        // SBB malformed targetHHmm and empty stations guard.
        let sampleConn = SBBConnection(
            from: SBBCheckpoint(station: SBBStation(id: "1", name: "Bern"), departureTimestamp: 1_795_413_000),
            to: SBBCheckpoint(station: SBBStation(id: "2", name: "Zürich HB"), arrivalTimestamp: 1_795_416_000),
            products: ["IC 8"]
        )
        XCTAssertEqual(SBBTransportService.filterArrivingBy(connections: [sampleConn], targetHHmm: "99:99").count, 1)
        XCTAssertEqual(SBBTransportService.filterDepartingFrom(connections: [sampleConn], targetHHmm: "invalid").count, 1)

        let sbbService = SBBTransportService(httpClient: Self.makeStubbedHTTPClient())
        let emptyStationResults = try await sbbService.fetchConnections(from: "   ", to: "Zürich HB")
        XCTAssertTrue(emptyStationResults.isEmpty)

        // TimesheetRecord timezone suffix & bounds.
        XCTAssertEqual(TimesheetRecord.minutesOfDay(from: "08:30+01:00"), 510)
        XCTAssertEqual(TimesheetRecord.minutesOfDay(from: "24:00"), 1440)
        XCTAssertNil(TimesheetRecord.minutesOfDay(from: "24:01"))
        XCTAssertNil(TimesheetRecord.minutesOfDay(from: "25:00"))
        XCTAssertNil(TimesheetRecord.minutesOfDay(from: "12:60"))

        // Non-finite WorkingHoursSummary formatting.
        XCTAssertEqual(WorkingHoursSummary.formatSeconds(.nan), "0h 00m")
        XCTAssertEqual(WorkingHoursSummary.formatSeconds(.infinity), "0h 00m")
        XCTAssertEqual(WorkingHoursSummary.formatDays(fromSeconds: .nan, language: .german), "0 Tage")

        // LocalCacheStore safe sanitization for empty / dot traversal keys.
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("BbcHardeningCache_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let cacheStore = LocalCacheStore(directoryURL: tempDir)
        try cacheStore.save(["ok"], key: "..", syncedAt: now)
        XCTAssertEqual(cacheStore.load([String].self, for: "..")?.payload, ["ok"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: tempDir.appendingPathComponent("cache.json").path))
    }

    // MARK: - AppStore Sheet Handoff & Lifecycle State Transitions

    @MainActor
    func testAppStoreSheetHandoffOnboardingManualEntriesAndReset() async throws {
        let savedPrefsData = UserDefaults.standard.data(forKey: AppCacheKey.preferencesDefaultsKey)
        defer {
            if let savedPrefsData {
                UserDefaults.standard.set(savedPrefsData, forKey: AppCacheKey.preferencesDefaultsKey)
            } else {
                UserDefaults.standard.removeObject(forKey: AppCacheKey.preferencesDefaultsKey)
            }
        }
        UserDefaults.standard.removeObject(forKey: AppCacheKey.preferencesDefaultsKey)

        StubHardeningURLProtocol.handlerBox.set { request in
            let url = request.url ?? URL(fileURLWithPath: "/")
            return (Self.httpResponse(url: url, status: 503), Data())
        }
        defer { StubHardeningURLProtocol.handlerBox.set(nil) }

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("BbcHardeningAppStore_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let container = AppContainer(
            keychain: InMemoryHardeningKeychain(),
            cacheStore: LocalCacheStore(directoryURL: tempDir),
            httpClient: Self.makeStubbedHTTPClient(),
            tamWebSessionIDs: []
        )
        let store = AppStore(container: container)

        // 1. Settings -> Connection sheet deferred handoff avoids same-tick presentation collision.
        store.openSettings(tab: .connections)
        XCTAssertTrue(store.isShowingSettingsSheet)
        XCTAssertEqual(store.selectedSettingsTab, .connections)
        XCTAssertNil(store.pendingPostSettingsAction)

        store.requestConnectionSheetFromSettings()
        XCTAssertEqual(store.pendingPostSettingsAction, .openConnectionSheet)
        XCTAssertFalse(store.isShowingSettingsSheet)
        XCTAssertFalse(store.isShowingConnectionSheet)

        store.consumePendingSheetAfterSettingsDismiss()
        XCTAssertNil(store.pendingPostSettingsAction)
        XCTAssertTrue(store.isShowingConnectionSheet)
        store.isShowingConnectionSheet = false

        // 2. Settings -> Extranet sign-in deferred handoff + dismissal recovery from `.connecting`.
        store.openSettings(tab: .connections)
        store.requestExtranetSignInFromSettings()
        XCTAssertEqual(store.pendingPostSettingsAction, .beginExtranetSignIn)
        XCTAssertFalse(store.isShowingSettingsSheet)
        XCTAssertEqual(store.extranetConnection, .disconnected)

        store.consumePendingSheetAfterSettingsDismiss()
        XCTAssertNil(store.pendingPostSettingsAction)
        XCTAssertEqual(store.extranetConnection, .connecting)

        await waitUntilMainActor { store.activeExtranetAuthRequest != nil }
        XCTAssertNotNil(store.activeExtranetAuthRequest)

        store.activeExtranetAuthRequest = nil
        store.handleExtranetOAuthSheetDismissed()
        await waitUntilMainActor { store.extranetConnection == .disconnected }
        XCTAssertEqual(store.extranetConnection, .disconnected)

        store.beginExtranetSignIn()
        XCTAssertEqual(store.extranetConnection, .connecting)
        store.cancelExtranetSignIn()
        await waitUntilMainActor { store.extranetConnection == .disconnected }
        XCTAssertEqual(store.extranetConnection, .disconnected)

        // 3. Settings -> Reset action queuing.
        store.openSettings(tab: .general)
        store.requestResetAllLocalDataFromSettings()
        XCTAssertEqual(store.pendingPostSettingsAction, .resetAllLocalData)
        XCTAssertFalse(store.isShowingSettingsSheet)
        store.pendingPostSettingsAction = nil

        // 4. Onboarding completion, manual grade / reminder operations, Moodle logout, and full reset.
        store.completeOnboarding()
        XCTAssertTrue(store.preferences.hasCompletedOnboarding)
        XCTAssertFalse(store.isShowingOnboarding)

        store.selectedTab = .grades
        store.addManualGrade(school: .bbc, subject: "  M187  ", title: "LB1", grade: 5.5, weightDisplay: "invalid")
        XCTAssertEqual(store.preferences.manualGrades.count, 1)
        XCTAssertEqual(store.preferences.manualGrades.first?.subject, "M187")
        XCTAssertEqual(store.preferences.manualGrades.first?.weightDisplay, "1")

        let manualID = try XCTUnwrap(store.preferences.manualGrades.first?.id)
        store.deleteManualGrade(id: "manual-\(manualID)")
        XCTAssertTrue(store.preferences.manualGrades.isEmpty)

        let laterDate = Date().addingTimeInterval(7200)
        let earlierDate = Date().addingTimeInterval(3600)
        store.addReminder(title: "Later", dueDate: laterDate, subject: "BMS", notify: true)
        store.addReminder(title: "Earlier", dueDate: earlierDate, subject: nil, notify: false)
        XCTAssertEqual(store.preferences.reminders.map(\.title), ["Earlier", "Later"])
        let firstReminderID = try XCTUnwrap(store.preferences.reminders.first?.id)
        store.toggleReminderCompletion(id: firstReminderID)
        XCTAssertEqual(store.preferences.reminders.first?.isCompleted, true)
        store.deleteReminder(id: firstReminderID)
        XCTAssertEqual(store.preferences.reminders.count, 1)

        container.moodleAuthService.saveSession(
            MoodleSession(token: "ws-1", privateToken: nil, userID: 9, username: "lea", fullName: "Lea", siteName: "Moodle")
        )
        store.moodleConnection = .connected(accountLabel: "Lea")
        store.logoutMoodle()
        XCTAssertEqual(store.moodleConnection, .disconnected)
        XCTAssertNil(store.moodleSnapshot)
        XCTAssertNil(container.moodleAuthService.currentSession())

        await store.resetAllLocalData()
        XCTAssertEqual(store.selectedTab, .dashboard)
        XCTAssertNil(store.pendingPostSettingsAction)
        XCTAssertEqual(store.extranetConnection, .disconnected)
        XCTAssertEqual(store.moodleConnection, .disconnected)
        XCTAssertTrue(store.preferences.manualGrades.isEmpty)
        XCTAssertTrue(store.preferences.reminders.isEmpty)
        XCTAssertFalse(store.preferences.hasCompletedOnboarding)
        XCTAssertTrue(store.isShowingOnboarding)
    }

    // MARK: - Helpers

    @MainActor
    private func waitUntilMainActor(timeoutSeconds: TimeInterval = 1.0, condition: @MainActor () -> Bool) async {
        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while !condition() && Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
    }

    private static func makeStubbedHTTPClient() -> HTTPClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubHardeningURLProtocol.self]
        return HTTPClient(session: URLSession(configuration: config))
    }

    private static func httpResponse(url: URL, status: Int, contentType: String = "application/json") -> HTTPURLResponse {
        HTTPURLResponse(
            url: url,
            statusCode: status,
            httpVersion: nil,
            headerFields: ["Content-Type": contentType]
        ) ?? HTTPURLResponse()
    }

    private static func makeExtranetJWT(personID: String) -> String {
        let header = PKCEPair.base64URLEncode(Data(#"{"alg":"RS256"}"#.utf8))
        let payload = PKCEPair.base64URLEncode(Data("{\"extra_person\":\"\(personID)\"}".utf8))
        return "\(header).\(payload).sig"
    }

    private static func zurichDate(year: Int, month: Int, day: Int, hour: Int, minute: Int) throws -> Date {
        let tz = try XCTUnwrap(TimeZone(identifier: "Europe/Zurich"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = tz
        return try XCTUnwrap(calendar.date(from: DateComponents(
            year: year,
            month: month,
            day: day,
            hour: hour,
            minute: minute
        )))
    }

    private static func nextMondayDate(from date: Date, hour: Int, minute: Int, timeZone: TimeZone) throws -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        var candidate = calendar.startOfDay(for: date)
        for offset in 1...7 {
            let day = try XCTUnwrap(calendar.date(byAdding: .day, value: offset, to: candidate))
            if calendar.component(.weekday, from: day) == 2 {
                candidate = day
                break
            }
        }
        return try XCTUnwrap(calendar.date(bySettingHour: hour, minute: minute, second: 0, of: candidate))
    }
}

private final class InMemoryHardeningKeychain: KeychainStoring, @unchecked Sendable {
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

private final class HardeningLockedRecorder<Element: Sendable>: @unchecked Sendable {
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

private final class HardeningStubHandlerBox: @unchecked Sendable {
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

private final class StubHardeningURLProtocol: URLProtocol {
    static let handlerBox = HardeningStubHandlerBox()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    static func bodyString(for request: URLRequest) -> String {
        if let body = request.httpBody, let text = String(data: body, encoding: .utf8) {
            return text
        }
        guard let stream = request.httpBodyStream else { return "" }
        stream.open()
        defer { stream.close() }
        var collected = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count > 0 {
                collected.append(buffer, count: count)
            } else {
                break
            }
        }
        return String(data: collected, encoding: .utf8) ?? ""
    }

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
