import EventKit
import Foundation
import Network
import Observation
import SwiftUI
import WebKit

enum AppTab: String, CaseIterable, Hashable {
    case dashboard
    case grades
    case hours
    case calendar
    case courses

    var title: String {
        switch self {
        case .dashboard: return "Dashboard"
        case .grades: return "Grades"
        case .hours: return "Hours"
        case .calendar: return "Calendar"
        case .courses: return "Courses"
        }
    }

    var systemImage: String {
        switch self {
        case .dashboard: return "square.grid.2x2"
        case .grades: return "graduationcap"
        case .hours: return "clock"
        case .calendar: return "calendar"
        case .courses: return "book.closed"
        }
    }
}

/// Top-level sections inside the unified Editorial Settings sheet.
enum SettingsTab: String, CaseIterable, Identifiable, Sendable {
    case overview
    case connections
    case notifications
    case general
    var id: String { rawValue }
}

/// Deferred action executed once `SettingsView` finishes dismissing so UIKit never drops sibling sheets.
enum PendingPostSettingsAction: Equatable, Sendable {
    case beginExtranetSignIn
    case openConnectionSheet
    case resetAllLocalData
}

/// Central observable store coordinating platform sessions, offline caching, reachability, and synchronization.
@Observable
@MainActor
final class AppStore {
    private typealias CacheKey = AppCacheKey

    let container: AppContainer

    var selectedTab: AppTab = .dashboard
    var preferences: DisplayPreferences

    var extranetConnection: PlatformConnectionState = .disconnected
    var moodleConnection: PlatformConnectionState = .disconnected

    var extranetSnapshot: ExtranetDashboardSnapshot?
    var moodleSnapshot: MoodleSnapshot?
    var icsEvents: [ICSEvent] = []
    var tamStundenplanEvents: [ICSEvent] = []
    var tamImportedGrades: [ExtranetGrade] = []
    var deviceCalendarAuthStatus: EKAuthorizationStatus = .notDetermined
    var availableDeviceCalendars: [DeviceCalendarSummary] = []
    var deviceCalendarEvents: [DeviceCalendarEvent] = []
    var outlookFeedEventsByID: [String: [ICSEvent]] = [:]
    var sbbConnections: [SBBConnection] = []
    var homeWeather: WeatherSnapshot?
    var workplaceWeather: WeatherSnapshot?

    var extranetSync = SyncStatus()
    var moodleSync = SyncStatus()
    var icsSync = SyncStatus()
    var tamSync = SyncStatus()
    var outlookSync = SyncStatus()
    var sbbSync = SyncStatus()
    var weatherSync = SyncStatus()

    var notificationAuthGranted: Bool = false
    var isOffline = false

    // Presentation sheets
    var activeExtranetAuthRequest: ExtranetAuthorizationRequest?
    var isShowingOnboarding: Bool
    var isShowingConnectionSheet = false
    var isShowingSettingsSheet = false
    var isShowingTAMSyncSheet = false
    var tamLoginIsVocational = false
    var selectedSettingsTab: SettingsTab = .overview
    var activeWebDestination: WebFallbackDestination?
    var pendingPostSettingsAction: PendingPostSettingsAction?

