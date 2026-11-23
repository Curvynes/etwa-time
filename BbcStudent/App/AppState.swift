import EventKit
import Foundation
import Network
import Observation
import SwiftUI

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

/// Central observable store coordinating platform sessions, offline caching, reachability, and synchronization.
@Observable
@MainActor
final class AppStore {
    private enum CacheKey {
        static let extranetSnapshot = "extranet_snapshot_v1"
        static let moodleSnapshot = "moodle_snapshot_v1"
        static let icsEvents = "ics_events_v1"
        static let outlookFeedEvents = "outlook_feed_events_v1"
        static let sbbConnections = "sbb_connections_v1"
        static let homeWeather = "home_weather_v1"
        static let workplaceWeather = "workplace_weather_v1"
        static let preferencesDefaultsKey = "ch.bbcag.student.displayPreferences.v1"
    }

    let container: AppContainer

    var selectedTab: AppTab = .dashboard
    var preferences: DisplayPreferences

    var extranetConnection: PlatformConnectionState = .disconnected
    var moodleConnection: PlatformConnectionState = .disconnected

    var extranetSnapshot: ExtranetDashboardSnapshot?
    var moodleSnapshot: MoodleSnapshot?
    var icsEvents: [ICSEvent] = []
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
    var outlookSync = SyncStatus()
    var sbbSync = SyncStatus()
    var weatherSync = SyncStatus()

    var isOffline = false

    // Presentation sheets
    var activeExtranetAuthRequest: ExtranetAuthorizationRequest?
    var isShowingConnectionSheet = false
    var isShowingSettingsSheet = false
    var activeWebDestination: WebFallbackDestination?

