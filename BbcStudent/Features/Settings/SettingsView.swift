import EventKit
import SwiftUI
import UIKit

/// Unified 4-tab Editorial Settings sheet (`Overview`, `Connections`, `Notifications`, `General`).
struct SettingsView: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var icsURLDraft: String
    @State private var tamSlugDraft: String
    @State private var tamICSURLDraft: String
    @State private var newOutlookFeedName = ""
    @State private var newOutlookFeedURL = ""
    @State private var showLogoutAllConfirm = false
    @State private var showResetAllDataConfirm = false

    init(store: AppStore) {
        self.store = store
        self._icsURLDraft = State(initialValue: store.preferences.icsTimetableURL)
        self._tamSlugDraft = State(initialValue: store.preferences.tam.schoolSlug)
        self._tamICSURLDraft = State(initialValue: store.preferences.tam.stundenplanICSURL)
    }

    private var l10n: L10n {
        L10n(store.preferences.language)
    }

    private var appVersionText: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    var body: some View {
        VStack(spacing: 0) {
            settingsTabBar
            HairlineDivider()
            tabContent
        }
        .background(BBCTheme.Colors.canvas)
        .tint(BBCTheme.Colors.brandPrimary)
        .navigationTitle(l10n.navSettings)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(l10n.done) { dismiss() }
                    .font(BBCTypography.controlLabel)
            }
        }
        .confirmationDialog(
            store.preferences.language == .german
                ? "Von allen Konten abmelden und Cache leeren?"
                : "Sign out of all accounts and clear cached data?",
            isPresented: $showLogoutAllConfirm,
            titleVisibility: .visible
        ) {
            Button(l10n.signOutAll) {
                Task { await store.logoutAll() }
            }
            Button(l10n.cancel, role: .cancel) {}
        }
        .confirmationDialog(
            l10n.resetAllLocalDataConfirm,
            isPresented: $showResetAllDataConfirm,
            titleVisibility: .visible
        ) {
            Button(l10n.resetAllLocalDataButton, role: .destructive) {
                store.requestResetAllLocalDataFromSettings()
            }
            Button(l10n.cancel, role: .cancel) {}
        }
        .sheet(isPresented: settingsTAMSyncBinding) {
            TAMLoginAndSyncSheet(store: store)
                .tint(BBCTheme.Colors.brandPrimary)
        }
        .sheet(item: settingsWebDestinationBinding) { destination in
            AuthenticatedWebViewSheet(destination: destination, doneTitle: l10n.done, retryTitle: l10n.retry)
        }
        .onAppear {
            icsURLDraft = store.preferences.icsTimetableURL
            tamSlugDraft = store.preferences.tam.schoolSlug
            tamICSURLDraft = store.preferences.tam.stundenplanICSURL
            store.refreshDeviceCalendars()
        }
        .onChange(of: store.preferences.tam.stundenplanICSURL) { _, newValue in
            tamICSURLDraft = newValue
        }
    }

    // MARK: - Top Fitted 4-Tab Bar

    private var settingsTabBar: some View {
        HStack(spacing: 4) {
            ForEach(SettingsTab.allCases) { tab in
                let isSelected = store.selectedSettingsTab == tab
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        store.selectedSettingsTab = tab
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tabSymbol(for: tab))
                            .font(.system(size: 12, weight: .semibold))
                        Text(tabTitle(for: tab))
                            .font(Font.custom(BBCTypography.semiBoldName, size: 11, relativeTo: .caption2))
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                    }
                    .foregroundStyle(isSelected ? Color.white : BBCTheme.Colors.inkPrimary)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(isSelected ? BBCTheme.Colors.brandPrimary : BBCTheme.Colors.surface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(
                                isSelected ? BBCTheme.Colors.brandPrimary : BBCTheme.Colors.border,
                                lineWidth: BBCTheme.Border.hairline
                            )
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, BBCTheme.Spacing.md)
        .padding(.vertical, BBCTheme.Spacing.xs)
        .background(BBCTheme.Colors.canvas)
    }

    @ViewBuilder
    private var tabContent: some View {
        switch store.selectedSettingsTab {
        case .overview:
            OverviewSettingsContentView(store: store)
        case .connections:
            connectionsTabList
        case .notifications:
            notificationsTabList
        case .general:
            generalTabList
        }
    }

    private func tabTitle(for tab: SettingsTab) -> String {
        switch tab {
        case .overview: return l10n.settingsTabOverview
        case .connections: return l10n.settingsTabConnections
        case .notifications: return l10n.settingsTabNotifications
        case .general: return l10n.settingsTabGeneral
        }
    }

    private func tabSymbol(for tab: SettingsTab) -> String {
        switch tab {
        case .overview: return "square.grid.2x2"
        case .connections: return "link"
        case .notifications: return "bell"
        case .general: return "gearshape"
        }
    }

    // MARK: - Tab 2: Connections

    private var connectionsTabList: some View {
        List {
            connectionsSection
            tamIntranetSection
            outlookConnectionSection
            outlookFeedsSettingsSection
            timetableSection
            syncSection
        }
        .scrollContentBackground(.hidden)
        .background(BBCTheme.Colors.canvas)
    }

    private var connectionsSection: some View {
        Section(l10n.settingsAccounts) {
            accountRow(
                title: "BBCAG Extranet",
                connection: store.extranetConnection,
                syncStatus: store.extranetSync,
                onConnect: {
                    store.requestExtranetSignInFromSettings()
                },
                onLogout: { Task { await store.logoutExtranet() } }
            )

            accountRow(
                title: "BBCAG Moodle",
                connection: store.moodleConnection,
                syncStatus: store.moodleSync,
                onConnect: {
                    store.requestConnectionSheetFromSettings()
                },
                onLogout: { store.logoutMoodle() }
            )

            if store.hasAnyConnection {
                HStack {
                    Button(l10n.signOutAll) {
                        showLogoutAllConfirm = true
                    }
                    .buttonStyle(SettingsAuthPillButtonStyle(variant: .neutral))
                    Spacer()
                }
            }
        }
    }

    private var tamIntranetSection: some View {
        Section("TAM Intranet") { TAMConnectionsView(store: store) }
    }

    private var outlookConnectionSection: some View {
        Section {
            HStack(spacing: BBCTheme.Spacing.xs) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(l10n.outlookDeviceSection)
                        .font(BBCTypography.cardTitle)
                        .foregroundStyle(BBCTheme.Colors.inkPrimary)

                    if store.deviceCalendarAuthStatus == .fullAccess, !store.availableDeviceCalendars.isEmpty {
                        Text("\(store.preferences.selectedDeviceCalendarIDs.count) / \(store.availableDeviceCalendars.count)")
                            .font(BBCTypography.caption)
                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                            .bbcNumeric()
                    }
                }
                Spacer()
                SourceBadge(
                    label: store.deviceCalendarAuthStatus == .fullAccess ? l10n.connected : l10n.notConnected,
                    color: store.deviceCalendarAuthStatus == .fullAccess ? BBCTheme.Colors.positive : BBCTheme.Colors.inkTertiary
                )
            }
            .padding(.vertical, 2)

            Text(l10n.outlookConnectPrompt)
                .font(BBCTypography.caption)
                .foregroundStyle(BBCTheme.Colors.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if store.deviceCalendarAuthStatus == .fullAccess {
                HStack {
                    Button {
                        store.refreshDeviceCalendars()
                    } label: {
                        Label(l10n.refreshCalendarsLabel, systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(SettingsAuthPillButtonStyle(variant: .secondary))
                    Spacer()
                }
            } else {
                HStack {
                    Button {
                        Task { await store.requestDeviceCalendarAccess() }
                    } label: {
                        Label(l10n.connectOutlookCalendars, systemImage: "calendar.badge.plus")
                    }
                    .buttonStyle(SettingsAuthPillButtonStyle(variant: .primary))
                    Spacer()
                }

                if store.deviceCalendarAuthStatus == .denied || store.deviceCalendarAuthStatus == .restricted {
                    VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
                        Text(l10n.calendarAccessDenied)
                            .font(BBCTypography.caption)
                            .foregroundStyle(BBCTheme.Colors.warning)
                            .fixedSize(horizontal: false, vertical: true)

                        Button(l10n.open) {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                        .buttonStyle(SettingsAuthPillButtonStyle(variant: .secondary))
                    }
                    .padding(.vertical, 2)
                }
            }
        } header: {
            HStack {
                Text(l10n.outlookConnectionSection)
                Spacer()
                SourceBadge(source: .outlook)
            }
        }
    }

    private var outlookFeedsSettingsSection: some View {
        Section {
            ForEach(store.preferences.outlookCalendarFeeds) { feed in
                HStack(spacing: BBCTheme.Spacing.sm) {
                    Toggle(isOn: Binding(
                        get: { feed.isEnabled },
                        set: { newValue in
                            store.updatePreferences { prefs in
                                if let idx = prefs.outlookCalendarFeeds.firstIndex(where: { $0.id == feed.id }) {
                                    prefs.outlookCalendarFeeds[idx].isEnabled = newValue
                                }
                            }
                            Task { await store.refreshOutlookFeeds() }
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(feed.name)
                                .font(BBCTypography.bodyMedium)
                                .foregroundStyle(BBCTheme.Colors.inkPrimary)
                            Text(feed.url)
                                .font(BBCTypography.caption)
                                .foregroundStyle(BBCTheme.Colors.inkTertiary)
                                .lineLimit(1)
                        }
                    }

                    Button(role: .destructive) {
                        store.updatePreferences { prefs in
                            prefs.outlookCalendarFeeds.removeAll { $0.id == feed.id }
                        }
                        Task { await store.refreshOutlookFeeds() }
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 13))
                            .foregroundStyle(BBCTheme.Colors.critical)
                    }
                    .buttonStyle(.borderless)
                }
            }

            VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
                TextField(l10n.feedNamePlaceholder, text: $newOutlookFeedName)
                    .font(BBCTypography.body)

                TextField(l10n.feedURLPlaceholder, text: $newOutlookFeedURL)
                    .font(BBCTypography.caption)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)

                HStack {
                    Button(l10n.addOutlookFeed) {
                        let trimmedURL = newOutlookFeedURL.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmedURL.isEmpty else { return }
                        let trimmedName = newOutlookFeedName.trimmingCharacters(in: .whitespacesAndNewlines)
                        let feed = CalendarFeedConfig(
                            name: trimmedName.isEmpty ? "Outlook" : trimmedName,
                            url: trimmedURL,
                            isEnabled: true,
                            isOutlook: true
                        )
                        store.updatePreferences { $0.outlookCalendarFeeds.append(feed) }
                        newOutlookFeedName = ""
                        newOutlookFeedURL = ""
                        Task { await store.refreshOutlookFeeds() }
                    }
                    .buttonStyle(.borderless)
                    .font(BBCTypography.captionBold)
                    .foregroundStyle(BBCTheme.Colors.brandPrimary)
                    .disabled(newOutlookFeedURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Spacer()

                    if store.outlookSync.isSyncing {
                        ProgressView().controlSize(.small)
                    }
                }
            }
            .padding(.vertical, 4)

            if let error = store.outlookSync.lastError {
                Text(error)
                    .font(BBCTypography.caption)
                    .foregroundStyle(BBCTheme.Colors.critical)
            }
        } header: {
            Text(l10n.outlookFeedsSection)
        } footer: {
            Text(l10n.outlookFeedsFooter)
        }
    }

    private var timetableSection: some View {
        Section {
            Toggle(l10n.smartScheduleSplitToggle, isOn: Binding(
                get: { store.preferences.smartWeekdayCalendarSplit },
                set: { newValue in store.updatePreferences { $0.smartWeekdayCalendarSplit = newValue } }
            ))
            .font(BBCTypography.body)

            TextField("https://.../timetable.ics", text: $icsURLDraft)
                .font(BBCTypography.body)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)

            HStack {
                Button(l10n.saveAndSync) {
                    store.updatePreferences { $0.icsTimetableURL = icsURLDraft.trimmingCharacters(in: .whitespacesAndNewlines) }
                    Task { await store.refreshICS() }
                }
                .buttonStyle(.borderless)
                .font(BBCTypography.bodyMedium)

                Spacer()

                if !store.preferences.icsTimetableURL.isEmpty {
                    Button(l10n.clearLabel, role: .destructive) {
                        icsURLDraft = ""
                        store.updatePreferences { $0.icsTimetableURL = "" }
                        Task { await store.refreshICS() }
                    }
                    .buttonStyle(.borderless)
                    .font(BBCTypography.captionBold)
                }
            }

            if let error = store.icsSync.lastError {
                Text(error)
                    .font(BBCTypography.caption)
                    .foregroundStyle(BBCTheme.Colors.critical)
            } else if !store.icsEvents.isEmpty {
                Text("\(store.icsEvents.count) Events")
                    .font(BBCTypography.caption)
                    .foregroundStyle(BBCTheme.Colors.inkSecondary)
                    .bbcNumeric()
            }
        } header: {
            Text(l10n.settingsTimetable)
        } footer: {
            Text(l10n.calendarICSHint)
        }
    }

    private var syncSection: some View {
        Section(l10n.settingsSync) {
            HStack {
                Text(l10n.lastSyncLabel)
                    .font(BBCTypography.body)
                Spacer()
                Text(store.lastOverallSyncDate.map { dateTimeFormatter.string(from: $0) } ?? l10n.neverLabel)
                    .font(BBCTypography.caption)
                    .foregroundStyle(BBCTheme.Colors.inkSecondary)
                    .bbcNumeric()
            }

            Button {
                Task { await store.refreshAll(manual: true) }
            } label: {
                HStack {
                    Text(store.isAnySyncing ? l10n.syncingNow : l10n.syncNow)
                        .font(BBCTypography.bodyMedium)
                    Spacer()
                    if store.isAnySyncing {
                        ProgressView()
                            .controlSize(.small)
                    }
                }
            }
            .disabled(
                store.isAnySyncing
                    || store.isOffline
                    || (!store.hasAnyConnection
                        && store.preferences.icsTimetableURL.isEmpty
                        && store.preferences.tam.stundenplanICSURL.isEmpty
                        && store.preferences.outlookCalendarFeeds.isEmpty
                        && !store.preferences.commute.hasConfiguredRoute
                        && store.preferences.weather.homePlace == nil
                        && store.preferences.weather.workplacePlace == nil)
            )
        }
    }

    // MARK: - Tab 3: Notifications

    private var notificationsTabList: some View {
        List {
            Section(l10n.settingsNotifications) {
                Button {
                    Task {
                        await store.requestNotificationPermission()
                    }
                } label: {
                    HStack {
                        Label(l10n.enableNotificationsLabel, systemImage: "bell.badge")
                            .font(BBCTypography.bodyMedium)
                            .foregroundStyle(BBCTheme.Colors.brandPrimary)
                        Spacer()
                        if store.notificationAuthGranted {
                            SourceBadge(label: l10n.connected, color: BBCTheme.Colors.positive)
                        }
                    }
                }

                ForEach(NotificationCategoryItem.allItems(l10n: l10n)) { item in
                    Toggle(item.title, isOn: Binding(
                        get: { store.preferences.notifications[keyPath: item.keyPath] },
                        set: { newValue in
                            store.updatePreferences { $0.notifications[keyPath: item.keyPath] = newValue }
                            store.syncNotificationSchedules()
                        }
                    ))
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(BBCTheme.Colors.canvas)
    }

    // MARK: - Tab 4: General

    private var generalTabList: some View {
        List {
            displaySection
            storageSection
            aboutSection
            resetLocalDataSection
        }
        .scrollContentBackground(.hidden)
        .background(BBCTheme.Colors.canvas)
    }

    private var displaySection: some View {
        Section(l10n.settingsDisplay) {
            HStack(spacing: BBCTheme.Spacing.sm) {
                Text(l10n.displayNameLabel)
                    .font(BBCTypography.body)
                Spacer()
                TextField(
                    l10n.displayNamePlaceholder,
                    text: Binding(
                        get: { store.preferences.userDisplayName },
                        set: { newValue in store.updatePreferences { $0.userDisplayName = newValue } }
                    )
                )
                .font(BBCTypography.body)
                .multilineTextAlignment(.trailing)
                .textContentType(.username)
                .autocorrectionDisabled()
            }

            Picker(l10n.languageLabel, selection: Binding(
                get: { store.preferences.language },
                set: { newValue in store.updatePreferences { $0.language = newValue } }
            )) {
                ForEach(AppLanguage.allCases) { lang in
                    Text(lang.displayLabel).tag(lang)
                }
            }

            Picker(l10n.appearanceLabel, selection: Binding(
                get: { store.preferences.appearance },
                set: { newValue in store.updatePreferences { $0.appearance = newValue } }
            )) {
                ForEach(AppearancePreference.allCases) { pref in
                    Text(pref.displayLabel(language: store.preferences.language)).tag(pref)
                }
            }

            Picker(l10n.defaultCalendarLabel, selection: Binding(
                get: { store.preferences.defaultCalendarMode },
                set: { newValue in store.updatePreferences { $0.defaultCalendarMode = newValue } }
            )) {
                ForEach(CalendarViewMode.allCases) { mode in
                    Text(mode.displayLabel(language: store.preferences.language)).tag(mode)
                }
            }

            Toggle(l10n.showSchoolDaysLabel, isOn: Binding(
                get: { store.preferences.showExtranetSchoolDays },
                set: { newValue in store.updatePreferences { $0.showExtranetSchoolDays = newValue } }
            ))

            Toggle(l10n.showBMSTabLabel, isOn: Binding(
                get: { store.preferences.showBMSTab },
                set: { newValue in store.updatePreferences { $0.showBMSTab = newValue } }
            ))
        }
    }

    private var storageSection: some View {
        Section(l10n.settingsCache) {
            HStack {
                Text(l10n.cacheSizeLabel)
                    .font(BBCTypography.body)
                Spacer()
                Text(ByteCountFormatter.string(fromByteCount: store.cacheByteCount, countStyle: .file))
                    .font(BBCTypography.caption)
                    .foregroundStyle(BBCTheme.Colors.inkSecondary)
                    .bbcNumeric()
            }

            Button(l10n.clearCacheButton, role: .destructive) {
                store.clearLocalCache()
            }
            .font(BBCTypography.body)
        }
    }

    private var aboutSection: some View {
        Section {
            HStack {
                Text(l10n.versionLabel)
                    .font(BBCTypography.body)
                Spacer()
                Text(appVersionText)
                    .font(BBCTypography.caption)
                    .foregroundStyle(BBCTheme.Colors.inkSecondary)
                    .bbcNumeric()
            }
        } header: {
            Text(l10n.settingsAbout)
        }
    }

    private var resetLocalDataSection: some View {
        Section {
            Button(l10n.resetAllLocalDataButton, role: .destructive) {
                showResetAllDataConfirm = true
            }
            .font(BBCTypography.bodyMedium)
        }
    }

    // MARK: - Helpers

    @ViewBuilder
    private func accountRow(
        title: String,
        connection: PlatformConnectionState,
        syncStatus: SyncStatus,
        onConnect: @escaping () -> Void,
        onLogout: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: BBCTheme.Spacing.xs) {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill((title.contains("Moodle") ? BBCBrandGradient.inspirationalPurple : BBCBrandGradient.innovationBlue).linearGradient)
                    .frame(width: 10, height: 10)

                Text(title)
                    .font(BBCTypography.cardTitle)
                    .foregroundStyle(BBCTheme.Colors.inkPrimary)
                Spacer()
                SourceBadge(connection: connection, l10n: l10n)
            }

            if let syncedAt = syncStatus.lastSyncedAt {
                Text("\(l10n.syncedAt(dateTimeFormatter.string(from: syncedAt)))\(syncStatus.freshness.isCached ? " (\(l10n.cached.lowercased()))" : "")")
                    .font(BBCTypography.caption)
                    .foregroundStyle(BBCTheme.Colors.inkSecondary)
                    .bbcNumeric()
            }

            if let err = syncStatus.lastError {
                Text(err)
                    .font(BBCTypography.caption)
                    .foregroundStyle(BBCTheme.Colors.critical)
            }

            HStack(spacing: BBCTheme.Spacing.xs) {
                Button(connection.isConnected ? l10n.reconnect : l10n.signIn, action: onConnect)
                    .buttonStyle(SettingsAuthPillButtonStyle(variant: connection.isConnected ? .secondary : .primary))

                if connection.isConnected || connection == .sessionExpired {
                    Button(l10n.signOut, action: onLogout)
                        .buttonStyle(SettingsAuthPillButtonStyle(variant: .neutral))
                }
            }
            .padding(.top, 2)
        }
        .padding(.vertical, 4)
    }

    private var settingsTAMSyncBinding: Binding<Bool> {
        Binding(
            get: {
                store.isShowingSettingsSheet && !store.isShowingOnboarding && store.isShowingTAMSyncSheet
            },
            set: { newValue in
                if store.isShowingSettingsSheet && !store.isShowingOnboarding {
                    store.isShowingTAMSyncSheet = newValue
                }
            }
        )
    }

    private var settingsWebDestinationBinding: Binding<WebFallbackDestination?> {
        Binding(
            get: {
                (store.isShowingSettingsSheet && !store.isShowingOnboarding)
                    ? store.activeWebDestination
                    : nil
            },
            set: { newValue in
                if store.isShowingSettingsSheet && !store.isShowingOnboarding {
                    store.activeWebDestination = newValue
                }
            }
        )
    }

    private var dateTimeFormatter: DateFormatter {
        let f = DateFormatter()
        f.locale = store.preferences.language.locale
        f.dateFormat = "d.M.yyyy, H:mm"
        return f
    }
}