    private let pathMonitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "ch.bbcag.student.networkMonitor")
    private var hasBootstrapped = false
    private var extranetSignInTask: Task<Void, Never>?
    private var isExchangingExtranetCode = false
    private var extranetAuthEpoch = 0
    private var moodleAuthEpoch = 0
    private var tamSyncEpoch = 0
    private var icsSyncEpoch = 0
    private var outlookSyncEpoch = 0
    private var sbbSyncEpoch = 0
    private var weatherSyncEpoch = 0

    init(container: AppContainer = AppContainer()) {
        self.container = container
        let loadedPreferences: DisplayPreferences
        if let data = UserDefaults.standard.data(forKey: CacheKey.preferencesDefaultsKey),
           let decoded = try? JSONDecoder().decode(DisplayPreferences.self, from: data) {
            loadedPreferences = decoded
        } else {
            loadedPreferences = DisplayPreferences()
        }
        self.preferences = loadedPreferences
        self.isShowingOnboarding = !loadedPreferences.hasCompletedOnboarding
        startNetworkMonitor()
    }

    deinit {
        pathMonitor.cancel()
    }

    // MARK: - Derived Domain Views

    var preferredColorScheme: ColorScheme? {
        switch preferences.appearance {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    var hasAnyConnection: Bool {
        extranetConnection.isConnected || moodleConnection.isConnected
    }

    var hasAnyData: Bool {
        extranetSnapshot != nil
            || moodleSnapshot != nil
            || !icsEvents.isEmpty
            || !tamStundenplanEvents.isEmpty
            || !tamImportedGrades.isEmpty
            || !preferences.manualGrades.isEmpty
            || !preferences.manualExams.isEmpty
            || !preferences.reminders.isEmpty
    }

    var isAnySyncing: Bool {
        extranetSync.isSyncing || moodleSync.isSyncing || icsSync.isSyncing || tamSync.isSyncing
    }

    var lastOverallSyncDate: Date? {
        [extranetSync.lastSyncedAt, moodleSync.lastSyncedAt, icsSync.lastSyncedAt, tamSync.lastSyncedAt]
            .compactMap { $0 }
            .max()
    }

    var isDisplayingAnyCachedData: Bool {
        (extranetSnapshot != nil && extranetSync.freshness.isCached)
            || (moodleSnapshot != nil && moodleSync.freshness.isCached)
            || (!icsEvents.isEmpty && icsSync.freshness.isCached)
            || (!tamStundenplanEvents.isEmpty && tamSync.freshness.isCached)
            || (!tamImportedGrades.isEmpty && tamSync.freshness.isCached)
    }

    var workingHoursSummary: WorkingHoursSummary? {
        guard let extranetSnapshot else { return nil }
        return ExtranetService.summarizeWorkingHours(from: extranetSnapshot)
    }

    var unifiedCalendarEvents: [UnifiedCalendarEvent] {
        let activeFeeds = preferences.outlookCalendarFeeds.compactMap { feed -> (feedName: String, isOutlook: Bool, events: [ICSEvent])? in
            guard feed.isEnabled, let events = outlookFeedEventsByID[feed.id] else { return nil }
            return (feed.name, feed.isOutlook, events)
        }
        return CalendarAggregator.buildUnifiedEvents(
            extranet: extranetSnapshot,
            moodle: moodleSnapshot,
            icsEvents: icsEvents,
            includeExtranetSchoolDays: preferences.showExtranetSchoolDays,
            deviceEvents: deviceCalendarEvents,
            outlookFeedEvents: activeFeeds,
            manualExams: preferences.manualExams,
            tamEvents: tamStundenplanEvents
        )
    }

    var cacheByteCount: Int64 {
        container.cacheStore.totalByteCount()
    }

    // MARK: - Lifecycle & Bootstrap

    func bootstrap() async {
        guard !hasBootstrapped else { return }
        hasBootstrapped = true

        loadCachedSnapshots()
        await restoreSessionStates()
        refreshDeviceCalendars()
        notificationAuthGranted = await container.notificationManager.checkAuthorizationStatus()
        scheduleBackgroundRefreshIfNeeded()
        syncNotificationSchedules()

        if !isOffline {
            await refreshAll(manual: false)
        }
    }

    private func loadCachedSnapshots() {
        if let cachedExtranet = container.cacheStore.load(ExtranetDashboardSnapshot.self, for: CacheKey.extranetSnapshot) {
            extranetSnapshot = cachedExtranet.payload
            extranetSync.freshness = SyncStatus.evaluateFreshness(syncedAt: cachedExtranet.syncedAt, isFromCache: true)
        }

        if let cachedMoodle = container.cacheStore.load(MoodleSnapshot.self, for: CacheKey.moodleSnapshot) {
            moodleSnapshot = cachedMoodle.payload
            moodleSync.freshness = SyncStatus.evaluateFreshness(syncedAt: cachedMoodle.syncedAt, isFromCache: true)
        }

        if let cachedICS = container.cacheStore.load([ICSEvent].self, for: CacheKey.icsEvents) {
            icsEvents = cachedICS.payload
            icsSync.freshness = SyncStatus.evaluateFreshness(syncedAt: cachedICS.syncedAt, isFromCache: true)
        }

        if let cachedTAM = container.cacheStore.load([ICSEvent].self, for: CacheKey.tamEvents) {
            tamStundenplanEvents = cachedTAM.payload
            tamSync.freshness = SyncStatus.evaluateFreshness(syncedAt: cachedTAM.syncedAt, isFromCache: true)
        }

        if let cachedTAMGrades = container.cacheStore.load([ExtranetGrade].self, for: CacheKey.tamImportedGrades) {
            tamImportedGrades = cachedTAMGrades.payload
            if tamSync.lastSyncedAt == nil {
                tamSync.freshness = SyncStatus.evaluateFreshness(syncedAt: cachedTAMGrades.syncedAt, isFromCache: true)
            }
        }

        if let cachedFeeds = container.cacheStore.load([String: [ICSEvent]].self, for: CacheKey.outlookFeedEvents) {
            outlookFeedEventsByID = cachedFeeds.payload
            outlookSync.freshness = SyncStatus.evaluateFreshness(syncedAt: cachedFeeds.syncedAt, isFromCache: true)
        }

        if let cachedSBB = container.cacheStore.load([SBBConnection].self, for: CacheKey.sbbConnections) {
            sbbConnections = cachedSBB.payload
            sbbSync.freshness = SyncStatus.evaluateFreshness(syncedAt: cachedSBB.syncedAt, isFromCache: true)
        }

        if let cachedHomeWeather = container.cacheStore.load(WeatherSnapshot.self, for: CacheKey.homeWeather) {
            homeWeather = cachedHomeWeather.payload
            weatherSync.freshness = SyncStatus.evaluateFreshness(syncedAt: cachedHomeWeather.syncedAt, isFromCache: true)
        }

        if let cachedWorkWeather = container.cacheStore.load(WeatherSnapshot.self, for: CacheKey.workplaceWeather) {
            workplaceWeather = cachedWorkWeather.payload
        }
    }

    @MainActor
    func handleAppBecameActive() {
        reloadCachedSnapshotsFromBackground()
        guard hasBootstrapped else { return }
        Task {
            await refreshSystemPermissionsOnForeground()
        }
    }

    @MainActor
    func refreshSystemPermissionsOnForeground() async {
        refreshDeviceCalendars()
        let wasGranted = notificationAuthGranted
        let granted = await container.notificationManager.checkAuthorizationStatus()
        notificationAuthGranted = granted
        if wasGranted != granted {
            syncNotificationSchedules()
        }
    }

    @MainActor
    func reloadCachedSnapshotsFromBackground() {
        if let cachedExtranet = loadNewerCachedEnvelope(
            ExtranetDashboardSnapshot.self,
            for: AppCacheKey.extranetSnapshot,
            than: extranetSync
        ) {
            extranetSnapshot = cachedExtranet.payload
            extranetSync.freshness = SyncStatus.evaluateFreshness(
                syncedAt: cachedExtranet.syncedAt,
                isFromCache: Date().timeIntervalSince(cachedExtranet.syncedAt) > 60 * 60 * 6
            )
            extranetSync.lastError = nil
        }

        if let cachedICS = loadNewerCachedEnvelope(
            [ICSEvent].self,
            for: AppCacheKey.icsEvents,
            than: icsSync
        ) {
            icsEvents = cachedICS.payload
            icsSync.freshness = SyncStatus.evaluateFreshness(
                syncedAt: cachedICS.syncedAt,
                isFromCache: Date().timeIntervalSince(cachedICS.syncedAt) > 60 * 60 * 6
            )
            icsSync.lastError = nil
        }

        if let cachedTAM = loadNewerCachedEnvelope(
            [ICSEvent].self,
            for: AppCacheKey.tamEvents,
            than: tamSync
        ) {
            tamStundenplanEvents = cachedTAM.payload
            tamSync.freshness = SyncStatus.evaluateFreshness(
                syncedAt: cachedTAM.syncedAt,
                isFromCache: Date().timeIntervalSince(cachedTAM.syncedAt) > 60 * 60 * 6
            )
            tamSync.lastError = nil
        }

        if let cachedSBB = loadNewerCachedEnvelope(
            [SBBConnection].self,
            for: AppCacheKey.sbbConnections,
            than: sbbSync
        ) {
            sbbConnections = cachedSBB.payload
            sbbSync.freshness = SyncStatus.evaluateFreshness(
                syncedAt: cachedSBB.syncedAt,
                isFromCache: Date().timeIntervalSince(cachedSBB.syncedAt) > 60 * 60 * 6
            )
            sbbSync.lastError = nil
        }
    }

    private func loadNewerCachedEnvelope<T: Codable>(
        _ type: T.Type,
        for key: String,
        than existingSync: SyncStatus
    ) -> CachedEnvelope<T>? {
        guard let envelope = container.cacheStore.load(type, for: key) else { return nil }
        if let lastSyncedAt = existingSync.freshness.lastSyncedAt, envelope.syncedAt <= lastSyncedAt {
            return nil
        }
        return envelope
    }

    private func restoreSessionStates() async {
        if let token = await container.extranetAuthService.currentToken() {
            let label = extranetSnapshot?.profile?.fullName
                ?? token.claims?.name
                ?? token.claims?.email
                ?? "Extranet Account"
            extranetConnection = .connected(accountLabel: label)
        } else {
            extranetConnection = .disconnected
        }

        if let session = container.moodleAuthService.currentSession() {
            moodleConnection = .connected(accountLabel: session.displayLabel)
        } else {
            moodleConnection = .disconnected
        }
    }

    // MARK: - Authentication

    func beginExtranetSignIn() {
        guard extranetConnection != .connecting, activeExtranetAuthRequest == nil else { return }
        extranetSignInTask?.cancel()
        let epoch = extranetAuthEpoch
        extranetConnection = .connecting

        extranetSignInTask = Task { [weak self] in
            guard let self else { return }
            defer { self.extranetSignInTask = nil }
            await self.container.extranetAuthService.refreshRuntimeConfigIfPossible()
            guard !Task.isCancelled, epoch == self.extranetAuthEpoch else { return }
            do {
                let request = try await self.container.extranetAuthService.buildAuthorizationRequest()
                guard !Task.isCancelled, epoch == self.extranetAuthEpoch else { return }
                self.activeExtranetAuthRequest = request
            } catch {
                guard !Task.isCancelled, epoch == self.extranetAuthEpoch else { return }
                self.extranetConnection = .error(error.localizedDescription)
            }
        }
    }

    func handleExtranetOAuthCallback(
        result: Result<(code: String, state: String?), Error>,
        request: ExtranetAuthorizationRequest
    ) {
        extranetSignInTask?.cancel()
        extranetSignInTask = nil
        activeExtranetAuthRequest = nil

        switch result {
        case .failure(let error):
            isExchangingExtranetCode = false
            extranetConnection = .error(error.localizedDescription)
        case .success(let callback):
            isExchangingExtranetCode = true
            let epoch = extranetAuthEpoch
            extranetConnection = .connecting
            Task { [weak self] in
                guard let self else { return }
                defer { self.isExchangingExtranetCode = false }
                do {
                    let token = try await self.container.extranetAuthService.exchangeAuthorizationCode(
                        callback.code,
                        receivedState: callback.state,
                        request: request
                    )
                    guard epoch == self.extranetAuthEpoch else { return }
                    let label = token.claims?.name ?? token.claims?.email ?? "Extranet Account"
                    self.extranetConnection = .connected(accountLabel: label)
                    await self.refreshExtranet()
                } catch {
                    guard epoch == self.extranetAuthEpoch else { return }
                    self.extranetConnection = .error(error.localizedDescription)
                }
            }
        }
    }

    func cancelExtranetSignIn() {
        extranetSignInTask?.cancel()
        extranetSignInTask = nil
        activeExtranetAuthRequest = nil
        if !isExchangingExtranetCode {
            Task { await restoreSessionStates() }
        }
    }

    func handleExtranetOAuthSheetDismissed() {
        guard activeExtranetAuthRequest == nil,
              !isExchangingExtranetCode,
              extranetConnection == .connecting else {
            return
        }
        extranetSignInTask?.cancel()
        extranetSignInTask = nil
        Task { await restoreSessionStates() }
    }

    func signInMoodleWithSSO() async {
        guard moodleConnection != .connecting else { return }
        let epoch = moodleAuthEpoch
        moodleConnection = .connecting
        do {
            let session = try await container.moodleAuthService.signInWithSSO()
            guard epoch == moodleAuthEpoch else { return }
            moodleConnection = .connected(accountLabel: session.displayLabel)
            await refreshMoodle()
        } catch MoodleAuthError.userCancelled {
            guard epoch == moodleAuthEpoch else { return }
            await restoreSessionStates()
        } catch {
            guard epoch == moodleAuthEpoch else { return }
            moodleConnection = .error(error.localizedDescription)
        }
    }

    func signInMoodleWithCredentials(username: String, password: String) async {
        guard moodleConnection != .connecting else { return }
        let epoch = moodleAuthEpoch
        moodleConnection = .connecting
        do {
            let session = try await container.moodleAuthService.signInWithCredentials(
                username: username,
                password: password
            )
            guard epoch == moodleAuthEpoch else { return }
            moodleConnection = .connected(accountLabel: session.displayLabel)
            await refreshMoodle()
        } catch {
            guard epoch == moodleAuthEpoch else { return }
            moodleConnection = .error(error.localizedDescription)
        }
    }

    func logoutExtranet() async {
        extranetAuthEpoch += 1
        extranetSignInTask?.cancel()
        extranetSignInTask = nil
        isExchangingExtranetCode = false
        activeExtranetAuthRequest = nil
        await container.extranetAuthService.logout()
        extranetConnection = .disconnected
        extranetSnapshot = nil
        extranetSync = SyncStatus()
        container.cacheStore.remove(key: CacheKey.extranetSnapshot)
    }

    func logoutMoodle() {
        moodleAuthEpoch += 1
        container.moodleAuthService.logout()
        moodleConnection = .disconnected
        moodleSnapshot = nil
        moodleSync = SyncStatus()
        container.cacheStore.remove(key: CacheKey.moodleSnapshot)
    }

    func logoutAll() async {
        await logoutExtranet()
        logoutMoodle()
        clearLocalCache()
    }

    // MARK: - Synchronization

    func refreshAll(manual: Bool) async {
        refreshDeviceCalendars()
        await withTaskGroup(of: Void.self) { group in
            if extranetConnection.isConnected {
                group.addTask { await self.refreshExtranet() }
            }
            if moodleConnection.isConnected {
                group.addTask { await self.refreshMoodle() }
            }
            if !preferences.icsTimetableURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                group.addTask { await self.refreshICS() }
            }
            if !preferences.tam.stundenplanICSURL.isEmpty || !preferences.tam.vocationalICSURL.isEmpty {
                group.addTask { await self.refreshTAMStundenplan() }
            }
            if preferences.outlookCalendarFeeds.contains(where: { $0.isEnabled && !$0.url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                group.addTask { await self.refreshOutlookFeeds() }
            }
            if preferences.commute.mode == .sbbAPI && preferences.commute.hasConfiguredRoute {
                group.addTask { await self.refreshSBBConnections() }
            }
            if preferences.weather.homePlace != nil || preferences.weather.workplacePlace != nil {
                group.addTask { await self.refreshWeather() }
            }
        }
        syncNotificationSchedules()
    }

    func refreshExtranet() async {
        let epoch = extranetAuthEpoch
        guard await container.extranetAuthService.currentToken() != nil else {
            guard epoch == extranetAuthEpoch else { return }
            extranetConnection = .disconnected
            return
        }
        guard epoch == extranetAuthEpoch else { return }
        guard !isOffline else {
            extranetSync.lastError = HTTPError.networkUnavailable.errorDescription
            return
        }

        extranetSync.isSyncing = true
        extranetSync.lastError = nil
        defer { extranetSync.isSyncing = false }

        do {
            let previousSnapshot = extranetSnapshot
            let snapshot = try await container.extranetService.fetchSnapshot()
            guard epoch == extranetAuthEpoch,
                  await container.extranetAuthService.currentToken() != nil else {
                return
            }
            let now = Date()
            extranetSnapshot = snapshot
            extranetSync.freshness = .fresh(now)

            if let fullName = snapshot.profile?.fullName, !fullName.isEmpty {
                extranetConnection = .connected(accountLabel: fullName)
            }
            try? container.cacheStore.save(snapshot, key: CacheKey.extranetSnapshot, syncedAt: now)

            let payloads = SyncChangeDetector.detectExtranetChanges(
                previous: previousSnapshot,
                current: snapshot,
                preferences: preferences.notifications,
                language: preferences.language
            )
            await scheduleDetectedNotificationsIfEnabled(payloads)
        } catch HTTPError.unauthorized {
            guard epoch == extranetAuthEpoch else { return }
            extranetConnection = .sessionExpired
            extranetSync.lastError = "Extranet session expired. Please sign in again."
        } catch ExtranetAuthError.missingRefreshToken {
            guard epoch == extranetAuthEpoch else { return }
            extranetConnection = .sessionExpired
            extranetSync.lastError = ExtranetAuthError.missingRefreshToken.errorDescription
        } catch {
            guard epoch == extranetAuthEpoch else { return }
            extranetSync.lastError = error.localizedDescription
        }
    }

    func refreshMoodle() async {
        let epoch = moodleAuthEpoch
        guard container.moodleAuthService.currentSession() != nil else {
            moodleConnection = .disconnected
            return
        }
        guard !isOffline else {
            moodleSync.lastError = HTTPError.networkUnavailable.errorDescription
            return
        }

        moodleSync.isSyncing = true
        moodleSync.lastError = nil
        defer { moodleSync.isSyncing = false }

        do {
            let existingContents = moodleSnapshot?.courseContentsByID ?? [:]
            let snapshot = try await container.moodleService.fetchSnapshot(existingContents: existingContents)
            guard epoch == moodleAuthEpoch,
                  container.moodleAuthService.currentSession() != nil else {
                return
            }
            let now = Date()
            moodleSnapshot = snapshot
            moodleSync.freshness = .fresh(now)

            if let fullName = snapshot.siteInfo?.fullName, !fullName.isEmpty {
                moodleConnection = .connected(accountLabel: fullName)
            }
            try? container.cacheStore.save(snapshot, key: CacheKey.moodleSnapshot, syncedAt: now)
        } catch HTTPError.unauthorized {
            guard epoch == moodleAuthEpoch else { return }
            moodleConnection = .sessionExpired
            moodleSync.lastError = "Moodle session expired. Please sign in again."
        } catch {
            guard epoch == moodleAuthEpoch else { return }
            moodleSync.lastError = error.localizedDescription
        }
    }

    func refreshICS() async {
        let urlText = preferences.icsTimetableURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !urlText.isEmpty else {
            icsSyncEpoch += 1
            icsEvents = []
            icsSync = SyncStatus()
            container.cacheStore.remove(key: CacheKey.icsEvents)
            return
        }
        guard !isOffline else {
            icsSync.lastError = HTTPError.networkUnavailable.errorDescription
            return
        }

        let epoch = icsSyncEpoch
        icsSync.isSyncing = true
        icsSync.lastError = nil
        defer { icsSync.isSyncing = false }

        do {
            let previousEvents = icsEvents
            let events = try await container.icsFeedService.fetchEvents(from: urlText)
            guard epoch == icsSyncEpoch else { return }
            let now = Date()
            icsEvents = events
            icsSync.freshness = .fresh(now)
            try? container.cacheStore.save(events, key: CacheKey.icsEvents, syncedAt: now)

            let payloads = SyncChangeDetector.detectCancelledLessons(
                previous: previousEvents,
                current: events,
                schoolWeekdays: preferences.schoolWeekdays,
                preferences: preferences.notifications,
                language: preferences.language,
                minDate: Calendar.current.startOfDay(for: now)
            )
            await scheduleDetectedNotificationsIfEnabled(payloads)
        } catch {
            guard epoch == icsSyncEpoch else { return }
            icsSync.lastError = error.localizedDescription
        }
    }

    func refreshTAMStundenplan() async {
        let feeds = [(preferences.tam.schoolSlug, preferences.tam.stundenplanICSURL, false),
                     (preferences.tam.vocationalSchoolSlug, preferences.tam.vocationalICSURL, true)]
            .filter { !$0.1.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !feeds.isEmpty else { return }
        guard !isOffline else {
            tamSync.lastError = HTTPError.networkUnavailable.errorDescription
            return
        }

        let epoch = tamSyncEpoch
        tamSync.isSyncing = true
        tamSync.lastError = nil
        defer { tamSync.isSyncing = false }

        do {
            let previousEvents = tamStundenplanEvents
            var events = tamStundenplanEvents
            for (slug, url, vocational) in feeds {
                let fetched = try await container.tamIntranetService.fetchStundenplan(icsURL: url)
                let prefix = "tam-\(vocational ? "vocational" : "bms")-\(slug)-"
                events.removeAll { $0.id.hasPrefix(prefix) || $0.id.hasPrefix("tam-\(slug)-") }
                events += TAMIntranetService.scopedEvents(fetched, slug: slug, vocational: vocational)
            }
            guard epoch == tamSyncEpoch else { return }
            let now = Date()
            tamStundenplanEvents = events
            tamSync.freshness = .fresh(now)
            try? container.cacheStore.save(events, key: CacheKey.tamEvents, syncedAt: now)

            let payloads = SyncChangeDetector.detectCancelledLessons(
                previous: previousEvents,
                current: events,
                schoolWeekdays: preferences.schoolWeekdays,
                preferences: preferences.notifications,
                language: preferences.language,
                minDate: Calendar.current.startOfDay(for: now)
            )
            await scheduleDetectedNotificationsIfEnabled(payloads)
        } catch {
            guard epoch == tamSyncEpoch else { return }
            tamSync.lastError = error.localizedDescription
        }
    }

    func loadCourseContents(courseID: Int, forceRefresh: Bool = false) async throws -> [MoodleCourseSection] {
        if !forceRefresh, let cached = moodleSnapshot?.courseContentsByID[courseID], !cached.isEmpty {
            return cached
        }

        let epoch = moodleAuthEpoch
        let sections = try await container.moodleService.fetchCourseContents(courseID: courseID)
        guard epoch == moodleAuthEpoch,
              container.moodleAuthService.currentSession() != nil else {
            return sections
        }
        if let current = moodleSnapshot {
            var updatedContents = current.courseContentsByID
            updatedContents[courseID] = sections
            let updatedSnapshot = MoodleSnapshot(
                siteInfo: current.siteInfo,
                courses: current.courses,
                assignments: current.assignments,
                announcements: current.announcements,
                calendarEvents: current.calendarEvents,
                courseGrades: current.courseGrades,
                courseContentsByID: updatedContents,
                partialWarnings: current.partialWarnings
            )
            moodleSnapshot = updatedSnapshot
            try? container.cacheStore.save(
                updatedSnapshot,
                key: CacheKey.moodleSnapshot,
                syncedAt: moodleSync.lastSyncedAt ?? Date()
            )
        }
        return sections
    }

    func downloadMoodleResource(_ content: MoodleModuleContent) async throws -> URL {
        try await container.moodleService.downloadResource(content)
    }

    // MARK: - Preferences & Cache Management

    func updatePreferences(_ update: (inout DisplayPreferences) -> Void) {
        update(&preferences)
        if let data = try? JSONEncoder().encode(preferences) {
            UserDefaults.standard.set(data, forKey: CacheKey.preferencesDefaultsKey)
        }
    }

    func clearLocalCache() {
        container.cacheStore.clearAll()
        if !extranetConnection.isConnected {
            extranetSnapshot = nil
            extranetSync = SyncStatus()
        }
        if !moodleConnection.isConnected {
            moodleSnapshot = nil
            moodleSync = SyncStatus()
        }
        icsEvents = []
        icsSync = SyncStatus()
        tamStundenplanEvents = []
        tamImportedGrades = []
        tamSync = SyncStatus()
        outlookFeedEventsByID = [:]
        outlookSync = SyncStatus()
        sbbConnections = []
        sbbSync = SyncStatus()
        homeWeather = nil
        workplaceWeather = nil
        weatherSync = SyncStatus()
    }

    // MARK: - Device & Outlook Calendars

    func requestDeviceCalendarAccess() async {
        do {
            _ = try await container.deviceCalendarService.requestFullAccess()
        } catch {
            outlookSync.lastError = error.localizedDescription
        }
        refreshDeviceCalendars()
    }

    func refreshDeviceCalendars() {
        let status = container.deviceCalendarService.authorizationStatus()
        deviceCalendarAuthStatus = status

        guard status == .fullAccess else {
            availableDeviceCalendars = []
            deviceCalendarEvents = []
            return
        }

        let calendars = container.deviceCalendarService.availableCalendars()
        availableDeviceCalendars = calendars

        // On first grant, auto-select Outlook/Exchange calendars if present (so Outlook works out of the box),
        // leaving non-Outlook calendars unselected until the user picks them.
        if !preferences.hasConfiguredDeviceCalendars {
            let outlookIDs = calendars.filter(\.isOutlookSource).map(\.id)
            updatePreferences { prefs in
                prefs.hasConfiguredDeviceCalendars = true
                if !outlookIDs.isEmpty {
                    prefs.selectedDeviceCalendarIDs = outlookIDs
                }
            }
        }

        let selectedIDs = Set(preferences.selectedDeviceCalendarIDs)
        deviceCalendarEvents = container.deviceCalendarService.fetchEvents(calendarIDs: selectedIDs)
    }

    func toggleDeviceCalendar(id: String) {
        updatePreferences { prefs in
            prefs.hasConfiguredDeviceCalendars = true
            if prefs.selectedDeviceCalendarIDs.contains(id) {
                prefs.selectedDeviceCalendarIDs.removeAll { $0 == id }
            } else {
                prefs.selectedDeviceCalendarIDs.append(id)
            }
        }
        refreshDeviceCalendars()
    }

    func refreshOutlookFeeds() async {
        let enabledFeeds = preferences.outlookCalendarFeeds.filter {
            $0.isEnabled && !$0.url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        guard !enabledFeeds.isEmpty else {
            outlookSyncEpoch += 1
            outlookFeedEventsByID = [:]
            outlookSync = SyncStatus()
            container.cacheStore.remove(key: CacheKey.outlookFeedEvents)
            return
        }
        guard !isOffline else {
            outlookSync.lastError = HTTPError.networkUnavailable.errorDescription
            return
        }

        let epoch = outlookSyncEpoch
        outlookSync.isSyncing = true
        outlookSync.lastError = nil
        defer { outlookSync.isSyncing = false }

        var updated: [String: [ICSEvent]] = [:]
        var firstError: String?
        for feed in enabledFeeds {
            do {
                updated[feed.id] = try await container.icsFeedService.fetchEvents(from: feed.url)
            } catch {
                if firstError == nil { firstError = "\(feed.name): \(error.localizedDescription)" }
            }
        }
        guard epoch == outlookSyncEpoch else { return }
        outlookFeedEventsByID = updated
        if let firstError {
            outlookSync.lastError = firstError
        }
        let now = Date()
        if !updated.isEmpty {
            outlookSync.freshness = .fresh(now)
            try? container.cacheStore.save(updated, key: CacheKey.outlookFeedEvents, syncedAt: now)
        }
    }

    // MARK: - SBB Public Transport

    func searchSBBStations(query: String) async -> [SBBStation] {
        guard !isOffline else { return [] }
        return (try? await container.sbbTransportService.searchStations(query: query)) ?? []
    }

    func refreshSBBConnections() async {
        let commute = preferences.commute
        guard commute.mode == .sbbAPI, commute.hasConfiguredRoute else {
            sbbSyncEpoch += 1
            sbbConnections = []
            return
        }
        guard !isOffline else {
            sbbSync.lastError = HTTPError.networkUnavailable.errorDescription
            return
        }

        let epoch = sbbSyncEpoch
        sbbSync.isSyncing = true
        sbbSync.lastError = nil
        defer { sbbSync.isSyncing = false }

        do {
            let previousConnections = sbbConnections
            let connections = try await container.sbbTransportService.fetchConnections(
                from: commute.activeFromStation,
                to: commute.activeToStation,
                time: commute.activeQueryTime,
                isArrivalTime: commute.activeQueryIsArrival,
                limit: 5
            )
            guard epoch == sbbSyncEpoch else { return }
            let now = Date()
            sbbConnections = connections
            sbbSync.freshness = .fresh(now)
            try? container.cacheStore.save(connections, key: CacheKey.sbbConnections, syncedAt: now)

            let payloads = SyncChangeDetector.detectSBBDisruptions(
                previous: previousConnections,
                current: connections,
                preferences: preferences.notifications,
                language: preferences.language
            )
            await scheduleDetectedNotificationsIfEnabled(payloads)
        } catch {
            guard epoch == sbbSyncEpoch else { return }
            sbbSync.lastError = error.localizedDescription
        }
    }

    func swapCommuteDirection() {
        updatePreferences { prefs in
            prefs.commute.reverseDirection.toggle()
        }
        Task { await refreshSBBConnections() }
    }

    func setCommutePeriod(_ period: CommuteLegPeriod) {
        guard preferences.commute.activePeriod != period else { return }
        updatePreferences { prefs in
            prefs.commute.activePeriod = period
        }
        Task { await refreshSBBConnections() }
    }

    func selectBBCCampus(_ campus: BBCCampus) {
        updatePreferences { prefs in
            prefs.commute.selectedCampus = campus
            prefs.commute.workplaceStation = campus.nearestSBBStation
            prefs.weather.workplacePlace = campus.weatherPlace
        }
        Task {
            async let sbbTask: Void = refreshSBBConnections()
            async let weatherTask: Void = refreshWeather()
            _ = await (sbbTask, weatherTask)
        }
    }

    // MARK: - Weather (Open-Meteo)

    func searchWeatherLocations(query: String) async -> [SavedWeatherPlace] {
        guard !isOffline else { return [] }
        return (try? await container.weatherService.searchLocations(query: query, language: preferences.language)) ?? []
    }

    func refreshWeather() async {
        let home = preferences.weather.homePlace
        let work = preferences.weather.workplacePlace
        guard home != nil || work != nil else {
            weatherSyncEpoch += 1
            homeWeather = nil
            workplaceWeather = nil
            return
        }
        guard !isOffline else {
            weatherSync.lastError = HTTPError.networkUnavailable.errorDescription
            return
        }

        let epoch = weatherSyncEpoch
        weatherSync.isSyncing = true
        weatherSync.lastError = nil
        defer { weatherSync.isSyncing = false }

        let now = Date()
        var firstError: Error?

        if let home {
            do {
                let resolvedHome = await resolveCustomWeatherPlaceIfNeeded(home, isHome: true, epoch: epoch)
                let snap = try await container.weatherService.fetchWeather(for: resolvedHome)
                guard epoch == weatherSyncEpoch else { return }
                homeWeather = snap
                try? container.cacheStore.save(snap, key: CacheKey.homeWeather, syncedAt: now)
            } catch {
                firstError = error
            }
        } else {
            homeWeather = nil
            container.cacheStore.remove(key: CacheKey.homeWeather)
        }

        if let work {
            do {
                let resolvedWork = await resolveCustomWeatherPlaceIfNeeded(work, isHome: false, epoch: epoch)
                let snap = try await container.weatherService.fetchWeather(for: resolvedWork)
                guard epoch == weatherSyncEpoch else { return }
                workplaceWeather = snap
                try? container.cacheStore.save(snap, key: CacheKey.workplaceWeather, syncedAt: now)
            } catch {
                if firstError == nil { firstError = error }
            }
        } else {
            workplaceWeather = nil
            container.cacheStore.remove(key: CacheKey.workplaceWeather)
        }

        guard epoch == weatherSyncEpoch else { return }
        if let firstError {
            weatherSync.lastError = firstError.localizedDescription
        }
        if homeWeather != nil || workplaceWeather != nil || firstError == nil {
            weatherSync.freshness = .fresh(now)
        }
    }

    private func resolveCustomWeatherPlaceIfNeeded(_ place: SavedWeatherPlace, isHome: Bool, epoch: Int) async -> SavedWeatherPlace {
        if let campus = BBCCampus.allCases.first(where: { $0.weatherPlace.id == place.id }),
           (place.postalCode != campus.postalCode || place.name != campus.workplaceLabel) {
            let upgraded = campus.weatherPlace
            if epoch == weatherSyncEpoch {
                updatePreferences { prefs in
                    if isHome {
                        prefs.weather.homePlace = upgraded
                    } else {
                        prefs.weather.workplacePlace = upgraded
                    }
                }
            }
            return upgraded
        }

        guard place.id.hasPrefix("custom-") else { return place }
        guard let matches = try? await container.weatherService.searchLocations(query: place.name, language: preferences.language),
              epoch == weatherSyncEpoch,
              let first = matches.first else {
            return place
        }
        var resolved = first
        if resolved.name.caseInsensitiveCompare(place.name) != .orderedSame {
            resolved.name = place.name
        }
        updatePreferences { prefs in
            if isHome {
                prefs.weather.homePlace = resolved
            } else {
                prefs.weather.workplacePlace = resolved
            }
        }
        return resolved
    }

    // MARK: - Web Fallbacks

    func openExtranetGradeBookWeb() {
        let urlString: String
        if let relative = extranetSnapshot?.profile?.gradebookURL, !relative.isEmpty {
            let trimmed = relative.trimmingCharacters(in: .whitespacesAndNewlines)
            let lower = trimmed.lowercased()
            if lower.hasPrefix("https://") || lower.hasPrefix("http://") {
                urlString = trimmed
            } else {
                urlString = "https://extranet.bbcag.ch" + (trimmed.hasPrefix("/") ? trimmed : "/\(trimmed)")
            }
        } else {
            urlString = "https://extranet.bbcag.ch/gradebook/show/my"
        }

        guard let url = URL(string: urlString),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else {
            return
        }
        activeWebDestination = WebFallbackDestination(
            title: "GradeBook",
            sourceLabel: "Extranet Web View",
            url: url
        )
    }

    func openExtranetTimesheetWeb() {
        guard let url = URL(string: "https://extranet.bbcag.ch/timesheet/record") else { return }
        activeWebDestination = WebFallbackDestination(
            title: "Time Recording",
            sourceLabel: "Extranet Web View",
            url: url
        )
    }

    func openExtranetURL(_ pathOrURL: String, title: String) {
        let trimmed = pathOrURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        let resolved = (lower.hasPrefix("https://") || lower.hasPrefix("http://"))
            ? trimmed
            : "https://extranet.bbcag.ch" + (trimmed.hasPrefix("/") ? trimmed : "/\(trimmed)")
        guard let url = URL(string: resolved),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else {
            return
        }
        activeWebDestination = WebFallbackDestination(
            title: title,
            sourceLabel: "Extranet Web View",
            url: url
        )
    }

    func openMoodleWeb(urlString: String, title: String) {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else {
            return
        }
        activeWebDestination = WebFallbackDestination(
            title: title,
            sourceLabel: "Moodle Web View",
            url: url
        )
    }

    // MARK: - Onboarding, Settings, TAM Intranet, Reminders & Notifications

    func openSettings(tab: SettingsTab? = nil) {
        if activeExtranetAuthRequest == nil && extranetConnection == .connecting {
            extranetSignInTask?.cancel()
            extranetSignInTask = nil
            Task { await restoreSessionStates() }
        }
        if let tab {
            selectedSettingsTab = tab
        }
        pendingPostSettingsAction = nil
        isShowingSettingsSheet = true
    }

    func requestExtranetSignInFromSettings() {
        if isShowingSettingsSheet {
            pendingPostSettingsAction = .beginExtranetSignIn
            isShowingSettingsSheet = false
        } else {
            beginExtranetSignIn()
        }
    }

    func requestConnectionSheetFromSettings() {
        if isShowingSettingsSheet {
            pendingPostSettingsAction = .openConnectionSheet
            isShowingSettingsSheet = false
        } else {
            isShowingConnectionSheet = true
        }
    }

    func requestResetAllLocalDataFromSettings() {
        if isShowingSettingsSheet {
            pendingPostSettingsAction = .resetAllLocalData
            isShowingSettingsSheet = false
        } else {
            Task { await resetAllLocalData() }
        }
    }

    func consumePendingSheetAfterSettingsDismiss() {
        guard !isShowingSettingsSheet, let action = pendingPostSettingsAction else { return }
        pendingPostSettingsAction = nil
        switch action {
        case .beginExtranetSignIn:
            beginExtranetSignIn()
        case .openConnectionSheet:
            isShowingConnectionSheet = true
        case .resetAllLocalData:
            Task { await resetAllLocalData() }
        }
    }

    func completeOnboarding() {
        if activeExtranetAuthRequest == nil && extranetConnection == .connecting {
            extranetSignInTask?.cancel()
            extranetSignInTask = nil
            Task { await restoreSessionStates() }
        }
        activeExtranetAuthRequest = nil
        activeWebDestination = nil
        isShowingTAMSyncSheet = false
        updatePreferences { prefs in
            prefs.hasCompletedOnboarding = true
        }
        isShowingOnboarding = false
    }

    func selectTAMSchool(slug: String) {
        let normalized = TAMIntranetService.normalizeSlug(slug)
        updatePreferences { prefs in
            prefs.tam.schoolSlug = normalized
        }
    }

    func openTAMIntranetWeb(section: TAMWebSection = .home) {
        let normalized = TAMIntranetService.normalizeSlug(preferences.tam.schoolSlug)
        guard let destination = container.tamIntranetService.webDestination(
            schoolSlug: normalized,
            section: section,
            language: preferences.language
        ) else { return }
        updatePreferences { prefs in
            prefs.tam.schoolSlug = normalized
            prefs.tam.isConnected = true
        }
        activeWebDestination = destination
    }

    func openTAMLoginAndSync(vocational: Bool = false) {
        tamLoginIsVocational = vocational
        isShowingTAMSyncSheet = true
    }

    func applyTAMSyncResult(_ payload: TAMSyncPayload) {
        let now = Date()
        let previousEvents = tamStundenplanEvents
        let previousGrades = tamImportedGrades

        let vocational = tamLoginIsVocational
        let slug = payload.schoolSlug ?? (vocational ? preferences.tam.vocationalSchoolSlug : preferences.tam.schoolSlug)
        let account = "\(vocational ? "vocational" : "bms")-\(slug)"
        let prefix = "tam-\(account)-"
        if !payload.events.isEmpty {
            tamStundenplanEvents = tamStundenplanEvents.filter { !$0.id.hasPrefix(prefix) && !$0.id.hasPrefix("tam-\(slug)-") }
                + TAMIntranetService.scopedEvents(payload.events, slug: slug, vocational: vocational)
            try? container.cacheStore.save(tamStundenplanEvents, key: CacheKey.tamEvents, syncedAt: now)
        }
        if !payload.grades.isEmpty {
            tamImportedGrades = tamImportedGrades.filter { $0.personID != "tam-\(account)" && $0.personID != "tam-\(slug)" } + payload.grades.map { grade in
                ExtranetGrade(id: "tam-\(account)-\(grade.id)", personID: "tam-\(account)", moduleID: grade.moduleID,
                    gradeBookID: "tam-\(account)", grade: grade.grade, weight: grade.weight,
                    weightDisplay: grade.weightDisplay, semester: grade.semester, comment: grade.comment,
                    createdAt: grade.createdAt, moduleName: grade.moduleName,
                    institutionName: "\(vocational ? "Berufsschule" : "BMS") · \(slug.uppercased())")
            }
            try? container.cacheStore.save(tamImportedGrades, key: CacheKey.tamImportedGrades, syncedAt: now)
        }
        let cleanICS = payload.discoveredICSURL?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        updatePreferences { prefs in
            if vocational {
                prefs.tam.vocationalIsConnected = !payload.events.isEmpty || !payload.grades.isEmpty || !cleanICS.isEmpty
                if !cleanICS.isEmpty { prefs.tam.vocationalICSURL = cleanICS }
            } else {
                prefs.tam.isConnected = !payload.events.isEmpty || !payload.grades.isEmpty || !cleanICS.isEmpty
                if !cleanICS.isEmpty { prefs.tam.stundenplanICSURL = cleanICS }
            }
        }

        tamSync.freshness = .fresh(now)
        tamSync.lastError = nil

        let lessonPayloads = SyncChangeDetector.detectCancelledLessons(
            previous: previousEvents,
            current: tamStundenplanEvents,
            schoolWeekdays: preferences.schoolWeekdays,
            preferences: preferences.notifications,
            language: preferences.language,
            minDate: Calendar.current.startOfDay(for: now)
        )

        var gradePayloads: [LocalNotificationPayload] = []
        if preferences.notifications.isEnabled,
           preferences.notifications.notifyNewGrades,
           !previousGrades.isEmpty {
            let previousIDs = Set(previousGrades.map(\.id))
            for grade in tamImportedGrades where !previousIDs.contains(grade.id) {
                let rawSubject = grade.moduleName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let subject = rawSubject.isEmpty ? grade.moduleID : rawSubject
                let title = preferences.language == .german ? "Neue Note: \(subject)" : "New Grade: \(subject)"
                let formattedGrade = String(format: "%.2f", grade.grade)
                let body = preferences.language == .german
                    ? "Note \(formattedGrade) wurde aus TAM importiert."
                    : "Grade \(formattedGrade) was imported from TAM."
                gradePayloads.append(
                    LocalNotificationPayload(
                        id: "tam-grade-\(grade.id)",
                        category: .newGrade,
                        title: title,
                        body: body
                    )
                )
            }
        }

        let allPayloads = lessonPayloads + gradePayloads
        if !allPayloads.isEmpty {
            Task {
                await scheduleDetectedNotificationsIfEnabled(allPayloads)
            }
        }
        syncNotificationSchedules()
    }

    func disconnectTAMAccount(vocational: Bool) async {
        tamSyncEpoch += 1
        let slug = vocational ? preferences.tam.vocationalSchoolSlug : preferences.tam.schoolSlug
        let account = "tam-\(vocational ? "vocational" : "bms")-\(slug)"
        let dataStore = WKWebsiteDataStore(forIdentifier: UUID(uuidString: vocational
            ? "D9196C5B-79D0-4345-920C-000000000002" : "D9196C5B-79D0-4345-920C-000000000001")!)
        await dataStore.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
        tamStundenplanEvents.removeAll { $0.id.hasPrefix(account + "-") }
        tamImportedGrades.removeAll { $0.personID == account }
        updatePreferences {
            if vocational { $0.tam.vocationalIsConnected = false; $0.tam.vocationalICSURL = "" }
            else { $0.tam.isConnected = false; $0.tam.stundenplanICSURL = "" }
        }
        try? container.cacheStore.save(tamStundenplanEvents, key: CacheKey.tamEvents, syncedAt: Date())
        try? container.cacheStore.save(tamImportedGrades, key: CacheKey.tamImportedGrades, syncedAt: Date())
    }

    func disconnectTAM() async {
        tamSyncEpoch += 1
        await clearTAMCookies()
        tamStundenplanEvents = []
        tamImportedGrades = []
        tamSync = SyncStatus()
        container.cacheStore.remove(key: CacheKey.tamEvents)
        container.cacheStore.remove(key: CacheKey.tamImportedGrades)
        updatePreferences { prefs in
            prefs.tam.isConnected = false
            prefs.tam.stundenplanICSURL = ""
            prefs.tam.vocationalICSURL = ""
            prefs.tam.vocationalIsConnected = false
        }
    }

    func addManualGrade(
        school: SchoolGradeCategory,
        subject: String,
        title: String,
        grade: Double,
        weightDisplay: String,
        date: Date = Date()
    ) {
        let cleanSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanSubject.isEmpty, grade >= 1.0, grade <= 6.0 else { return }

        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawWeight = weightDisplay.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveWeightDisplay = GradeWeight.parse(rawWeight) != nil ? rawWeight : "1"

        let entry = ManualGradeEntry(
            school: school,
            subject: cleanSubject,
            title: cleanTitle,
            grade: grade,
            weightDisplay: effectiveWeightDisplay,
            date: date
        )
        updatePreferences { prefs in
            prefs.manualGrades.append(entry)
        }
    }

    func deleteManualGrade(id: String) {
        let rawID = id.hasPrefix("manual-") ? String(id.dropFirst("manual-".count)) : id
        updatePreferences { prefs in
            prefs.manualGrades.removeAll { $0.id == rawID || "manual-\($0.id)" == id }
        }
    }

    func resetAllLocalData() async {
        extranetSignInTask?.cancel()
        extranetSignInTask = nil
        isExchangingExtranetCode = false
        pendingPostSettingsAction = nil

        extranetAuthEpoch += 1
        moodleAuthEpoch += 1
        tamSyncEpoch += 1
        icsSyncEpoch += 1
        outlookSyncEpoch += 1
        sbbSyncEpoch += 1
        weatherSyncEpoch += 1

        container.backgroundRefreshManager.cancelScheduledRefresh()
        container.cacheStore.clearAll()
        await container.extranetAuthService.logout()
        container.moodleAuthService.logout()
        await clearTAMCookies()

        UserDefaults.standard.removeObject(forKey: CacheKey.preferencesDefaultsKey)
        preferences = DisplayPreferences()

        selectedTab = .dashboard
        extranetConnection = .disconnected
        moodleConnection = .disconnected
        extranetSnapshot = nil
        moodleSnapshot = nil
        icsEvents = []
        tamStundenplanEvents = []
        tamImportedGrades = []
        outlookFeedEventsByID = [:]
        availableDeviceCalendars = []
        deviceCalendarEvents = []
        sbbConnections = []
        homeWeather = nil
        workplaceWeather = nil

        extranetSync = SyncStatus()
        moodleSync = SyncStatus()
        icsSync = SyncStatus()
        tamSync = SyncStatus()
        outlookSync = SyncStatus()
        sbbSync = SyncStatus()
        weatherSync = SyncStatus()

        activeExtranetAuthRequest = nil
        activeWebDestination = nil
        isShowingConnectionSheet = false
        isShowingTAMSyncSheet = false
        isShowingSettingsSheet = false
        selectedSettingsTab = .overview

        await container.notificationManager.syncScheduledNotifications(preferences: preferences)
        notificationAuthGranted = await container.notificationManager.checkAuthorizationStatus()
        isShowingOnboarding = true
    }

    private func clearTAMCookies() async {
        let stores = container.tamWebSessionIDs.isEmpty ? [] :
            [WKWebsiteDataStore.default()] + container.tamWebSessionIDs.map { WKWebsiteDataStore(forIdentifier: $0) }
        for dataStore in stores {
            let cookies = await dataStore.httpCookieStore.allCookies()
            for cookie in cookies where cookie.domain.lowercased().contains("tam.ch") {
                await dataStore.httpCookieStore.deleteCookie(cookie)
            }
            let records = await dataStore.dataRecords(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes())
            let tamRecords = records.filter { $0.displayName.lowercased().contains("tam.ch") }
            if !tamRecords.isEmpty {
                await dataStore.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), for: tamRecords)
            }
        }
    }

    func addReminder(
        title: String,
        notes: String? = nil,
        dueDate: Date,
        subject: String? = nil,
        notify: Bool = true
    ) {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return }
        let cleanNotes = notes?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanSubject = subject?.trimmingCharacters(in: .whitespacesAndNewlines)
        let reminder = PersonalReminder(
            title: cleanTitle,
            notes: cleanNotes?.isEmpty == true ? nil : cleanNotes,
            dueDate: dueDate,
            isCompleted: false,
            notifyAtDeadline: notify,
            subject: cleanSubject?.isEmpty == true ? nil : cleanSubject
        )
        updatePreferences { prefs in
            prefs.reminders.append(reminder)
            prefs.reminders.sort { $0.dueDate < $1.dueDate }
        }
        syncNotificationSchedules()
    }

    func toggleReminderCompletion(id: String) {
        updatePreferences { prefs in
            guard let index = prefs.reminders.firstIndex(where: { $0.id == id }) else { return }
            prefs.reminders[index].isCompleted.toggle()
        }
        syncNotificationSchedules()
    }

    func deleteReminder(id: String) {
        updatePreferences { prefs in
            prefs.reminders.removeAll { $0.id == id }
        }
        syncNotificationSchedules()
    }

    func requestNotificationPermission() async {
        let granted = await container.notificationManager.requestAuthorization()
        notificationAuthGranted = granted
        if granted {
            updatePreferences { prefs in
                prefs.notifications.isEnabled = true
            }
            syncNotificationSchedules()
        }
        scheduleBackgroundRefreshIfNeeded()
    }

    func syncNotificationSchedules() {
        let snapshotPrefs = preferences
        let manager = container.notificationManager
        Task {
            await manager.syncScheduledNotifications(preferences: snapshotPrefs)
        }
        scheduleBackgroundRefreshIfNeeded()
    }

    @MainActor
    func scheduleBackgroundRefreshIfNeeded() {
        container.backgroundRefreshManager.scheduleNextRefresh(
            preferences: preferences,
            notificationAuthGranted: notificationAuthGranted
        )
    }

    private func scheduleDetectedNotificationsIfEnabled(_ payloads: [LocalNotificationPayload]) async {
        guard preferences.notifications.isEnabled, !payloads.isEmpty else { return }
        if !notificationAuthGranted {
            notificationAuthGranted = await container.notificationManager.checkAuthorizationStatus()
        }
        guard notificationAuthGranted else { return }
        await container.notificationManager.scheduleImmediateNotifications(payloads)
    }

    // MARK: - Network Reachability

    private func startNetworkMonitor() {
        pathMonitor.pathUpdateHandler = { [weak store = self] path in
            let offline = path.status != .satisfied
            Task { @MainActor in
                guard let self = store, self.isOffline != offline else { return }
                let wasOffline = self.isOffline
                self.isOffline = offline
                if wasOffline && !offline && self.hasBootstrapped && !self.isShowingOnboarding {
                    await self.refreshAll(manual: false)
                }
            }
        }
        pathMonitor.start(queue: monitorQueue)
    }
}
