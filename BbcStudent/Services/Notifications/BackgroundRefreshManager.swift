import BackgroundTasks
import Foundation
import Network
import UserNotifications

enum BackgroundRefreshBailoutReason: String, Equatable, Sendable {
    case lowPowerMode
    case offline
    case notificationsDisabled
    case notificationPermissionDenied
    case nothingScheduledOrDue
}

struct BackgroundRefreshContext: Equatable, Sendable {
    var now: Date
    var timeZone: TimeZone
    var isLowPowerModeEnabled: Bool
    var isOffline: Bool
    var notificationAuthGranted: Bool
    var hasExtranetToken: Bool
    var preferences: DisplayPreferences
    var lastExtranetCheckAt: Date?
    var lastLessonsCheckAt: Date?
    var lastSBBCheckAt: Date?

    init(
        now: Date = Date(),
        timeZone: TimeZone = SyncChangeDetector.zurichTimeZone,
        isLowPowerModeEnabled: Bool,
        isOffline: Bool,
        notificationAuthGranted: Bool,
        hasExtranetToken: Bool,
        preferences: DisplayPreferences,
        lastExtranetCheckAt: Date? = nil,
        lastLessonsCheckAt: Date? = nil,
        lastSBBCheckAt: Date? = nil
    ) {
        self.now = now
        self.timeZone = timeZone
        self.isLowPowerModeEnabled = isLowPowerModeEnabled
        self.isOffline = isOffline
        self.notificationAuthGranted = notificationAuthGranted
        self.hasExtranetToken = hasExtranetToken
        self.preferences = preferences
        self.lastExtranetCheckAt = lastExtranetCheckAt
        self.lastLessonsCheckAt = lastLessonsCheckAt
        self.lastSBBCheckAt = lastSBBCheckAt
    }
}

struct BackgroundRefreshPlan: Equatable, Sendable {
    let bailoutReason: BackgroundRefreshBailoutReason?
    let fetchExtranetGrades: Bool
    let fetchExtranetApprovals: Bool
    let fetchLessonICS: Bool
    let fetchSBBCommute: Bool
    let sbbCommutePeriod: CommuteLegPeriod?

    var fetchExtranet: Bool {
        fetchExtranetGrades || fetchExtranetApprovals
    }

    var shouldRun: Bool {
        bailoutReason == nil && (fetchExtranet || fetchLessonICS || fetchSBBCommute)
    }

    init(
        bailoutReason: BackgroundRefreshBailoutReason? = nil,
        fetchExtranetGrades: Bool = false,
        fetchExtranetApprovals: Bool = false,
        fetchLessonICS: Bool = false,
        fetchSBBCommute: Bool = false,
        sbbCommutePeriod: CommuteLegPeriod? = nil
    ) {
        self.bailoutReason = bailoutReason
        self.fetchExtranetGrades = fetchExtranetGrades
        self.fetchExtranetApprovals = fetchExtranetApprovals
        self.fetchLessonICS = fetchLessonICS
        self.fetchSBBCommute = fetchSBBCommute
        self.sbbCommutePeriod = sbbCommutePeriod
    }
}

/// Pure, deterministic scheduling and gating rules for low-overhead iOS background alert checks.
enum BackgroundRefreshPolicy {
    static let taskIdentifier = "ch.bbcag.student.refresh"
    static let extranetMinimumInterval: TimeInterval = 45 * 60
    static let lessonsMinimumInterval: TimeInterval = 30 * 60
    static let sbbMinimumInterval: TimeInterval = 15 * 60

    static func hasAnyBackgroundCategoryEnabled(_ notifications: NotificationPreferences) -> Bool {
        guard notifications.isEnabled else { return false }
        return notifications.notifyNewGrades
            || notifications.notifyExtranetApprovals
            || notifications.notifyCancelledSchoolLessons
            || notifications.notifyCancelledTrains
    }