struct NotificationCategoryItem: Identifiable {
    let id: String
    let title: String
    let keyPath: WritableKeyPath<NotificationPreferences, Bool>

    static func allItems(l10n: L10n) -> [NotificationCategoryItem] {
        [
            NotificationCategoryItem(id: "grades", title: l10n.notifNewGradesLabel, keyPath: \.notifyNewGrades),
            NotificationCategoryItem(id: "lessons", title: l10n.notifCancelledLessonLabel, keyPath: \.notifyCancelledSchoolLessons),
            NotificationCategoryItem(id: "trains", title: l10n.notifCancelledTrainLabel, keyPath: \.notifyCancelledTrains),
            NotificationCategoryItem(id: "approvals", title: l10n.notifExtranetApprovalLabel, keyPath: \.notifyExtranetApprovals),
            NotificationCategoryItem(id: "monthly", title: l10n.notifMonthlyTimeLabel, keyPath: \.notifyMonthlyTimeSubmission),
            NotificationCategoryItem(id: "reminders", title: l10n.notifRemindersLabel, keyPath: \.notifyPersonalReminders)
        ]
    }
}

enum TAMSchoolSelectionHelper {
    static func isCatalogSchool(_ slug: String) -> Bool {
        TAMSchoolCatalog.allSchools.contains { $0.slug == slug }
    }

