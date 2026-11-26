import Foundation
import UserNotifications
import XCTest
@testable import BbcStudent

final class BackgroundRefreshTests: XCTestCase {
    func testPolicyBailsOutInLowPowerModeAndOffline() throws {
        let now = try zurichDate(year: 2026, month: 11, day: 23, hour: 7, minute: 10)
        let prefs = configuredPreferences()

        let lowPowerPlan = BackgroundRefreshPolicy.evaluate(
            context: BackgroundRefreshContext(
                now: now,
                timeZone: zurichTimeZone(),
                isLowPowerModeEnabled: true,
                isOffline: true,
                notificationAuthGranted: false,
                hasExtranetToken: true,
                preferences: prefs
            )
        )
        XCTAssertEqual(lowPowerPlan.bailoutReason, .lowPowerMode)
        XCTAssertFalse(lowPowerPlan.shouldRun)
        XCTAssertFalse(lowPowerPlan.fetchExtranetGrades)
        XCTAssertFalse(lowPowerPlan.fetchExtranetApprovals)
        XCTAssertFalse(lowPowerPlan.fetchExtranet)
        XCTAssertFalse(lowPowerPlan.fetchLessonICS)
        XCTAssertFalse(lowPowerPlan.fetchSBBCommute)
        XCTAssertNil(lowPowerPlan.sbbCommutePeriod)

        let offlinePlan = BackgroundRefreshPolicy.evaluate(
            context: BackgroundRefreshContext(
                now: now,
                timeZone: zurichTimeZone(),
                isLowPowerModeEnabled: false,
                isOffline: true,
                notificationAuthGranted: true,
                hasExtranetToken: true,
                preferences: prefs
            )
        )
        XCTAssertEqual(offlinePlan.bailoutReason, .offline)
        XCTAssertFalse(offlinePlan.shouldRun)
        XCTAssertFalse(offlinePlan.fetchExtranetGrades)
        XCTAssertFalse(offlinePlan.fetchExtranetApprovals)
        XCTAssertFalse(offlinePlan.fetchExtranet)
        XCTAssertFalse(offlinePlan.fetchLessonICS)
        XCTAssertFalse(offlinePlan.fetchSBBCommute)

        var disabledPrefs = prefs
        disabledPrefs.notifications.isEnabled = false
        let disabledPlan = BackgroundRefreshPolicy.evaluate(
            context: BackgroundRefreshContext(
                now: now,
                timeZone: zurichTimeZone(),
                isLowPowerModeEnabled: false,
                isOffline: false,
                notificationAuthGranted: true,
                hasExtranetToken: true,
                preferences: disabledPrefs
            )
        )
        XCTAssertEqual(disabledPlan.bailoutReason, .notificationsDisabled)
        XCTAssertFalse(disabledPlan.shouldRun)
        XCTAssertFalse(disabledPlan.fetchExtranet)
        XCTAssertFalse(disabledPlan.fetchLessonICS)
        XCTAssertFalse(disabledPlan.fetchSBBCommute)

        let deniedPlan = BackgroundRefreshPolicy.evaluate(
            context: BackgroundRefreshContext(
                now: now,
                timeZone: zurichTimeZone(),
                isLowPowerModeEnabled: false,
                isOffline: false,
                notificationAuthGranted: false,
                hasExtranetToken: true,
                preferences: prefs
            )
        )
        XCTAssertEqual(deniedPlan.bailoutReason, .notificationPermissionDenied)
        XCTAssertFalse(deniedPlan.shouldRun)
        XCTAssertFalse(deniedPlan.fetchExtranet)
        XCTAssertFalse(deniedPlan.fetchLessonICS)
        XCTAssertFalse(deniedPlan.fetchSBBCommute)
    }