    static func isSchoolLessonAlertWindow(
        now: Date,
        schoolWeekdays: [Int],
        timeZone: TimeZone = SyncChangeDetector.zurichTimeZone
    ) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone

        let allowedWeekdays = Set(schoolWeekdays.isEmpty ? [2, 3] : schoolWeekdays)
        let weekday = calendar.component(.weekday, from: now)
        guard allowedWeekdays.contains(weekday) else { return false }

        let comps = calendar.dateComponents([.hour, .minute], from: now)
        let minutes = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
        return (330..<1080).contains(minutes)
    }

    static func activeCommuteWindow(
        now: Date,
        commute: CommutePreferences,
        timeZone: TimeZone = SyncChangeDetector.zurichTimeZone
    ) -> CommuteLegPeriod? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone

        let weekday = calendar.component(.weekday, from: now)
        let comps = calendar.dateComponents([.hour, .minute], from: now)
        let nowMinutes = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)

        let morningTarget = minutesSinceMidnight(fromHHmm: commute.morningArrivalTime)
            ?? (7 * 60 + 39)
        if isWithinMinuteWindow(
            nowMinutes: nowMinutes,
            weekday: weekday,
            rangeStart: morningTarget - 90,
            rangeEnd: morningTarget + 30
        ) {
            return .morning
        }

        let eveningTarget = minutesSinceMidnight(fromHHmm: commute.eveningDepartureTime)
            ?? (17 * 60 + 5)
        if isWithinMinuteWindow(
            nowMinutes: nowMinutes,
            weekday: weekday,
            rangeStart: eveningTarget - 60,
            rangeEnd: eveningTarget + 45
        ) {
            return .evening
        }

        return nil
    }

    private static func isWithinMinuteWindow(
        nowMinutes: Int,
        weekday: Int,
        rangeStart: Int,
        rangeEnd: Int
    ) -> Bool {
        if (2...6).contains(weekday), (rangeStart...rangeEnd).contains(nowMinutes) {
            return true
        }
        if rangeStart < 0 {
            let tomorrowWeekday = (weekday % 7) + 1
            if (2...6).contains(tomorrowWeekday), ((1440 + rangeStart)...1439).contains(nowMinutes) {
                return true
            }
        }
        if rangeEnd >= 1440 {
            let yesterdayWeekday = ((weekday + 5) % 7) + 1
            if (2...6).contains(yesterdayWeekday), (0...(rangeEnd - 1440)).contains(nowMinutes) {
                return true
            }
        }
        return false
    }

    static func evaluate(context: BackgroundRefreshContext) -> BackgroundRefreshPlan {
        if context.isLowPowerModeEnabled {
            return BackgroundRefreshPlan(bailoutReason: .lowPowerMode)
        }
        if context.isOffline {
            return BackgroundRefreshPlan(bailoutReason: .offline)
        }
        guard hasAnyBackgroundCategoryEnabled(context.preferences.notifications) else {
            return BackgroundRefreshPlan(bailoutReason: .notificationsDisabled)
        }
        guard context.notificationAuthGranted else {
            return BackgroundRefreshPlan(bailoutReason: .notificationPermissionDenied)
        }

        let prefs = context.preferences
        let notifications = prefs.notifications

        let extranetDue = isDue(
            lastCheckAt: context.lastExtranetCheckAt,
            minimumInterval: extranetMinimumInterval,
            now: context.now
        )
        let fetchExtranetGrades = context.hasExtranetToken && notifications.notifyNewGrades && extranetDue
        let fetchExtranetApprovals = context.hasExtranetToken && notifications.notifyExtranetApprovals && extranetDue

        let lessonsDue = isDue(
            lastCheckAt: context.lastLessonsCheckAt,
            minimumInterval: lessonsMinimumInterval,
            now: context.now
        )
        let inSchoolWindow = isSchoolLessonAlertWindow(
            now: context.now,
            schoolWeekdays: prefs.schoolWeekdays,
            timeZone: context.timeZone
        )
        let fetchLessonICS = notifications.notifyCancelledSchoolLessons
            && hasAnyLessonFeed(prefs)
            && inSchoolWindow
            && lessonsDue

        let sbbDue = isDue(
            lastCheckAt: context.lastSBBCheckAt,
            minimumInterval: sbbMinimumInterval,
            now: context.now
        )
        let commutePeriod = activeCommuteWindow(
            now: context.now,
            commute: prefs.commute,
            timeZone: context.timeZone
        )
        let canFetchSBB = notifications.notifyCancelledTrains
            && prefs.commute.mode == .sbbAPI
            && prefs.commute.hasConfiguredRoute
            && sbbDue
        let fetchSBBCommute = canFetchSBB && commutePeriod != nil
        let resolvedPeriod: CommuteLegPeriod? = fetchSBBCommute ? commutePeriod : nil

        guard fetchExtranetGrades || fetchExtranetApprovals || fetchLessonICS || fetchSBBCommute else {
            return BackgroundRefreshPlan(bailoutReason: .nothingScheduledOrDue)
        }

        return BackgroundRefreshPlan(
            bailoutReason: nil,
            fetchExtranetGrades: fetchExtranetGrades,
            fetchExtranetApprovals: fetchExtranetApprovals,
            fetchLessonICS: fetchLessonICS,
            fetchSBBCommute: fetchSBBCommute,
            sbbCommutePeriod: resolvedPeriod
        )
    }

    static func nextEarliestBeginDate(
        from now: Date,
        preferences: DisplayPreferences,
        timeZone: TimeZone = SyncChangeDetector.zurichTimeZone
    ) -> Date? {
        guard hasAnyBackgroundCategoryEnabled(preferences.notifications) else {
            return nil
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone

        let comps = calendar.dateComponents([.hour, .minute], from: now)
        let hour = comps.hour ?? 0

        if hour >= 22 || hour < 6 {
            let startOfToday = calendar.startOfDay(for: now)
            let targetDay: Date
            if hour >= 22 {
                targetDay = calendar.date(byAdding: .day, value: 1, to: startOfToday) ?? startOfToday
            } else {
                targetDay = startOfToday
            }
            var morningComps = calendar.dateComponents([.year, .month, .day], from: targetDay)
            morningComps.hour = 6
            morningComps.minute = 0
            morningComps.second = 0
            if let nextMorning = calendar.date(from: morningComps), nextMorning > now {
                return nextMorning
            }
            return now.addingTimeInterval(60 * 60)
        }

        if preferences.notifications.notifyCancelledTrains,
           preferences.commute.mode == .sbbAPI,
           preferences.commute.hasConfiguredRoute,
           activeCommuteWindow(now: now, commute: preferences.commute, timeZone: timeZone) != nil {
            return now.addingTimeInterval(sbbMinimumInterval)
        }

        if preferences.notifications.notifyCancelledSchoolLessons,
           hasAnyLessonFeed(preferences),
           isSchoolLessonAlertWindow(now: now, schoolWeekdays: preferences.schoolWeekdays, timeZone: timeZone) {
            return now.addingTimeInterval(lessonsMinimumInterval)
        }

        return now.addingTimeInterval(60 * 60)
    }

    static func normalizedHHmm(_ raw: String, fallback: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let totalMinutes = minutesSinceMidnight(fromHHmm: trimmed) else {
            return fallback
        }
        return String(format: "%02d:%02d", totalMinutes / 60, totalMinutes % 60)
    }

    static func hasAnyLessonFeed(_ preferences: DisplayPreferences) -> Bool {
        let hasICS = !preferences.icsTimetableURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasTAM = !preferences.tam.stundenplanICSURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return hasICS || hasTAM || !preferences.tam.vocationalICSURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private static func isDue(lastCheckAt: Date?, minimumInterval: TimeInterval, now: Date) -> Bool {
        guard let lastCheckAt else { return true }
        if lastCheckAt > now { return true }
        return now.timeIntervalSince(lastCheckAt) >= minimumInterval
    }

    private static func minutesSinceMidnight(fromHHmm value: String) -> Int? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2,
              let hour = Int(parts[0]),
              let minute = Int(parts[1]),
              (0..<24).contains(hour),
              (0..<60).contains(minute) else {
            return nil
        }
        return hour * 60 + minute
    }
}

