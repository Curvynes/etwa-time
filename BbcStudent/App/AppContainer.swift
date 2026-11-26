import Foundation

/// Composition root assembling on-device Keychain, local cache, networking, and BBCAG platform services.
final class AppContainer: @unchecked Sendable {
    let keychain: KeychainStoring
    let cacheStore: LocalCacheStore
    let httpClient: HTTPClient
    let tamWebSessionIDs: [UUID]

    let extranetAuthService: ExtranetAuthService
    let extranetAPIClient: ExtranetAPIClient
    let extranetService: ExtranetService

    let moodleAuthService: MoodleAuthService
    let moodleAPIClient: MoodleAPIClient
    let moodleService: MoodleService

    let icsFeedService: ICSFeedService
    let tamIntranetService: TAMIntranetService
    let deviceCalendarService: DeviceCalendarService
    let sbbTransportService: SBBTransportService
    let weatherService: OpenMeteoWeatherService
    let notificationManager: NotificationManager
    let backgroundRefreshManager: BackgroundRefreshManager

    init(
        keychain: KeychainStoring = KeychainStore(),
        cacheStore: LocalCacheStore = LocalCacheStore(),
        httpClient: HTTPClient = HTTPClient(),
        tamWebSessionIDs: [UUID] = [
            UUID(uuidString: "D9196C5B-79D0-4345-920C-000000000001")!,
            UUID(uuidString: "D9196C5B-79D0-4345-920C-000000000002")!
        ]
    ) {
        self.keychain = keychain
        self.cacheStore = cacheStore
        self.httpClient = httpClient
        self.tamWebSessionIDs = tamWebSessionIDs

        let extAuth = ExtranetAuthService(httpClient: httpClient, keychain: keychain)
        let extAPI = ExtranetAPIClient(httpClient: httpClient, authService: extAuth)
        let extService = ExtranetService(apiClient: extAPI, authService: extAuth)
        self.extranetAuthService = extAuth
        self.extranetAPIClient = extAPI
        self.extranetService = extService

        let moodleAuth = MoodleAuthService(httpClient: httpClient, keychain: keychain)
        let moodleAPI = MoodleAPIClient(httpClient: httpClient, authService: moodleAuth)
        self.moodleAuthService = moodleAuth
        self.moodleAPIClient = moodleAPI
        self.moodleService = MoodleService(apiClient: moodleAPI, authService: moodleAuth)

        let icsService = ICSFeedService(httpClient: httpClient)
        let tamService = TAMIntranetService(icsFeedService: icsService)
        let sbbService = SBBTransportService(httpClient: httpClient)
        let notifManager = NotificationManager()
        self.icsFeedService = icsService
        self.tamIntranetService = tamService
        self.deviceCalendarService = DeviceCalendarService()
        self.sbbTransportService = sbbService
        self.weatherService = OpenMeteoWeatherService(httpClient: httpClient)
        self.notificationManager = notifManager
        self.backgroundRefreshManager = BackgroundRefreshManager(
            cacheStore: cacheStore,
            extranetAuthService: extAuth,
            extranetService: extService,
            icsFeedService: icsService,
            tamIntranetService: tamService,
            sbbTransportService: sbbService,
            notificationManager: notifManager
        )
    }
}
