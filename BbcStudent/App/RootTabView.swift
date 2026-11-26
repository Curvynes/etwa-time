import SwiftUI

/// Primary native 5-tab iPhone navigation bar (`Dashboard`, `Grades`, `Hours`, `Calendar`, `Courses`)
/// with a persistent top-right Settings toolbar trigger on every root tab.
struct RootTabView: View {
    @Bindable var store: AppStore

    private var l10n: L10n {
        L10n(store.preferences.language)
    }

    var body: some View {
        TabView(selection: $store.selectedTab) {
            NavigationStack {
                DashboardView(store: store)
                    .bbcRootToolbar(store: store)
            }
            .tabItem {
                Label(l10n.tabDashboard, systemImage: AppTab.dashboard.systemImage)
            }
            .tag(AppTab.dashboard)

            NavigationStack {
                GradesView(store: store)
                    .bbcRootToolbar(store: store)
            }
            .tabItem {
                Label(l10n.tabGrades, systemImage: AppTab.grades.systemImage)
            }
            .tag(AppTab.grades)

            NavigationStack {
                WorkingHoursView(store: store)
                    .bbcRootToolbar(store: store)
            }
            .tabItem {
                Label(l10n.tabHours, systemImage: AppTab.hours.systemImage)
            }
            .tag(AppTab.hours)

            NavigationStack {
                CalendarView(store: store)
                    .bbcRootToolbar(store: store)
            }
            .tabItem {
                Label(l10n.tabCalendar, systemImage: AppTab.calendar.systemImage)
            }
            .tag(AppTab.calendar)

            NavigationStack {
                CoursesListView(store: store)
                    .bbcRootToolbar(store: store)
            }
            .tabItem {
                Label(l10n.tabCourses, systemImage: AppTab.courses.systemImage)
            }
            .tag(AppTab.courses)
        }
        .tint(BBCTheme.Colors.brandPrimary)
        .preferredColorScheme(store.preferredColorScheme)
        .environment(\.locale, store.preferences.language.locale)
        .task {
            await store.bootstrap()
        }
        .sheet(isPresented: $store.isShowingConnectionSheet) {
            ConnectionSetupSheet(store: store)
                .tint(BBCTheme.Colors.brandPrimary)
        }
        .sheet(isPresented: $store.isShowingSettingsSheet, onDismiss: {
            store.consumePendingSheetAfterSettingsDismiss()
        }) {
            NavigationStack {
                SettingsView(store: store)
            }
            .tint(BBCTheme.Colors.brandPrimary)
        }
        .sheet(isPresented: rootTAMSyncBinding) {
            TAMLoginAndSyncSheet(store: store)
                .tint(BBCTheme.Colors.brandPrimary)
        }
        .sheet(item: rootExtranetRequestBinding, onDismiss: {
            store.handleExtranetOAuthSheetDismissed()
        }) { request in
            ExtranetOAuthSheet(store: store, request: request)
        }
        .sheet(item: rootWebDestinationBinding) { destination in
            AuthenticatedWebViewSheet(destination: destination, doneTitle: l10n.done, retryTitle: l10n.retry)
        }
        .fullScreenCover(isPresented: $store.isShowingOnboarding) {
            OnboardingView(store: store)
        }
    }

    private var isPresentingChildModal: Bool {
        store.isShowingOnboarding || store.isShowingSettingsSheet || store.isShowingConnectionSheet
    }

    private var rootExtranetRequestBinding: Binding<ExtranetAuthorizationRequest?> {
        Binding(
            get: { isPresentingChildModal ? nil : store.activeExtranetAuthRequest },
            set: { newValue in
                if !isPresentingChildModal {
                    store.activeExtranetAuthRequest = newValue
                }
            }
        )
    }

    private var rootWebDestinationBinding: Binding<WebFallbackDestination?> {
        Binding(
            get: {
                isPresentingChildModal
                    ? nil
                    : store.activeWebDestination
            },
            set: { newValue in
                if !isPresentingChildModal {
                    store.activeWebDestination = newValue
                }
            }
        )
    }

    private var rootTAMSyncBinding: Binding<Bool> {
        Binding(
            get: {
                isPresentingChildModal
                    ? false
                    : store.isShowingTAMSyncSheet
            },
            set: { newValue in
                if !isPresentingChildModal {
                    store.isShowingTAMSyncSheet = newValue
                }
            }
        )
    }
}

/// Shared Extranet OAuth presentation sheet reused by both RootTabView and OnboardingView.
struct ExtranetOAuthSheet: View {
    @Bindable var store: AppStore
    let request: ExtranetAuthorizationRequest

    private var l10n: L10n {
        L10n(store.preferences.language)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: BBCTheme.Spacing.xs) {
                    SourceBadge(.extranet)
                    Text(store.preferences.language == .german ? "Anmeldung über offizielles Bbc-Extranet OAuth" : "Sign in via official BBCAG Extranet OAuth")
                        .font(BBCTypography.caption)
                        .foregroundStyle(BBCTheme.Colors.inkSecondary)
                    Spacer()
                }
                .padding(.horizontal, BBCTheme.Spacing.md)
                .padding(.vertical, BBCTheme.Spacing.xs)
                .background(BBCTheme.Colors.surfaceSubtle)

                HairlineDivider()

                ExtranetOAuthWebView(request: request) { result in
                    store.handleExtranetOAuthCallback(result: result, request: request)
                }
            }
            .navigationTitle("BBCAG Extranet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(l10n.cancel) {
                        store.cancelExtranetSignIn()
                    }
                    .font(BBCTypography.controlLabel)
                }
            }
        }
    }
}

private struct BBCRootToolbarModifier: ViewModifier {
    @Bindable var store: AppStore

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if store.isAnySyncing {
                        ProgressView()
                            .controlSize(.small)
                    }

                    Button {
                        store.openSettings()
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 16, weight: .medium))
                    }
                    .accessibilityLabel(L10n(store.preferences.language).navSettings)
                }
            }
    }
}

extension View {
    func bbcRootToolbar(store: AppStore) -> some View {
        modifier(BBCRootToolbarModifier(store: store))
    }
}