struct BackgroundRefreshExecutionResult: Equatable, Sendable {
    let plan: BackgroundRefreshPlan
    let fetchedExtranet: Bool
    let fetchedICS: Bool
    let fetchedTAMICS: Bool
    let fetchedSBB: Bool
    let scheduledPayloads: [LocalNotificationPayload]
    let completedWithoutError: Bool
    let didCancel: Bool
}

/// Schedules and executes selective iOS background refresh tasks strictly for notification-enabled alert sources.
final class BackgroundRefreshManager: @unchecked Sendable {
    private enum DefaultsKey {
        static let lastExtranetAt = "ch.bbcag.student.bgRefresh.lastExtranetAt"
        static let lastLessonsAt = "ch.bbcag.student.bgRefresh.lastLessonsAt"
        static let lastSBBAt = "ch.bbcag.student.bgRefresh.lastSBBAt"
    }

    private let cacheStore: LocalCacheStore
    private let extranetAuthService: ExtranetAuthService
    private let extranetService: ExtranetService
    private let icsFeedService: ICSFeedService
    private let tamIntranetService: TAMIntranetService
    private let sbbTransportService: SBBTransportService
    private let notificationManager: NotificationManager
    private let userDefaults: UserDefaults

    private let lock = NSLock()
    private let defaultsLock = NSLock()
    private var hasRegisteredTask = false