    private let pathMonitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "ch.bbcag.student.networkMonitor")
    private var hasBootstrapped = false

    init(container: AppContainer = AppContainer()) {
        self.container = container
        if let data = UserDefaults.standard.data(forKey: CacheKey.preferencesDefaultsKey),
           let decoded = try? JSONDecoder().decode(DisplayPreferences.self, from: data) {
            self.preferences = decoded
        } else {
            self.preferences = DisplayPreferences()
        }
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

    var isAnySyncing: Bool {
        extranetSync.isSyncing || moodleSync.isSyncing || icsSync.isSyncing
    }

    var lastOverallSyncDate: Date? {
        [extranetSync.lastSyncedAt, moodleSync.lastSyncedAt, icsSync.lastSyncedAt]
            .compactMap { $0 }
            .max()
    }

    var isDisplayingAnyCachedData: Bool {
        (extranetSnapshot != nil && extranetSync.freshness.isCached)
            || (moodleSnapshot != nil && moodleSync.freshness.isCached)
            || (!icsEvents.isEmpty && icsSync.freshness.isCached)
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
            manualExams: preferences.manualExams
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
        Task {
            extranetConnection = .connecting
            await container.extranetAuthService.refreshRuntimeConfigIfPossible()
            do {
                activeExtranetAuthRequest = try await container.extranetAuthService.buildAuthorizationRequest()
            } catch {
                extranetConnection = .error(error.localizedDescription)
            }
        }
    }

    func handleExtranetOAuthCallback(
        result: Result<(code: String, state: String?), Error>,
        request: ExtranetAuthorizationRequest
    ) {
        activeExtranetAuthRequest = nil

        switch result {
        case .failure(let error):
            extranetConnection = .error(error.localizedDescription)
        case .success(let callback):
            Task {
                extranetConnection = .connecting
                do {
                    let token = try await container.extranetAuthService.exchangeAuthorizationCode(
                        callback.code,
                        receivedState: callback.state,
                        request: request
                    )
                    let label = token.claims?.name ?? token.claims?.email ?? "Extranet Account"
                    extranetConnection = .connected(accountLabel: label)
                    await refreshExtranet()
                } catch {
                    extranetConnection = .error(error.localizedDescription)
                }
            }
        }
    }

    func cancelExtranetSignIn() {
        activeExtranetAuthRequest = nil
        Task { await restoreSessionStates() }
    }

    func signInMoodleWithSSO() async {
        moodleConnection = .connecting
        do {
            let session = try await container.moodleAuthService.signInWithSSO()
            moodleConnection = .connected(accountLabel: session.displayLabel)
            await refreshMoodle()
        } catch MoodleAuthError.userCancelled {
            await restoreSessionStates()
        } catch {
            moodleConnection = .error(error.localizedDescription)
        }
    }

    func signInMoodleWithCredentials(username: String, password: String) async {
        moodleConnection = .connecting
        do {
            let session = try await container.moodleAuthService.signInWithCredentials(
                username: username,
                password: password
            )
            moodleConnection = .connected(accountLabel: session.displayLabel)
            await refreshMoodle()
        } catch {
            moodleConnection = .error(error.localizedDescription)
        }
    }

    func logoutExtranet() async {
        await container.extranetAuthService.logout()
        extranetConnection = .disconnected
        extranetSnapshot = nil
        extranetSync = SyncStatus()
        container.cacheStore.remove(key: CacheKey.extranetSnapshot)
    }

    func logoutMoodle() {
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
    }

    func refreshExtranet() async {
        guard await container.extranetAuthService.currentToken() != nil else {
            extranetConnection = .disconnected
            return
        }
        guard !isOffline else {
            extranetSync.lastError = HTTPError.networkUnavailable.errorDescription
            return
        }

        extranetSync.isSyncing = true
        extranetSync.lastError = nil
        defer { extranetSync.isSyncing = false }

        do {
            let snapshot = try await container.extranetService.fetchSnapshot()
            let now = Date()
            extranetSnapshot = snapshot
            extranetSync.freshness = .fresh(now)

            if let fullName = snapshot.profile?.fullName, !fullName.isEmpty {
                extranetConnection = .connected(accountLabel: fullName)
            }
            try? container.cacheStore.save(snapshot, key: CacheKey.extranetSnapshot, syncedAt: now)
        } catch HTTPError.unauthorized {
            extranetConnection = .sessionExpired
            extranetSync.lastError = "Extranet session expired. Please sign in again."
        } catch ExtranetAuthError.missingRefreshToken {
            extranetConnection = .sessionExpired
            extranetSync.lastError = ExtranetAuthError.missingRefreshToken.errorDescription
        } catch {
            extranetSync.lastError = error.localizedDescription
        }
    }

    func refreshMoodle() async {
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
            let now = Date()
            moodleSnapshot = snapshot
            moodleSync.freshness = .fresh(now)

            if let fullName = snapshot.siteInfo?.fullName, !fullName.isEmpty {
                moodleConnection = .connected(accountLabel: fullName)
            }
            try? container.cacheStore.save(snapshot, key: CacheKey.moodleSnapshot, syncedAt: now)
        } catch HTTPError.unauthorized {
            moodleConnection = .sessionExpired
            moodleSync.lastError = "Moodle session expired. Please sign in again."
        } catch {
            moodleSync.lastError = error.localizedDescription
        }
    }

    func refreshICS() async {
        let urlText = preferences.icsTimetableURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !urlText.isEmpty else {
            icsEvents = []
            icsSync = SyncStatus()
            container.cacheStore.remove(key: CacheKey.icsEvents)
            return
        }
        guard !isOffline else {
            icsSync.lastError = HTTPError.networkUnavailable.errorDescription
            return
        }

        icsSync.isSyncing = true
        icsSync.lastError = nil
        defer { icsSync.isSyncing = false }

        do {
            let events = try await container.icsFeedService.fetchEvents(from: urlText)
            let now = Date()
            icsEvents = events
            icsSync.freshness = .fresh(now)
            try? container.cacheStore.save(events, key: CacheKey.icsEvents, syncedAt: now)
        } catch {
            icsSync.lastError = error.localizedDescription
        }
    }

    func loadCourseContents(courseID: Int, forceRefresh: Bool = false) async throws -> [MoodleCourseSection] {
        if !forceRefresh, let cached = moodleSnapshot?.courseContentsByID[courseID], !cached.isEmpty {
            return cached
        }

        let sections = try await container.moodleService.fetchCourseContents(courseID: courseID)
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
            outlookFeedEventsByID = [:]
            outlookSync = SyncStatus()
            container.cacheStore.remove(key: CacheKey.outlookFeedEvents)
            return
        }
        guard !isOffline else {
            outlookSync.lastError = HTTPError.networkUnavailable.errorDescription
            return
        }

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
            sbbConnections = []
            return
        }
        guard !isOffline else {
            sbbSync.lastError = HTTPError.networkUnavailable.errorDescription
            return
        }

        sbbSync.isSyncing = true
        sbbSync.lastError = nil
        defer { sbbSync.isSyncing = false }

        do {
            let connections = try await container.sbbTransportService.fetchConnections(
                from: commute.activeFromStation,
                to: commute.activeToStation,
                time: commute.activeQueryTime,
                isArrivalTime: commute.activeQueryIsArrival,
                limit: 5
            )
            let now = Date()
            sbbConnections = connections
            sbbSync.freshness = .fresh(now)
            try? container.cacheStore.save(connections, key: CacheKey.sbbConnections, syncedAt: now)
        } catch {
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
            homeWeather = nil
            workplaceWeather = nil
            return
        }
        guard !isOffline else {
            weatherSync.lastError = HTTPError.networkUnavailable.errorDescription
            return
        }

        weatherSync.isSyncing = true
        weatherSync.lastError = nil
        defer { weatherSync.isSyncing = false }

        do {
            let now = Date()
            if let home {
                let snap = try await container.weatherService.fetchWeather(for: home)
                homeWeather = snap
                try? container.cacheStore.save(snap, key: CacheKey.homeWeather, syncedAt: now)
            } else {
                homeWeather = nil
                container.cacheStore.remove(key: CacheKey.homeWeather)
            }

            if let work {
                let snap = try await container.weatherService.fetchWeather(for: work)
                workplaceWeather = snap
                try? container.cacheStore.save(snap, key: CacheKey.workplaceWeather, syncedAt: now)
            } else {
                workplaceWeather = nil
                container.cacheStore.remove(key: CacheKey.workplaceWeather)
            }
            weatherSync.freshness = .fresh(now)
        } catch {
            weatherSync.lastError = error.localizedDescription
        }
    }

    // MARK: - Web Fallbacks

    func openExtranetGradeBookWeb() {
        let urlString: String
        if let relative = extranetSnapshot?.profile?.gradebookURL, !relative.isEmpty {
            if relative.hasPrefix("http") {
                urlString = relative
            } else {
                urlString = "https://extranet.bbcag.ch" + (relative.hasPrefix("/") ? relative : "/\(relative)")
            }
        } else {
            urlString = "https://extranet.bbcag.ch/gradebook/show/my"
        }

        guard let url = URL(string: urlString) else { return }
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
        let resolved = pathOrURL.hasPrefix("http")
            ? pathOrURL
            : "https://extranet.bbcag.ch" + (pathOrURL.hasPrefix("/") ? pathOrURL : "/\(pathOrURL)")
        guard let url = URL(string: resolved) else { return }
        activeWebDestination = WebFallbackDestination(
            title: title,
            sourceLabel: "Extranet Web View",
            url: url
        )
    }

    func openMoodleWeb(urlString: String, title: String) {
        guard let url = URL(string: urlString) else { return }
        activeWebDestination = WebFallbackDestination(
            title: title,
            sourceLabel: "Moodle Web View",
            url: url
        )
    }

    // MARK: - Network Reachability

    private func startNetworkMonitor() {
        pathMonitor.pathUpdateHandler = { [weak self] path in
            let offline = path.status != .satisfied
            Task { @MainActor in
                self?.isOffline = offline
            }
        }
        pathMonitor.start(queue: monitorQueue)
    }
}