    func testPolicySelectiveExtranetGatingAndCooldowns() throws {
        let now = try zurichDate(year: 2026, month: 11, day: 23, hour: 12, minute: 0)
        var prefs = configuredPreferences(
            notifications: NotificationPreferences(
                isEnabled: true,
                notifyNewGrades: true,
                notifyCancelledSchoolLessons: false,
                notifyCancelledTrains: false,
                notifyExtranetApprovals: false,
                notifyMonthlyTimeSubmission: false,
                notifyPersonalReminders: false
            )
        )

        let gradesOnlyPlan = BackgroundRefreshPolicy.evaluate(
            context: BackgroundRefreshContext(
                now: now,
                timeZone: zurichTimeZone(),
                isLowPowerModeEnabled: false,
                isOffline: false,
                notificationAuthGranted: true,
                hasExtranetToken: true,
                preferences: prefs
            )
        )
        XCTAssertNil(gradesOnlyPlan.bailoutReason)
        XCTAssertTrue(gradesOnlyPlan.shouldRun)
        XCTAssertTrue(gradesOnlyPlan.fetchExtranetGrades)
        XCTAssertFalse(gradesOnlyPlan.fetchExtranetApprovals)
        XCTAssertTrue(gradesOnlyPlan.fetchExtranet)
        XCTAssertFalse(gradesOnlyPlan.fetchLessonICS)
        XCTAssertFalse(gradesOnlyPlan.fetchSBBCommute)

        prefs.notifications.notifyNewGrades = false
        prefs.notifications.notifyExtranetApprovals = true
        let approvalsOnlyPlan = BackgroundRefreshPolicy.evaluate(
            context: BackgroundRefreshContext(
                now: now,
                timeZone: zurichTimeZone(),
                isLowPowerModeEnabled: false,
                isOffline: false,
                notificationAuthGranted: true,
                hasExtranetToken: true,
                preferences: prefs
            )
        )
        XCTAssertNil(approvalsOnlyPlan.bailoutReason)
        XCTAssertTrue(approvalsOnlyPlan.shouldRun)
        XCTAssertFalse(approvalsOnlyPlan.fetchExtranetGrades)
        XCTAssertTrue(approvalsOnlyPlan.fetchExtranetApprovals)
        XCTAssertTrue(approvalsOnlyPlan.fetchExtranet)

        prefs.notifications.notifyNewGrades = true
        prefs.notifications.notifyExtranetApprovals = true
        let noTokenPlan = BackgroundRefreshPolicy.evaluate(
            context: BackgroundRefreshContext(
                now: now,
                timeZone: zurichTimeZone(),
                isLowPowerModeEnabled: false,
                isOffline: false,
                notificationAuthGranted: true,
                hasExtranetToken: false,
                preferences: prefs
            )
        )
        XCTAssertFalse(noTokenPlan.fetchExtranetGrades)
        XCTAssertFalse(noTokenPlan.fetchExtranetApprovals)
        XCTAssertFalse(noTokenPlan.fetchExtranet)
        XCTAssertFalse(noTokenPlan.shouldRun)
        XCTAssertEqual(noTokenPlan.bailoutReason, .nothingScheduledOrDue)

        let withinCooldown = now.addingTimeInterval(-(BackgroundRefreshPolicy.extranetMinimumInterval - 60))
        let suppressedPlan = BackgroundRefreshPolicy.evaluate(
            context: BackgroundRefreshContext(
                now: now,
                timeZone: zurichTimeZone(),
                isLowPowerModeEnabled: false,
                isOffline: false,
                notificationAuthGranted: true,
                hasExtranetToken: true,
                preferences: prefs,
                lastExtranetCheckAt: withinCooldown
            )
        )
        XCTAssertFalse(suppressedPlan.fetchExtranetGrades)
        XCTAssertFalse(suppressedPlan.fetchExtranetApprovals)
        XCTAssertFalse(suppressedPlan.fetchExtranet)
        XCTAssertEqual(suppressedPlan.bailoutReason, .nothingScheduledOrDue)

        let afterCooldown = now.addingTimeInterval(-(46 * 60))
        let dueAgainPlan = BackgroundRefreshPolicy.evaluate(
            context: BackgroundRefreshContext(
                now: now,
                timeZone: zurichTimeZone(),
                isLowPowerModeEnabled: false,
                isOffline: false,
                notificationAuthGranted: true,
                hasExtranetToken: true,
                preferences: prefs,
                lastExtranetCheckAt: afterCooldown
            )
        )
        XCTAssertNil(dueAgainPlan.bailoutReason)
        XCTAssertTrue(dueAgainPlan.fetchExtranetGrades)
        XCTAssertTrue(dueAgainPlan.fetchExtranetApprovals)
        XCTAssertTrue(dueAgainPlan.fetchExtranet)
    }

