import SwiftUI

struct SettingsView: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var icsURLDraft: String
    @State private var showLogoutAllConfirm = false
    @State private var isShowingCalendarSources = false

    init(store: AppStore) {
        self.store = store
        self._icsURLDraft = State(initialValue: store.preferences.icsTimetableURL)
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
        List {
            connectionsSection
            syncSection
            timetableSection
            displaySection
            storageSection
            aboutSection
        }
        .scrollContentBackground(.hidden)
        .background(BBCTheme.Colors.canvas)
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
            Button(l10n.signOutAll, role: .destructive) {
                Task { await store.logoutAll() }
            }
            Button(l10n.cancel, role: .cancel) {}
        }
        .sheet(isPresented: $isShowingCalendarSources) {
            CalendarSourcesSheet(store: store)
        }
    }

    private var connectionsSection: some View {
        Section(l10n.settingsAccounts) {
            accountRow(
                title: "BBCAG Extranet",
                connection: store.extranetConnection,
                syncStatus: store.extranetSync,
                onConnect: {
                    dismiss()
                    store.beginExtranetSignIn()
                },
                onLogout: { Task { await store.logoutExtranet() } }
            )

            accountRow(
                title: "BBCAG Moodle",
                connection: store.moodleConnection,
                syncStatus: store.moodleSync,
                onConnect: {
                    dismiss()
                    store.isShowingConnectionSheet = true
                },
                onLogout: { store.logoutMoodle() }
            )

            if store.hasAnyConnection {
                Button(l10n.signOutAll, role: .destructive) {
                    showLogoutAllConfirm = true
                }
                .font(BBCTypography.bodyMedium)
            }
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
                        && store.preferences.outlookCalendarFeeds.isEmpty
                        && !store.preferences.commute.hasConfiguredRoute
                        && store.preferences.weather.homePlace == nil
                        && store.preferences.weather.workplacePlace == nil)
            )
        }
    }

    private var timetableSection: some View {
        Section {
            Button {
                isShowingCalendarSources = true
            } label: {
                HStack {
                    Label(l10n.calendarSourcesNav, systemImage: "calendar.badge.plus")
                        .font(BBCTypography.bodyMedium)
                        .foregroundStyle(BBCTheme.Colors.inkPrimary)
                    Spacer()
                    let count = store.preferences.selectedDeviceCalendarIDs.count + store.preferences.outlookCalendarFeeds.filter(\.isEnabled).count
                    if count > 0 {
                        Text("\(count)")
                            .font(BBCTypography.caption)
                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                            .bbcNumeric()
                    }
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(BBCTheme.Colors.inkTertiary)
                }
            }
            .buttonStyle(.plain)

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
                .font(BBCTypography.bodyMedium)

                Spacer()

                if !store.preferences.icsTimetableURL.isEmpty {
                    Button(l10n.clearLabel, role: .destructive) {
                        icsURLDraft = ""
                        store.updatePreferences { $0.icsTimetableURL = "" }
                        Task { await store.refreshICS() }
                    }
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

    private var displaySection: some View {
        Section(l10n.settingsDisplay) {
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

            Text(store.preferences.language == .german
                ? "Zugangsdaten und OAuth-Tokens bleiben ausschliesslich lokal in der iOS Keychain gespeichert."
                : "Credentials and OAuth tokens are stored exclusively on this iPhone in the iOS Keychain and sent only to official BBCAG endpoints.")
                .font(BBCTypography.caption)
                .foregroundStyle(BBCTheme.Colors.inkSecondary)
        } header: {
            Text(l10n.settingsAbout)
        }
    }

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
                switch connection {
                case .connected(let label):
                    SourceBadge(label: label, color: BBCTheme.Colors.positive)
                case .connecting:
                    SourceBadge(label: l10n.connecting, color: BBCTheme.Colors.brandBlue)
                case .sessionExpired:
                    SourceBadge(label: l10n.expired, color: BBCTheme.Colors.warning)
                case .error:
                    SourceBadge(label: l10n.errorLabel, color: BBCTheme.Colors.critical)
                case .disconnected:
                    SourceBadge(label: l10n.notConnected, color: BBCTheme.Colors.inkTertiary)
                }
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

            HStack(spacing: BBCTheme.Spacing.sm) {
                Button(connection.isConnected ? l10n.reconnect : l10n.connect, action: onConnect)
                    .font(BBCTypography.captionBold)
                    .foregroundStyle(BBCTheme.Colors.brandPrimary)

                if connection.isConnected || connection == .sessionExpired {
                    Button(l10n.signOut, role: .destructive, action: onLogout)
                        .font(BBCTypography.captionBold)
                }
            }
            .padding(.top, 2)
        }
        .padding(.vertical, 4)
    }

    private var dateTimeFormatter: DateFormatter {
        let f = DateFormatter()
        f.locale = store.preferences.language.locale
        f.dateFormat = "d.M.yyyy, H:mm"
        return f
    }
}