    @MainActor
    static func pickerBinding(store: AppStore, slugDraft: Binding<String>) -> Binding<String> {
        Binding(
            get: {
                let slug = store.preferences.tam.schoolSlug
                return isCatalogSchool(slug) ? slug : "__custom__"
            },
            set: { newValue in
                guard newValue != "__custom__" else { return }
                slugDraft.wrappedValue = newValue
                store.selectTAMSchool(slug: newValue)
            }
        )
    }

    @MainActor
    static func applyCustomSlug(_ rawSlug: String, store: AppStore, slugDraft: inout String) {
        let cleaned = rawSlug.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !cleaned.isEmpty else { return }
        slugDraft = cleaned
        store.selectTAMSchool(slug: cleaned)
    }
}

private struct SettingsAuthPillButtonStyle: ButtonStyle {
    enum Variant {
        case primary
        case secondary
        case neutral
    }

    var variant: Variant = .primary

    func makeBody(configuration: Configuration) -> some View {
        BodyView(configuration: configuration, variant: variant)
    }

    private struct BodyView: View {
        let configuration: Configuration
        let variant: Variant
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(BBCTypography.captionBold)
                .foregroundStyle(foregroundColor)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(backgroundView(isPressed: configuration.isPressed))
                .overlay(borderOverlay)
                .contentShape(Capsule())
                .opacity(isEnabled ? (configuration.isPressed ? 0.82 : 1.0) : 0.45)
        }

        private var foregroundColor: Color {
            switch variant {
            case .primary:
                return .white
            case .secondary:
                return BBCTheme.Colors.inkPrimary
            case .neutral:
                return BBCTheme.Colors.inkSecondary
            }
        }

        @ViewBuilder
        private func backgroundView(isPressed: Bool) -> some View {
            switch variant {
            case .primary:
                Capsule().fill(BBCTheme.Colors.brandPrimary)
            case .secondary:
                Capsule().fill(isPressed ? BBCTheme.Colors.surfaceSubtle : BBCTheme.Colors.surface)
            case .neutral:
                Capsule().fill(isPressed ? BBCTheme.Colors.surfaceSubtle : Color.clear)
            }
        }

        @ViewBuilder
        private var borderOverlay: some View {
            switch variant {
            case .primary:
                EmptyView()
            case .secondary, .neutral:
                Capsule().stroke(BBCTheme.Colors.border, lineWidth: BBCTheme.Border.hairline)
            }
        }
    }
}