    func testPolicySchoolLessonICSGating() throws {
        let tz = zurichTimeZone()
        let monday0800 = try zurichDate(year: 2026, month: 11, day: 23, hour: 8, minute: 0)
        let tuesday1400 = try zurichDate(year: 2026, month: 11, day: 24, hour: 14, minute: 0)
        let monday2130 = try zurichDate(year: 2026, month: 11, day: 23, hour: 21, minute: 30)
        let wednesday1000 = try zurichDate(year: 2026, month: 11, day: 25, hour: 10, minute: 0)
        let saturday1000 = try zurichDate(year: 2026, month: 11, day: 28, hour: 10, minute: 0)

        let lessonNotifications = NotificationPreferences(
            isEnabled: true,
            notifyNewGrades: false,
            notifyCancelledSchoolLessons: true,
            notifyCancelledTrains: false,
            notifyExtranetApprovals: false,
            notifyMonthlyTimeSubmission: false,
            notifyPersonalReminders: false
        )

        let icsPrefs = DisplayPreferences(
            icsTimetableURL: "https://school.example.ch/timetable.ics",
            tam: TAMPreferences(schoolSlug: "bmz", stundenplanICSURL: "", isConnected: false),
            schoolWeekdays: [2, 3],
            notifications: lessonNotifications
        )
        let tamPrefs = DisplayPreferences(
            icsTimetableURL: "",
            tam: TAMPreferences(schoolSlug: "bmz", stundenplanICSURL: "https://intranet.tam.ch/bmz/rest/ics/token/calendar.ics", isConnected: true),
            schoolWeekdays: [2, 3],
            notifications: lessonNotifications
        )

        let mondayPlan = BackgroundRefreshPolicy.evaluate(
            context: BackgroundRefreshContext(
                now: monday0800,
                timeZone: tz,
                isLowPowerModeEnabled: false,
                isOffline: false,
                notificationAuthGranted: true,
                hasExtranetToken: false,
                preferences: icsPrefs
            )
        )
        XCTAssertTrue(mondayPlan.fetchLessonICS)
        XCTAssertTrue(mondayPlan.shouldRun)

        let tuesdayTAMPlan = BackgroundRefreshPolicy.evaluate(
            context: BackgroundRefreshContext(
                now: tuesday1400,
                timeZone: tz,
                isLowPowerModeEnabled: false,
                isOffline: false,
                notificationAuthGranted: true,
                hasExtranetToken: false,
                preferences: tamPrefs
            )
        )
        XCTAssertTrue(tuesdayTAMPlan.fetchLessonICS)
        XCTAssertTrue(tuesdayTAMPlan.shouldRun)

        let mondayNightPlan = BackgroundRefreshPolicy.evaluate(
            context: BackgroundRefreshContext(
                now: monday2130,
                timeZone: tz,
                isLowPowerModeEnabled: false,
                isOffline: false,
                notificationAuthGranted: true,
                hasExtranetToken: false,
                preferences: icsPrefs
            )
        )
        XCTAssertFalse(mondayNightPlan.fetchLessonICS)
        XCTAssertEqual(mondayNightPlan.bailoutReason, .nothingScheduledOrDue)

        let wednesdayDefaultPlan = BackgroundRefreshPolicy.evaluate(
            context: BackgroundRefreshContext(
                now: wednesday1000,
                timeZone: tz,
                isLowPowerModeEnabled: false,
                isOffline: false,
                notificationAuthGranted: true,
                hasExtranetToken: false,
                preferences: icsPrefs
            )
        )
        XCTAssertFalse(wednesdayDefaultPlan.fetchLessonICS)

        let saturdayPlan = BackgroundRefreshPolicy.evaluate(
            context: BackgroundRefreshContext(
                now: saturday1000,
                timeZone: tz,
                isLowPowerModeEnabled: false,
                isOffline: false,
                notificationAuthGranted: true,
                hasExtranetToken: false,
                preferences: icsPrefs
            )
        )
        XCTAssertFalse(saturdayPlan.fetchLessonICS)

        var customWeekdayPrefs = icsPrefs
        customWeekdayPrefs.schoolWeekdays = [4]
        let wednesdayCustomPlan = BackgroundRefreshPolicy.evaluate(
            context: BackgroundRefreshContext(
                now: wednesday1000,
                timeZone: tz,
                isLowPowerModeEnabled: false,
                isOffline: false,
                notificationAuthGranted: true,
                hasExtranetToken: false,
                preferences: customWeekdayPrefs
            )
        )
        XCTAssertTrue(wednesdayCustomPlan.fetchLessonICS)

        let recentLessonCheck = monday0800.addingTimeInterval(-(BackgroundRefreshPolicy.lessonsMinimumInterval - 60))
        let cooldownPlan = BackgroundRefreshPolicy.evaluate(
            context: BackgroundRefreshContext(
                now: monday0800,
                timeZone: tz,
                isLowPowerModeEnabled: false,
                isOffline: false,
                notificationAuthGranted: true,
                hasExtranetToken: false,
                preferences: icsPrefs,
                lastLessonsCheckAt: recentLessonCheck
            )
        )
        XCTAssertFalse(cooldownPlan.fetchLessonICS)
        XCTAssertEqual(cooldownPlan.bailoutReason, .nothingScheduledOrDue)

        let expiredLessonCheck = monday0800.addingTimeInterval(-(31 * 60))
        let dueAgainLessonPlan = BackgroundRefreshPolicy.evaluate(
            context: BackgroundRefreshContext(
                now: monday0800,
                timeZone: tz,
                isLowPowerModeEnabled: false,
                isOffline: false,
                notificationAuthGranted: true,
                hasExtranetToken: false,
                preferences: icsPrefs,
                lastLessonsCheckAt: expiredLessonCheck
            )
        )
        XCTAssertTrue(dueAgainLessonPlan.fetchLessonICS)
        XCTAssertTrue(dueAgainLessonPlan.shouldRun)
    }

