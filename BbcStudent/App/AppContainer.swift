import Foundation

/// Composition root assembling on-device Keychain, local cache, networking, and BBCAG platform services.
final class AppContainer: @unchecked Sendable {
    let keychain: KeychainStoring
    let cacheStore: LocalCacheStore
    let httpClient: HTTPClient

    let extranetAuthService: ExtranetAuthService
    let extranetAPIClient: ExtranetAPIClient
    let extranetService: ExtranetService

    let moodleAuthService: MoodleAuthService
    let moodleAPIClient: MoodleAPIClient
    let moodleService: MoodleService

    let icsFeedService: ICSFeedService
    let deviceCalendarService: DeviceCalendarService
    let sbbTransportService: SBBTransportService
    let weatherService: OpenMeteoWeatherService

    init(
        keychain: KeychainStoring = KeychainStore(),
        cacheStore: LocalCacheStore = LocalCacheStore(),
        httpClient: HTTPClient = HTTPClient()
    ) {
        self.keychain = keychain
        self.cacheStore = cacheStore
        self.httpClient = httpClient

        let extAuth = ExtranetAuthService(httpClient: httpClient, keychain: keychain)
        let extAPI = ExtranetAPIClient(httpClient: httpClient, authService: extAuth)
        self.extranetAuthService = extAuth
        self.extranetAPIClient = extAPI
        self.extranetService = ExtranetService(apiClient: extAPI, authService: extAuth)

        let moodleAuth = MoodleAuthService(httpClient: httpClient, keychain: keychain)
        let moodleAPI = MoodleAPIClient(httpClient: httpClient, authService: moodleAuth)
        self.moodleAuthService = moodleAuth
        self.moodleAPIClient = moodleAPI
        self.moodleService = MoodleService(apiClient: moodleAPI, authService: moodleAuth)

        self.icsFeedService = ICSFeedService(httpClient: httpClient)
        self.deviceCalendarService = DeviceCalendarService()
        self.sbbTransportService = SBBTransportService(httpClient: httpClient)
        self.weatherService = OpenMeteoWeatherService(httpClient: httpClient)
    }
}