    init(
        cacheStore: LocalCacheStore,
        extranetAuthService: ExtranetAuthService,
        extranetService: ExtranetService,
        icsFeedService: ICSFeedService,
        tamIntranetService: TAMIntranetService,
        sbbTransportService: SBBTransportService,
        notificationManager: NotificationManager,
        userDefaults: UserDefaults = .standard
    ) {
        self.cacheStore = cacheStore
        self.extranetAuthService = extranetAuthService
        self.extranetService = extranetService
        self.icsFeedService = icsFeedService
        self.tamIntranetService = tamIntranetService
        self.sbbTransportService = sbbTransportService
        self.notificationManager = notificationManager
        self.userDefaults = userDefaults
    }

    func register() {
        lock.lock()
        let shouldRegister = !hasRegisteredTask
        hasRegisteredTask = true
        lock.unlock()

        guard shouldRegister else { return }
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: BackgroundRefreshPolicy.taskIdentifier,
            using: nil
        ) { [weak self] task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            self?.handleAppRefresh(refreshTask)
        }
    }

    func scheduleNextRefresh(
        preferences: DisplayPreferences,
        notificationAuthGranted: Bool,
        now: Date = Date()
    ) {
        guard notificationAuthGranted,
              !ProcessInfo.processInfo.isLowPowerModeEnabled,
              let earliestBeginDate = BackgroundRefreshPolicy.nextEarliestBeginDate(
                  from: now,
                  preferences: preferences
              ) else {
            cancelScheduledRefresh()
            return
        }

        let request = BGAppRefreshTaskRequest(identifier: BackgroundRefreshPolicy.taskIdentifier)
        request.earliestBeginDate = earliestBeginDate
        try? BGTaskScheduler.shared.submit(request)
    }

    func cancelScheduledRefresh() {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: BackgroundRefreshPolicy.taskIdentifier)
    }

    func performBackgroundRefresh(
        preferences: DisplayPreferences? = nil,
        now: Date = Date(),
        timeZone: TimeZone = SyncChangeDetector.zurichTimeZone,
        isLowPowerModeEnabled: Bool? = nil,
        isOffline: Bool? = nil,
        notificationAuthGranted: Bool? = nil,
        deliverNotifications: Bool = true
    ) async -> BackgroundRefreshExecutionResult {
        let effectivePreferences = preferences ?? loadStoredPreferences() ?? DisplayPreferences()
        let lowPowerEnabled = isLowPowerModeEnabled ?? ProcessInfo.processInfo.isLowPowerModeEnabled

        let offline: Bool
        if let isOffline {
            offline = isOffline
        } else {
            offline = await currentNetworkOffline()
        }

        let authGranted: Bool
        if let notificationAuthGranted {
            authGranted = notificationAuthGranted
        } else {
            authGranted = await notificationManager.checkAuthorizationStatus()
        }

        let hasExtranetToken = await extranetAuthService.currentToken() != nil
        let context = BackgroundRefreshContext(
            now: now,
            timeZone: timeZone,
            isLowPowerModeEnabled: lowPowerEnabled,
            isOffline: offline,
            notificationAuthGranted: authGranted,
            hasExtranetToken: hasExtranetToken,
            preferences: effectivePreferences,
            lastExtranetCheckAt: readDate(forKey: DefaultsKey.lastExtranetAt),
            lastLessonsCheckAt: readDate(forKey: DefaultsKey.lastLessonsAt),
            lastSBBCheckAt: readDate(forKey: DefaultsKey.lastSBBAt)
        )

        let plan = BackgroundRefreshPolicy.evaluate(context: context)
        if Task.isCancelled {
            return BackgroundRefreshExecutionResult(
                plan: plan,
                fetchedExtranet: false,
                fetchedICS: false,
                fetchedTAMICS: false,
                fetchedSBB: false,
                scheduledPayloads: [],
                completedWithoutError: false,
                didCancel: true
            )
        }

        guard plan.shouldRun else {
            return BackgroundRefreshExecutionResult(
                plan: plan,
                fetchedExtranet: false,
                fetchedICS: false,
                fetchedTAMICS: false,
                fetchedSBB: false,
                scheduledPayloads: [],
                completedWithoutError: true,
                didCancel: false
            )
        }

        async let extranetOutcome = runExtranetIfDue(
            plan: plan,
            preferences: effectivePreferences,
            now: now
        )
        async let lessonsOutcome = runLessonsIfDue(
            plan: plan,
            preferences: effectivePreferences,
            now: now,
            timeZone: timeZone
        )
        async let sbbOutcome = runSBBIfDue(
            plan: plan,
            preferences: effectivePreferences,
            now: now
        )

        let (extranet, lessons, sbb) = await (extranetOutcome, lessonsOutcome, sbbOutcome)

        let allPayloads = extranet.payloads + lessons.icsPayloads + lessons.tamPayloads + sbb.payloads
        let didCancel = Task.isCancelled || extranet.didCancel || lessons.didCancel || sbb.didCancel
        let completedWithoutError = !didCancel && !extranet.hadError && !lessons.hadError && !sbb.hadError

        if deliverNotifications && !allPayloads.isEmpty && !Task.isCancelled {
            await notificationManager.scheduleImmediateNotifications(allPayloads)
        }

        return BackgroundRefreshExecutionResult(
            plan: plan,
            fetchedExtranet: extranet.fetched,
            fetchedICS: lessons.fetchedICS,
            fetchedTAMICS: lessons.fetchedTAMICS,
            fetchedSBB: sbb.fetched,
            scheduledPayloads: allPayloads,
            completedWithoutError: completedWithoutError,
            didCancel: didCancel
        )
    }

    // MARK: - BGTask Handling

    private func handleAppRefresh(_ task: BGAppRefreshTask) {
        let taskBox = UncheckedSendableBox(task)
        let completionState = RefreshCompletionState()

        let refreshTask = Task { [weak self] in
            guard let self, !Task.isCancelled else {
                completionState.finish(taskBox.value, success: false)
                return
            }

            let prefs = self.loadStoredPreferences() ?? DisplayPreferences()
            let authGranted = await self.notificationManager.checkAuthorizationStatus()
            guard !Task.isCancelled else {
                completionState.finish(taskBox.value, success: false)
                return
            }
            self.scheduleNextRefresh(preferences: prefs, notificationAuthGranted: authGranted)

            let result = await self.performBackgroundRefresh(
                preferences: prefs,
                notificationAuthGranted: authGranted
            )
            let success = result.completedWithoutError && !result.didCancel && !Task.isCancelled
            completionState.finish(taskBox.value, success: success)
        }

        task.expirationHandler = {
            refreshTask.cancel()
            completionState.finish(taskBox.value, success: false)
        }
    }

    // MARK: - Selective Refresh Runners

    private struct FetchOutcome: Sendable {
        var fetched = false
        var payloads: [LocalNotificationPayload] = []
        var hadError = false
        var didCancel = false
    }

    private struct LessonsOutcome: Sendable {
        var fetchedICS = false
        var fetchedTAMICS = false
        var icsPayloads: [LocalNotificationPayload] = []
        var tamPayloads: [LocalNotificationPayload] = []
        var hadError = false
        var didCancel = false
    }

    private func runExtranetIfDue(
        plan: BackgroundRefreshPlan,
        preferences: DisplayPreferences,
        now: Date
    ) async -> FetchOutcome {
        guard plan.fetchExtranet else { return FetchOutcome() }
        if Task.isCancelled { return FetchOutcome(didCancel: true) }

        let previous = cacheStore.load(
            ExtranetDashboardSnapshot.self,
            for: AppCacheKey.extranetSnapshot
        )?.payload

        do {
            let current = try await extranetService.fetchBackgroundAlertSnapshot(
                includeGrades: plan.fetchExtranetGrades,
                includeApprovals: plan.fetchExtranetApprovals,
                mergingWith: previous
            )
            if Task.isCancelled { return FetchOutcome(didCancel: true) }

            try cacheStore.save(current, key: AppCacheKey.extranetSnapshot, syncedAt: now)
            writeDate(now, forKey: DefaultsKey.lastExtranetAt)

            let payloads = SyncChangeDetector.detectExtranetChanges(
                previous: previous,
                current: current,
                preferences: preferences.notifications,
                language: preferences.language
            )
            return FetchOutcome(fetched: true, payloads: payloads)
        } catch {
            if isCancellationError(error) || Task.isCancelled {
                return FetchOutcome(didCancel: true)
            }
            return FetchOutcome(hadError: true)
        }
    }

    private func runLessonsIfDue(
        plan: BackgroundRefreshPlan,
        preferences: DisplayPreferences,
        now: Date,
        timeZone: TimeZone
    ) async -> LessonsOutcome {
        guard plan.fetchLessonICS else { return LessonsOutcome() }
        if Task.isCancelled { return LessonsOutcome(didCancel: true) }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let minDate = calendar.startOfDay(for: now)

        let icsService = self.icsFeedService
        let tamService = self.tamIntranetService

        async let icsTask = refreshLessonFeed(
            urlString: preferences.icsTimetableURL,
            cacheKey: AppCacheKey.icsEvents,
            minDate: minDate,
            preferences: preferences,
            now: now
        ) { url in
            try await icsService.fetchEvents(from: url)
        }

        let tamFeeds = [(preferences.tam.schoolSlug, preferences.tam.stundenplanICSURL, false),
                        (preferences.tam.vocationalSchoolSlug, preferences.tam.vocationalICSURL, true)]
            .filter { !$0.1.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let cachedTAM = cacheStore.load([ICSEvent].self, for: AppCacheKey.tamEvents)?.payload ?? []
        async let tamTask = refreshLessonFeed(
            urlString: tamFeeds.first?.1 ?? "",
            cacheKey: AppCacheKey.tamEvents,
            minDate: minDate,
            preferences: preferences,
            now: now
        ) { _ in
            var events = cachedTAM
            for (slug, url, vocational) in tamFeeds {
                let fetched = try await tamService.fetchStundenplan(icsURL: url)
                let prefix = "tam-\(vocational ? "vocational" : "bms")-\(slug)-"
                events.removeAll { $0.id.hasPrefix(prefix) || $0.id.hasPrefix("tam-\(slug)-") }
                events += TAMIntranetService.scopedEvents(fetched, slug: slug, vocational: vocational)
            }
            return events
        }

        let (icsResult, tamResult) = await (icsTask, tamTask)

        let didCancel = icsResult.didCancel || tamResult.didCancel || Task.isCancelled
        let hadError = icsResult.hadError || tamResult.hadError
        let anyFetched = icsResult.fetched || tamResult.fetched

        if anyFetched && !hadError && !didCancel {
            writeDate(now, forKey: DefaultsKey.lastLessonsAt)
        }

        return LessonsOutcome(
            fetchedICS: icsResult.fetched,
            fetchedTAMICS: tamResult.fetched,
            icsPayloads: icsResult.payloads,
            tamPayloads: tamResult.payloads,
            hadError: hadError,
            didCancel: didCancel
        )
    }

    private func refreshLessonFeed(
        urlString: String,
        cacheKey: String,
        minDate: Date,
        preferences: DisplayPreferences,
        now: Date,
        fetch: (String) async throws -> [ICSEvent]
    ) async -> FetchOutcome {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return FetchOutcome() }
        if Task.isCancelled { return FetchOutcome(didCancel: true) }

        let previous = cacheStore.load([ICSEvent].self, for: cacheKey)?.payload ?? []
        do {
            let events = try await fetch(trimmed)
            if Task.isCancelled { return FetchOutcome(didCancel: true) }

            try cacheStore.save(events, key: cacheKey, syncedAt: now)
            let payloads = SyncChangeDetector.detectCancelledLessons(
                previous: previous,
                current: events,
                schoolWeekdays: preferences.schoolWeekdays,
                preferences: preferences.notifications,
                language: preferences.language,
                minDate: minDate
            )
            return FetchOutcome(fetched: true, payloads: payloads)
        } catch {
            if isCancellationError(error) || Task.isCancelled {
                return FetchOutcome(didCancel: true)
            }
            return FetchOutcome(hadError: true)
        }
    }

    private func runSBBIfDue(
        plan: BackgroundRefreshPlan,
        preferences: DisplayPreferences,
        now: Date
    ) async -> FetchOutcome {
        guard plan.fetchSBBCommute, let period = plan.sbbCommutePeriod else { return FetchOutcome() }
        if Task.isCancelled { return FetchOutcome(didCancel: true) }

        let commute = preferences.commute
        let fromStation: String
        let toStation: String
        let queryTime: String
        let isArrivalTime: Bool

        switch period {
        case .morning:
            fromStation = commute.homeStation
            toStation = commute.workplaceStation
            queryTime = BackgroundRefreshPolicy.normalizedHHmm(commute.morningArrivalTime, fallback: "07:39")
            isArrivalTime = true
        case .evening:
            fromStation = commute.workplaceStation
            toStation = commute.homeStation
            queryTime = BackgroundRefreshPolicy.normalizedHHmm(commute.eveningDepartureTime, fallback: "17:05")
            isArrivalTime = false
        }

        let previous = cacheStore.load([SBBConnection].self, for: AppCacheKey.sbbConnections)?.payload ?? []
        do {
            let connections = try await sbbTransportService.fetchConnections(
                from: fromStation,
                to: toStation,
                time: queryTime,
                isArrivalTime: isArrivalTime,
                limit: 5,
                now: now
            )
            if Task.isCancelled { return FetchOutcome(didCancel: true) }

            try cacheStore.save(connections, key: AppCacheKey.sbbConnections, syncedAt: now)
            writeDate(now, forKey: DefaultsKey.lastSBBAt)

            let payloads = SyncChangeDetector.detectSBBDisruptions(
                previous: previous,
                current: connections,
                preferences: preferences.notifications,
                language: preferences.language
            )
            return FetchOutcome(fetched: true, payloads: payloads)
        } catch {
            if isCancellationError(error) || Task.isCancelled {
                return FetchOutcome(didCancel: true)
            }
            return FetchOutcome(hadError: true)
        }
    }

    // MARK: - Helpers

    private func readDate(forKey key: String) -> Date? {
        defaultsLock.lock()
        defer { defaultsLock.unlock() }
        return userDefaults.object(forKey: key) as? Date
    }

    private func writeDate(_ date: Date, forKey key: String) {
        defaultsLock.lock()
        defer { defaultsLock.unlock() }
        userDefaults.set(date, forKey: key)
    }

    private func loadStoredPreferences() -> DisplayPreferences? {
        defaultsLock.lock()
        let data = userDefaults.data(forKey: AppCacheKey.preferencesDefaultsKey)
        defaultsLock.unlock()
        guard let data else {
            return nil
        }
        return try? JSONDecoder().decode(DisplayPreferences.self, from: data)
    }

    private func currentNetworkOffline() async -> Bool {
        let probe = ReachabilityProbe()
        return await probe.checkOffline()
    }

    private func isCancellationError(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        if case HTTPError.cancelled = error { return true }
        if let urlError = error as? URLError, urlError.code == .cancelled { return true }
        return false
    }
}