    func testPolicySBBCommuteWindowGatingAndDirection() throws {
        let tz = zurichTimeZone()
        let monday0645 = try zurichDate(year: 2026, month: 11, day: 23, hour: 6, minute: 45)
        let monday0715 = try zurichDate(year: 2026, month: 11, day: 23, hour: 7, minute: 15)
        let monday1630 = try zurichDate(year: 2026, month: 11, day: 23, hour: 16, minute: 30)
        let monday1720 = try zurichDate(year: 2026, month: 11, day: 23, hour: 17, minute: 20)
        let monday1230 = try zurichDate(year: 2026, month: 11, day: 23, hour: 12, minute: 30)
        let monday2310 = try zurichDate(year: 2026, month: 11, day: 23, hour: 23, minute: 10)
        let saturday0715 = try zurichDate(year: 2026, month: 11, day: 28, hour: 7, minute: 15)

        let trainNotifications = NotificationPreferences(
            isEnabled: true,
            notifyNewGrades: false,
            notifyCancelledSchoolLessons: false,
            notifyCancelledTrains: true,
            notifyExtranetApprovals: false,
            notifyMonthlyTimeSubmission: false,
            notifyPersonalReminders: false
        )

        let prefs = configuredPreferences(notifications: trainNotifications)

        for morningDate in [monday0645, monday0715] {
            let plan = BackgroundRefreshPolicy.evaluate(
                context: BackgroundRefreshContext(
                    now: morningDate,
                    timeZone: tz,
                    isLowPowerModeEnabled: false,
                    isOffline: false,
                    notificationAuthGranted: true,
                    hasExtranetToken: false,
                    preferences: prefs
                )
            )
            XCTAssertTrue(plan.fetchSBBCommute)
            XCTAssertEqual(plan.sbbCommutePeriod, .morning)
        }

        for eveningDate in [monday1630, monday1720] {
            let plan = BackgroundRefreshPolicy.evaluate(
                context: BackgroundRefreshContext(
                    now: eveningDate,
                    timeZone: tz,
                    isLowPowerModeEnabled: false,
                    isOffline: false,
                    notificationAuthGranted: true,
                    hasExtranetToken: false,
                    preferences: prefs
                )
            )
            XCTAssertTrue(plan.fetchSBBCommute)
            XCTAssertEqual(plan.sbbCommutePeriod, .evening)
        }

        for outsideDate in [monday1230, monday2310, saturday0715] {
            let plan = BackgroundRefreshPolicy.evaluate(
                context: BackgroundRefreshContext(
                    now: outsideDate,
                    timeZone: tz,
                    isLowPowerModeEnabled: false,
                    isOffline: false,
                    notificationAuthGranted: true,
                    hasExtranetToken: false,
                    preferences: prefs
                )
            )
            XCTAssertFalse(plan.fetchSBBCommute)
            XCTAssertNil(plan.sbbCommutePeriod)
        }

        var manualPrefs = prefs
        manualPrefs.commute.mode = .manual
        let manualPlan = BackgroundRefreshPolicy.evaluate(
            context: BackgroundRefreshContext(
                now: monday0715,
                timeZone: tz,
                isLowPowerModeEnabled: false,
                isOffline: false,
                notificationAuthGranted: true,
                hasExtranetToken: false,
                preferences: manualPrefs
            )
        )
        XCTAssertFalse(manualPlan.fetchSBBCommute)
        XCTAssertNil(manualPlan.sbbCommutePeriod)

        var emptyStationsPrefs = prefs
        emptyStationsPrefs.commute.homeStation = ""
        let emptyStationsPlan = BackgroundRefreshPolicy.evaluate(
            context: BackgroundRefreshContext(
                now: monday0715,
                timeZone: tz,
                isLowPowerModeEnabled: false,
                isOffline: false,
                notificationAuthGranted: true,
                hasExtranetToken: false,
                preferences: emptyStationsPrefs
            )
        )
        XCTAssertFalse(emptyStationsPlan.fetchSBBCommute)
        XCTAssertNil(emptyStationsPlan.sbbCommutePeriod)

        let recentSBBCheck = monday0715.addingTimeInterval(-(BackgroundRefreshPolicy.sbbMinimumInterval - 60))
        let cooldownPlan = BackgroundRefreshPolicy.evaluate(
            context: BackgroundRefreshContext(
                now: monday0715,
                timeZone: tz,
                isLowPowerModeEnabled: false,
                isOffline: false,
                notificationAuthGranted: true,
                hasExtranetToken: false,
                preferences: prefs,
                lastSBBCheckAt: recentSBBCheck
            )
        )
        XCTAssertFalse(cooldownPlan.fetchSBBCommute)
        XCTAssertNil(cooldownPlan.sbbCommutePeriod)
        XCTAssertEqual(cooldownPlan.bailoutReason, .nothingScheduledOrDue)

        let expiredSBBCheck = monday0715.addingTimeInterval(-(16 * 60))
        let dueAgainSBBPlan = BackgroundRefreshPolicy.evaluate(
            context: BackgroundRefreshContext(
                now: monday0715,
                timeZone: tz,
                isLowPowerModeEnabled: false,
                isOffline: false,
                notificationAuthGranted: true,
                hasExtranetToken: false,
                preferences: prefs,
                lastSBBCheckAt: expiredSBBCheck
            )
        )
        XCTAssertTrue(dueAgainSBBPlan.fetchSBBCommute)
        XCTAssertEqual(dueAgainSBBPlan.sbbCommutePeriod, .morning)
    }

    func testSmartScheduleEarliestBeginDate() throws {
        let tz = zurichTimeZone()
        let monday0710 = try zurichDate(year: 2026, month: 11, day: 23, hour: 7, minute: 10)
        let monday1030 = try zurichDate(year: 2026, month: 11, day: 23, hour: 10, minute: 30)
        let wednesday1230 = try zurichDate(year: 2026, month: 11, day: 25, hour: 12, minute: 30)
        let monday2315 = try zurichDate(year: 2026, month: 11, day: 23, hour: 23, minute: 15)
        let tuesday0230 = try zurichDate(year: 2026, month: 11, day: 24, hour: 2, minute: 30)
        let tuesday0600 = try zurichDate(year: 2026, month: 11, day: 24, hour: 6, minute: 0)

        var allDisabledPrefs = configuredPreferences()
        allDisabledPrefs.notifications = NotificationPreferences(
            isEnabled: true,
            notifyNewGrades: false,
            notifyCancelledSchoolLessons: false,
            notifyCancelledTrains: false,
            notifyExtranetApprovals: false,
            notifyMonthlyTimeSubmission: true,
            notifyPersonalReminders: true
        )
        XCTAssertNil(BackgroundRefreshPolicy.nextEarliestBeginDate(from: monday0710, preferences: allDisabledPrefs, timeZone: tz))

        var masterOffPrefs = configuredPreferences()
        masterOffPrefs.notifications.isEnabled = false
        XCTAssertNil(BackgroundRefreshPolicy.nextEarliestBeginDate(from: monday0710, preferences: masterOffPrefs, timeZone: tz))

        let prefs = configuredPreferences()
        let fromNight = try XCTUnwrap(
            BackgroundRefreshPolicy.nextEarliestBeginDate(from: monday2315, preferences: prefs, timeZone: tz)
        )
        XCTAssertEqual(fromNight, tuesday0600)

        let fromEarlyMorning = try XCTUnwrap(
            BackgroundRefreshPolicy.nextEarliestBeginDate(from: tuesday0230, preferences: prefs, timeZone: tz)
        )
        XCTAssertEqual(fromEarlyMorning, tuesday0600)

        let commuteNext = try XCTUnwrap(
            BackgroundRefreshPolicy.nextEarliestBeginDate(from: monday0710, preferences: prefs, timeZone: tz)
        )
        XCTAssertEqual(commuteNext.timeIntervalSince(monday0710), 15 * 60, accuracy: 0.5)

        let lessonNext = try XCTUnwrap(
            BackgroundRefreshPolicy.nextEarliestBeginDate(from: monday1030, preferences: prefs, timeZone: tz)
        )
        XCTAssertEqual(lessonNext.timeIntervalSince(monday1030), 30 * 60, accuracy: 0.5)

        let daytimeNext = try XCTUnwrap(
            BackgroundRefreshPolicy.nextEarliestBeginDate(from: wednesday1230, preferences: prefs, timeZone: tz)
        )
        XCTAssertEqual(daytimeNext.timeIntervalSince(wednesday1230), 60 * 60, accuracy: 0.5)
    }

