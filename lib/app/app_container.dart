import '../data/data.dart';

/// Composition root assembling secure token storage, local JSON cache, preferences,
/// networking, platform channel bridges, and BBCAG platform services.
class AppContainer {
  AppContainer({
    this.enablePlatformChannels = true,
    SecureTokenStoring? tokenStore,
    LocalCredentialStore? localCredentialStore,
    LocalCacheStore? cacheStore,
    PreferencesStoring? preferencesStore,
    HttpClient? httpClient,
    NativeSystemBridge? systemBridge,
    ExtranetAuthService? extranetAuthService,
    ExtranetAPIClient? extranetAPIClient,
    ExtranetService? extranetService,
    MoodleAuthService? moodleAuthService,
    MoodleAPIClient? moodleAPIClient,
    FileDownloadService? fileDownloadService,
    MoodleService? moodleService,
    ICSFeedService? icsFeedService,
    TAMIntranetService? tamIntranetService,
    DeviceCalendarService? deviceCalendarService,
    SBBTransportService? sbbTransportService,
    WeatherService? weatherService,
    NotificationManager? notificationManager,
    BackgroundRefreshManager? backgroundRefreshManager,
    AppUpdateService? appUpdateService,
    int? Function()? backgroundCallbackHandleResolver,
    List<String>? tamWebProfiles,
  }) : tamWebProfiles = tamWebProfiles ??
            const [
              TAMIntranetService.bmsWebProfileName,
              TAMIntranetService.vocationalWebProfileName,
            ] {
    this.tokenStore = tokenStore ??
        SecureTokenStore(enablePlatformChannels: enablePlatformChannels);
    this.localCredentialStore =
        localCredentialStore ?? LocalCredentialStore(this.tokenStore);
    this.cacheStore = cacheStore ??
        LocalCacheStore(enablePlatformChannels: enablePlatformChannels);
    this.preferencesStore = preferencesStore ??
        PreferencesStore(enablePlatformChannels: enablePlatformChannels);
    this.httpClient = httpClient ?? HttpClient();
    this.systemBridge = systemBridge ??
        NativeSystemBridge(enablePlatformChannels: enablePlatformChannels);

    this.extranetAuthService = extranetAuthService ??
        ExtranetAuthService(
          httpClient: this.httpClient,
          tokenStore: this.tokenStore,
          systemBridge: this.systemBridge,
        );
    this.extranetAPIClient = extranetAPIClient ??
        ExtranetAPIClient(
          httpClient: this.httpClient,
          authService: this.extranetAuthService,
        );
    this.extranetService = extranetService ??
        ExtranetService(
          apiClient: this.extranetAPIClient,
          authService: this.extranetAuthService,
        );

    this.moodleAuthService = moodleAuthService ??
        MoodleAuthService(
          httpClient: this.httpClient,
          tokenStore: this.tokenStore,
          systemBridge: this.systemBridge,
        );
    this.moodleAPIClient = moodleAPIClient ??
        MoodleAPIClient(
          httpClient: this.httpClient,
          authService: this.moodleAuthService,
        );
    this.fileDownloadService = fileDownloadService ??
        FileDownloadService(
          httpClient: this.httpClient,
          enablePlatformChannels: enablePlatformChannels,
        );
    this.moodleService = moodleService ??
        MoodleService(
          apiClient: this.moodleAPIClient,
          authService: this.moodleAuthService,
          fileDownloadService: this.fileDownloadService,
        );

    this.icsFeedService = icsFeedService ??
        ICSFeedService(httpClient: this.httpClient);
    this.tamIntranetService = tamIntranetService ??
        TAMIntranetService(
          icsFeedService: this.icsFeedService,
          httpClient: this.httpClient,
        );
    this.deviceCalendarService = deviceCalendarService ??
        DeviceCalendarService(enablePlatformChannels: enablePlatformChannels);
    this.sbbTransportService = sbbTransportService ??
        SBBTransportService(httpClient: this.httpClient);
    this.weatherService = weatherService ??
        WeatherService(httpClient: this.httpClient);
    this.notificationManager = notificationManager ??
        NotificationManager(enablePlatformChannels: enablePlatformChannels);
    this.backgroundRefreshManager = backgroundRefreshManager ??
        BackgroundRefreshManager(
          cacheStore: this.cacheStore,
          preferencesStore: this.preferencesStore,
          extranetAuthService: this.extranetAuthService,
          extranetService: this.extranetService,
          icsFeedService: this.icsFeedService,
          tamIntranetService: this.tamIntranetService,
          sbbTransportService: this.sbbTransportService,
          notificationManager: this.notificationManager,
          systemBridge: this.systemBridge,
          enablePlatformChannels: enablePlatformChannels,
          callbackHandleResolver: backgroundCallbackHandleResolver,
        );
    this.appUpdateService = appUpdateService ??
        AppUpdateService(
          systemBridge: this.systemBridge,
          enablePlatformChannels: enablePlatformChannels,
        );
  }

  final bool enablePlatformChannels;
  final List<String> tamWebProfiles;

  late final SecureTokenStoring tokenStore;
  late final LocalCredentialStore localCredentialStore;
  late final LocalCacheStore cacheStore;
  late final PreferencesStoring preferencesStore;
  late final HttpClient httpClient;
  late final NativeSystemBridge systemBridge;

  late final ExtranetAuthService extranetAuthService;
  late final ExtranetAPIClient extranetAPIClient;
  late final ExtranetService extranetService;

  late final MoodleAuthService moodleAuthService;
  late final MoodleAPIClient moodleAPIClient;
  late final FileDownloadService fileDownloadService;
  late final MoodleService moodleService;

  late final ICSFeedService icsFeedService;
  late final TAMIntranetService tamIntranetService;
  late final DeviceCalendarService deviceCalendarService;
  late final SBBTransportService sbbTransportService;
  late final WeatherService weatherService;
  late final NotificationManager notificationManager;
  late final BackgroundRefreshManager backgroundRefreshManager;
  late final AppUpdateService appUpdateService;

  void dispose() {
    appUpdateService.dispose();
    httpClient.close();
  }
}