private struct UncheckedSendableBox<Value>: @unchecked Sendable {
    let value: Value
    init(_ value: Value) {
        self.value = value
    }
}

private final class RefreshCompletionState: @unchecked Sendable {
    private let lock = NSLock()
    private var completed = false

    func finish(_ task: BGAppRefreshTask, success: Bool) {
        lock.lock()
        guard !completed else {
            lock.unlock()
            return
        }
        completed = true
        lock.unlock()
        task.expirationHandler = nil
        task.setTaskCompleted(success: success)
    }
}

private final class ReachabilityProbe: @unchecked Sendable {
    private let lock = NSLock()
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "ch.bbcag.student.bgReachability")
    private var continuation: CheckedContinuation<Bool, Never>?
    private var timeoutWorkItem: DispatchWorkItem?
    private var didFinish = false

    func checkOffline() async -> Bool {
        if Task.isCancelled { return false }
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let timeoutItem = DispatchWorkItem { [weak self] in
                    self?.complete(isOffline: false)
                }

                lock.lock()
                if didFinish {
                    lock.unlock()
                    continuation.resume(returning: false)
                    return
                }
                self.continuation = continuation
                self.timeoutWorkItem = timeoutItem
                lock.unlock()

                monitor.pathUpdateHandler = { [weak self] path in
                    self?.complete(isOffline: path.status != .satisfied)
                }
                monitor.start(queue: queue)
                queue.asyncAfter(deadline: .now() + 1.0, execute: timeoutItem)
            }
        } onCancel: { [weak self] in
            self?.complete(isOffline: false)
        }
    }

    private func complete(isOffline: Bool) {
        lock.lock()
        guard !didFinish else {
            lock.unlock()
            return
        }
        didFinish = true
        let cont = continuation
        continuation = nil
        let workItem = timeoutWorkItem
        timeoutWorkItem = nil
        lock.unlock()

        workItem?.cancel()
        monitor.pathUpdateHandler = nil
        monitor.cancel()
        cont?.resume(returning: isOffline)
    }
}