    func testNotificationManagerForegroundDelegateAndOptions() {
        let manager = NotificationManager()
        XCTAssertTrue((manager as AnyObject) is UNUserNotificationCenterDelegate)

        let options = NotificationManager.foregroundBannerOptions
        XCTAssertTrue(options.contains(.banner))
        XCTAssertTrue(options.contains(.list))
        XCTAssertTrue(options.contains(.sound))
        XCTAssertTrue(options.contains(.badge))
        XCTAssertEqual(options, [.banner, .list, .sound, .badge])
    }

    func testEndToEndBackgroundRefreshSelectiveEndpointsAndNoWeatherOrMoodle() async throws {
        let tz = zurichTimeZone()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = tz

        // Pick an upcoming Monday relative to Date() so ICSParser's [-14d, +90d] window always retains the event.
        let mondayMorning = try nextMondayMorning(from: Date(), hour: 7, minute: 10, timeZone: tz)
        let lessonStart = try XCTUnwrap(calendar.date(bySettingHour: 8, minute: 15, second: 0, of: mondayMorning))
        let lessonEnd = try XCTUnwrap(calendar.date(bySettingHour: 9, minute: 45, second: 0, of: mondayMorning))
        let trainDep = try XCTUnwrap(calendar.date(bySettingHour: 7, minute: 12, second: 0, of: mondayMorning))
        let trainArr = try XCTUnwrap(calendar.date(bySettingHour: 7, minute: 29, second: 0, of: mondayMorning))
        let depTS = Int(trainDep.timeIntervalSince1970)
        let arrTS = Int(trainArr.timeIntervalSince1970)

        let icsDateFormatter = DateFormatter()
        icsDateFormatter.locale = Locale(identifier: "en_US_POSIX")
        icsDateFormatter.timeZone = tz
        icsDateFormatter.dateFormat = "yyyyMMdd'T'HHmmss"
        let dtStartICS = icsDateFormatter.string(from: lessonStart)
        let dtEndICS = icsDateFormatter.string(from: lessonEnd)

        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime]
        isoFormatter.timeZone = tz
        let depISO = isoFormatter.string(from: trainDep)
        let arrISO = isoFormatter.string(from: trainArr)

        let recordedRequests = BackgroundLockedRecorder<URL>()
        StubBackgroundURLProtocol.handlerBox.set { request in
            let url = request.url!
            recordedRequests.append(url)
            let path = url.path

            if path.hasSuffix("/api/gradebook/v1/gradebook") {
                let json = """
                [{"id":"gb-1","personId":"4298","name":"BMZ Berufsmaturitätsschule"}]
                """
                return (Self.httpOK(url: url, contentType: "application/json"), Data(json.utf8))
            }
            if path.hasSuffix("/api/gradebook/v1/grade") {
                let json = """
                [
                  {"id":"g-old","personId":"4298","moduleId":"m1","gradeBookId":"gb-1","grade":5.0},
                  {"id":"g-new","personId":"4298","moduleId":"m2","gradeBookId":"gb-1","grade":5.5}
                ]
                """
                return (Self.httpOK(url: url, contentType: "application/json"), Data(json.utf8))
            }
            if path.hasSuffix("/api/gradebook/v1/module") {
                let json = """
                [{"id":"m1","name":"Mathematik"},{"id":"m2","name":"M187"}]
                """
                return (Self.httpOK(url: url, contentType: "application/json"), Data(json.utf8))
            }
            if path.hasSuffix("/api/timesheet/v1/completion") {
                let json = """
                [{"id":"comp-1","affectingDate":"2026-10-01","state":"released"}]
                """
                return (Self.httpOK(url: url, contentType: "application/json"), Data(json.utf8))
            }
            if path.hasSuffix("/api/person/v1/notification") {
                let json = """
                [{"id":"n-1","title":"Notenauszug freigegeben","message":"Dein Notenabzug steht bereit.","seen":false}]
                """
                return (Self.httpOK(url: url, contentType: "application/json"), Data(json.utf8))
            }
            if url.absoluteString.contains("timetable.ics") {
                let ics = [
                    "BEGIN:VCALENDAR",
                    "VERSION:2.0",
                    "BEGIN:VEVENT",
                    "UID:mon-lesson-1",
                    "SUMMARY:Mathematik BMS",
                    "LOCATION:B201",
                    "STATUS:CANCELLED",
                    "DTSTART;TZID=Europe/Zurich:\(dtStartICS)",
                    "DTEND;TZID=Europe/Zurich:\(dtEndICS)",
                    "END:VEVENT",
                    "END:VCALENDAR"
                ].joined(separator: "\r\n")
                return (Self.httpOK(url: url, contentType: "text/calendar"), Data(ics.utf8))
            }
            if url.host == "transport.opendata.ch" && path.hasSuffix("/v1/connections") {
                let json = """
                {
                  "connections": [
                    {
                      "from": {
                        "station": { "id": "8507000", "name": "Bern" },
                        "departure": "\(depISO)",
                        "departureTimestamp": \(depTS),
                        "delay": 0,
                        "cancelled": true
                      },
                      "to": {
                        "station": { "id": "8503001", "name": "Zürich Altstetten" },
                        "arrival": "\(arrISO)",
                        "arrivalTimestamp": \(arrTS),
                        "delay": 0
                      },
                      "duration": "00d00:17:00",
                      "transfers": 0,
                      "products": ["S3"],
                      "cancelled": true
                    }
                  ]
                }
                """
                return (Self.httpOK(url: url, contentType: "application/json"), Data(json.utf8))
            }

            return (Self.httpOK(url: url, contentType: "application/json"), Data("[]".utf8))
        }
        defer { StubBackgroundURLProtocol.handlerBox.set(nil) }

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubBackgroundURLProtocol.self]
        let httpClient = HTTPClient(session: URLSession(configuration: config))

        // Case A: All enabled in Monday morning commute window 07:10 Zurich.
        let tempDirA = FileManager.default.temporaryDirectory
            .appendingPathComponent("BbcBgCaseA_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDirA) }
        let cacheStoreA = LocalCacheStore(directoryURL: tempDirA)

        let suiteA = "ch.bbcag.student.tests.bgA.\(UUID().uuidString)"
        let defaultsA = try XCTUnwrap(UserDefaults(suiteName: suiteA))
        defer { defaultsA.removePersistentDomain(forName: suiteA) }

        let keychainA = makeExtranetKeychain(personID: "4298")
        let managerA = makeManager(
            httpClient: httpClient,
            keychain: keychainA,
            cacheStore: cacheStoreA,
            userDefaults: defaultsA
        )

        let preservedProfile = ExtranetPersonProfile(id: "4298", forename: "Lea", surname: "Keller")
        let preservedTodayRecord = TimesheetRecord(
            id: "rec-today-1",
            date: mondayMorning,
            interval: TimesheetInterval(from: "08:00", to: "12:00")
        )
        let preservedCalcBase = CalculationBase(id: "cb-1", timebaseInMinutes: 492)
        let prevExtranet = ExtranetDashboardSnapshot(
            profile: preservedProfile,
            grades: [
                ExtranetGrade(id: "g-old", personID: "4298", moduleID: "m1", gradeBookID: "gb-1", grade: 5.0, moduleName: "Mathematik")
            ],
            gradeBooks: [
                ExtranetGradeBook(id: "gb-1", personID: "4298", name: "BMZ Berufsmaturitätsschule")
            ],
            todayRecords: [preservedTodayRecord],
            periodRecords: [],
            monthlyCompletions: [
                MonthlyCompletion(id: "comp-1", affectingDate: Date(timeIntervalSince1970: 1_795_000_000), rawAffectingDate: "2026-10-01", state: .completed)
            ],
            calculationBases: [preservedCalcBase],
            notifications: [],
            partialWarnings: []
        )
        let prevLesson = ICSEvent(
            id: "mon-lesson-1",
            title: "Mathematik BMS",
            location: "B201",
            notes: nil,
            startDate: lessonStart,
            endDate: lessonEnd,
            isAllDay: false,
            isCancelled: false
        )
        let prevConnection = SBBConnection(
            from: SBBCheckpoint(station: SBBStation(id: "8507000", name: "Bern"), departureTimestamp: depTS, delay: 0),
            to: SBBCheckpoint(station: SBBStation(id: "8503001", name: "Zürich Altstetten"), arrivalTimestamp: arrTS, delay: 0),
            products: ["S3"]
        )

        try cacheStoreA.save(prevExtranet, key: AppCacheKey.extranetSnapshot)
        try cacheStoreA.save([prevLesson], key: AppCacheKey.icsEvents)
        try cacheStoreA.save([prevConnection], key: AppCacheKey.sbbConnections)

        let prefsA = configuredPreferences(language: .german)
        let resultA = await managerA.performBackgroundRefresh(
            preferences: prefsA,
            now: mondayMorning,
            timeZone: tz,
            isLowPowerModeEnabled: false,
            isOffline: false,
            notificationAuthGranted: true,
            deliverNotifications: false
        )

        XCTAssertTrue(resultA.plan.shouldRun)
        XCTAssertTrue(resultA.fetchedExtranet)
        XCTAssertTrue(resultA.fetchedICS)
        XCTAssertFalse(resultA.fetchedTAMICS)
        XCTAssertTrue(resultA.fetchedSBB)
        XCTAssertTrue(resultA.completedWithoutError)
        XCTAssertFalse(resultA.didCancel)

        let urlsA = recordedRequests.all()
        let pathsA = urlsA.map(\.path)
        XCTAssertTrue(pathsA.contains { $0.hasSuffix("/api/gradebook/v1/grade") })
        XCTAssertTrue(pathsA.contains { $0.hasSuffix("/api/timesheet/v1/completion") })
        XCTAssertTrue(pathsA.contains { $0.hasSuffix("/api/person/v1/notification") })
        XCTAssertTrue(urlsA.contains { $0.absoluteString.contains("timetable.ics") })

        let sbbRequest = try XCTUnwrap(urlsA.first { $0.host == "transport.opendata.ch" && $0.path.hasSuffix("/v1/connections") })
        let sbbComps = try XCTUnwrap(URLComponents(url: sbbRequest, resolvingAgainstBaseURL: false))
        let sbbQuery = Dictionary(uniqueKeysWithValues: (sbbComps.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(sbbQuery["from"], "Bern")
        XCTAssertEqual(sbbQuery["to"], "Zürich Altstetten")
        XCTAssertEqual(sbbQuery["isArrivalTime"], "1")
        XCTAssertEqual(sbbQuery["time"], "07:39")

        // Never hits person, timesheet records, calculationbase, weather, or Moodle endpoints.
        XCTAssertFalse(pathsA.contains { $0.contains("/api/person/v1/person") })
        XCTAssertFalse(pathsA.contains { $0.contains("/api/timesheet/v1/records") })
        XCTAssertFalse(pathsA.contains { $0.contains("/api/timesheet/v1/calculationbase") })
        XCTAssertFalse(urlsA.contains { ($0.host ?? "").contains("meteoswiss-app.ch") })
        XCTAssertFalse(urlsA.contains { ($0.host ?? "").contains("open-meteo.com") })
        XCTAssertFalse(urlsA.contains { ($0.host ?? "").contains("moodle.bbcag.ch") })

        let categoriesA = Set(resultA.scheduledPayloads.map(\.category))
        XCTAssertTrue(categoriesA.contains(.newGrade))
        XCTAssertTrue(categoriesA.contains(.cancelledSchoolLesson))
        XCTAssertTrue(categoriesA.contains(.cancelledOrDelayedTrain))
        XCTAssertTrue(categoriesA.contains(.extranetApproval))

        let updatedExtranet = try XCTUnwrap(cacheStoreA.load(ExtranetDashboardSnapshot.self, for: AppCacheKey.extranetSnapshot)?.payload)
        XCTAssertEqual(updatedExtranet.profile, preservedProfile)
        XCTAssertEqual(updatedExtranet.todayRecords, [preservedTodayRecord])
        XCTAssertEqual(updatedExtranet.calculationBases, [preservedCalcBase])
        XCTAssertTrue(updatedExtranet.grades.contains { $0.id == "g-new" && $0.moduleName == "M187" })

        let updatedICS = try XCTUnwrap(cacheStoreA.load([ICSEvent].self, for: AppCacheKey.icsEvents)?.payload)
        XCTAssertEqual(updatedICS.first(where: { $0.id == "mon-lesson-1" })?.isCancelled, true)

        let updatedSBB = try XCTUnwrap(cacheStoreA.load([SBBConnection].self, for: AppCacheKey.sbbConnections)?.payload)
        XCTAssertEqual(updatedSBB.first?.isCancelled, true)

        // Case B: Low Power Mode or Offline performs 0 HTTP requests.
        recordedRequests.removeAll()
        let lowPowerResult = await managerA.performBackgroundRefresh(
            preferences: prefsA,
            now: mondayMorning.addingTimeInterval(3600),
            timeZone: tz,
            isLowPowerModeEnabled: true,
            isOffline: false,
            notificationAuthGranted: true,
            deliverNotifications: false
        )
        XCTAssertEqual(lowPowerResult.plan.bailoutReason, .lowPowerMode)
        XCTAssertTrue(recordedRequests.all().isEmpty)

        let offlineResult = await managerA.performBackgroundRefresh(
            preferences: prefsA,
            now: mondayMorning.addingTimeInterval(3600),
            timeZone: tz,
            isLowPowerModeEnabled: false,
            isOffline: true,
            notificationAuthGranted: true,
            deliverNotifications: false
        )
        XCTAssertEqual(offlineResult.plan.bailoutReason, .offline)
        XCTAssertTrue(recordedRequests.all().isEmpty)

        // Case C: Extranet grades only outside commute/school windows hits ONLY /api/gradebook/v1/... and respects cooldown.
        recordedRequests.removeAll()
        let tempDirC = FileManager.default.temporaryDirectory
            .appendingPathComponent("BbcBgCaseC_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDirC) }
        let cacheStoreC = LocalCacheStore(directoryURL: tempDirC)

        let suiteC = "ch.bbcag.student.tests.bgC.\(UUID().uuidString)"
        let defaultsC = try XCTUnwrap(UserDefaults(suiteName: suiteC))
        defer { defaultsC.removePersistentDomain(forName: suiteC) }

        let managerC = makeManager(
            httpClient: httpClient,
            keychain: makeExtranetKeychain(personID: "4298"),
            cacheStore: cacheStoreC,
            userDefaults: defaultsC
        )

        let wednesdayAnchor = try XCTUnwrap(calendar.date(byAdding: .day, value: 2, to: mondayMorning))
        let wednesdayMidday = try XCTUnwrap(calendar.date(bySettingHour: 12, minute: 30, second: 0, of: wednesdayAnchor))
        let gradesOnlyPrefs = configuredPreferences(
            notifications: NotificationPreferences(
                isEnabled: true,
                notifyNewGrades: true,
                notifyCancelledSchoolLessons: false,
                notifyCancelledTrains: false,
                notifyExtranetApprovals: false,
                notifyMonthlyTimeSubmission: false,
                notifyPersonalReminders: false
            )
        )

        let firstGradesResult = await managerC.performBackgroundRefresh(
            preferences: gradesOnlyPrefs,
            now: wednesdayMidday,
            timeZone: tz,
            isLowPowerModeEnabled: false,
            isOffline: false,
            notificationAuthGranted: true,
            deliverNotifications: false
        )
        XCTAssertTrue(firstGradesResult.plan.fetchExtranetGrades)
        XCTAssertFalse(firstGradesResult.plan.fetchExtranetApprovals)
        XCTAssertFalse(firstGradesResult.plan.fetchLessonICS)
        XCTAssertFalse(firstGradesResult.plan.fetchSBBCommute)
        XCTAssertTrue(firstGradesResult.fetchedExtranet)
        XCTAssertTrue(firstGradesResult.completedWithoutError)

        let urlsC = recordedRequests.all()
        XCTAssertFalse(urlsC.isEmpty)
        XCTAssertTrue(urlsC.allSatisfy { $0.path.hasPrefix("/api/gradebook/v1/") })
        XCTAssertFalse(urlsC.contains { $0.path.contains("/api/timesheet/v1/completion") })
        XCTAssertFalse(urlsC.contains { $0.path.contains("/api/person/v1/notification") })
        XCTAssertFalse(urlsC.contains { $0.path.contains("/api/person/v1/person") })
        XCTAssertFalse(urlsC.contains { $0.path.contains("/api/timesheet/v1/records") })
        XCTAssertFalse(urlsC.contains { ($0.host ?? "").contains("meteoswiss-app.ch") })
        XCTAssertFalse(urlsC.contains { ($0.host ?? "").contains("open-meteo.com") })
        XCTAssertFalse(urlsC.contains { ($0.host ?? "").contains("moodle.bbcag.ch") })

        recordedRequests.removeAll()
        let immediateSecondResult = await managerC.performBackgroundRefresh(
            preferences: gradesOnlyPrefs,
            now: wednesdayMidday.addingTimeInterval(60),
            timeZone: tz,
            isLowPowerModeEnabled: false,
            isOffline: false,
            notificationAuthGranted: true,
            deliverNotifications: false
        )
        XCTAssertEqual(immediateSecondResult.plan.bailoutReason, .nothingScheduledOrDue)
        XCTAssertFalse(immediateSecondResult.fetchedExtranet)
        XCTAssertTrue(recordedRequests.all().isEmpty)
    }

    // MARK: - Helpers

    private func zurichTimeZone() -> TimeZone {
        TimeZone(identifier: "Europe/Zurich") ?? SyncChangeDetector.zurichTimeZone
    }

    private func zurichDate(year: Int, month: Int, day: Int, hour: Int, minute: Int) throws -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zurichTimeZone()
        return try XCTUnwrap(calendar.date(from: DateComponents(
            year: year,
            month: month,
            day: day,
            hour: hour,
            minute: minute
        )))
    }

    private func nextMondayMorning(from date: Date, hour: Int, minute: Int, timeZone: TimeZone) throws -> Date {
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

    private func configuredPreferences(
        language: AppLanguage = .german,
        notifications: NotificationPreferences = NotificationPreferences(
            isEnabled: true,
            notifyNewGrades: true,
            notifyCancelledSchoolLessons: true,
            notifyCancelledTrains: true,
            notifyExtranetApprovals: true,
            notifyMonthlyTimeSubmission: true,
            notifyPersonalReminders: true
        )
    ) -> DisplayPreferences {
        DisplayPreferences(
            language: language,
            icsTimetableURL: "https://school.example.ch/timetable.ics",
            commute: CommutePreferences(
                mode: .sbbAPI,
                homeStation: "Bern",
                workplaceStation: "Zürich Altstetten",
                morningArrivalTime: "07:39",
                eveningDepartureTime: "17:05"
            ),
            tam: TAMPreferences(schoolSlug: "bmz", stundenplanICSURL: "", isConnected: false),
            schoolWeekdays: [2, 3],
            notifications: notifications
        )
    }

    private func makeExtranetKeychain(personID: String) -> InMemoryBackgroundKeychain {
        let keychain = InMemoryBackgroundKeychain()
        let jwtHeader = PKCEPair.base64URLEncode(Data(#"{"alg":"RS256"}"#.utf8))
        let jwtPayload = PKCEPair.base64URLEncode(Data("{\"extra_person\":\"\(personID)\"}".utf8))
        let token = ExtranetToken(
            accessToken: "\(jwtHeader).\(jwtPayload).sig",
            refreshToken: "refresh-1",
            idToken: nil,
            tokenType: "Bearer",
            scope: "openid",
            expiresAt: Date().addingTimeInterval(3600)
        )
        try? keychain.saveCodable(token, for: "extranet.oauth.token")
        return keychain
    }

    private func makeManager(
        httpClient: HTTPClient,
        keychain: InMemoryBackgroundKeychain,
        cacheStore: LocalCacheStore,
        userDefaults: UserDefaults
    ) -> BackgroundRefreshManager {
        let extAuth = ExtranetAuthService(httpClient: httpClient, keychain: keychain)
        let extClient = ExtranetAPIClient(httpClient: httpClient, authService: extAuth)
        let extService = ExtranetService(apiClient: extClient, authService: extAuth)
        let icsService = ICSFeedService(httpClient: httpClient)
        let tamService = TAMIntranetService(icsFeedService: icsService)
        let sbbService = SBBTransportService(httpClient: httpClient)
        let notifManager = NotificationManager()
        return BackgroundRefreshManager(
            cacheStore: cacheStore,
            extranetAuthService: extAuth,
            extranetService: extService,
            icsFeedService: icsService,
            tamIntranetService: tamService,
            sbbTransportService: sbbService,
            notificationManager: notifManager,
            userDefaults: userDefaults
        )
    }

    private static func httpOK(url: URL, contentType: String) -> HTTPURLResponse {
        HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: nil,
            headerFields: ["Content-Type": contentType]
        )!
    }
}

private final class InMemoryBackgroundKeychain: KeychainStoring, @unchecked Sendable {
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

private final class BackgroundLockedRecorder<Element: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [Element] = []

    func append(_ item: Element) {
        lock.lock()
        defer { lock.unlock() }
        items.append(item)
    }

    func removeAll() {
        lock.lock()
        defer { lock.unlock() }
        items.removeAll()
    }

    func all() -> [Element] {
        lock.lock()
        defer { lock.unlock() }
        return items
    }
}

private final class BackgroundStubHandlerBox: @unchecked Sendable {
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

private final class StubBackgroundURLProtocol: URLProtocol {
    static let handlerBox = BackgroundStubHandlerBox()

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
