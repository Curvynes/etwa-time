import SwiftUI

/// Institutional setup sheet allowing independent connection to BBCAG Extranet and BBCAG Moodle.
struct ConnectionSetupSheet: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var showLocalMoodleForm = false
    @State private var moodleUsername = ""
    @State private var moodlePassword = ""

    private var l10n: L10n { L10n(store.preferences.language) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: BBCTheme.Spacing.md) {
                    Text(l10n.connectSubtitle)
                        .font(BBCTypography.body)
                        .foregroundStyle(BBCTheme.Colors.inkSecondary)

                    extranetCard
                    moodleCard
                }
                .padding(BBCTheme.Spacing.md)
            }
            .background(BBCTheme.Colors.canvas)
            .navigationTitle(l10n.navConnectAccounts)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(l10n.done) { dismiss() }
                        .font(BBCTypography.controlLabel)
                }
            }
            .sheet(item: connectionExtranetBinding, onDismiss: {
                store.handleExtranetOAuthSheetDismissed()
            }) { request in
                ExtranetOAuthSheet(store: store, request: request)
            }
        }
    }

    private var connectionExtranetBinding: Binding<ExtranetAuthorizationRequest?> {
        Binding(
            get: {
                (store.isShowingConnectionSheet && !store.isShowingOnboarding && !store.isShowingSettingsSheet)
                    ? store.activeExtranetAuthRequest
                    : nil
            },
            set: { newValue in
                if store.isShowingConnectionSheet && !store.isShowingOnboarding && !store.isShowingSettingsSheet {
                    store.activeExtranetAuthRequest = newValue
                }
            }
        )
    }

    private var extranetCard: some View {
        SectionContainer {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.sm) {
                HStack(spacing: BBCTheme.Spacing.sm) {
                    Image(systemName: "building.columns")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(BBCTheme.Colors.brandBlue)
                        .frame(width: 32, height: 32)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(BBCTheme.Colors.brandBlue.opacity(0.11))
                        )

                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.preferences.language == .german ? "Bbc Extranet" : "BBCAG Extranet")
                            .font(BBCTypography.sectionTitle)
                            .foregroundStyle(BBCTheme.Colors.inkPrimary)
                        Text(l10n.extranetSubtitle)
                            .font(BBCTypography.caption)
                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                    }
                    Spacer()
                    statusPill(for: store.extranetConnection)
                }

                if case .error(let msg) = store.extranetConnection {
                    StatusBanner(severity: .error, message: msg)
                } else if case .sessionExpired = store.extranetConnection {
                    StatusBanner(severity: .warning, message: l10n.sessionExpiredMessage)
                }

                if store.extranetConnection.isConnected {
                    HStack(spacing: BBCTheme.Spacing.sm) {
                        Button(l10n.reconnect) {
                            store.beginExtranetSignIn()
                        }
                        .buttonStyle(BBCSecondaryButtonStyle())

                        Button(l10n.signOut) {
                            Task { await store.logoutExtranet() }
                        }
                        .buttonStyle(BBCSecondaryButtonStyle())
                    }
                } else {
                    Button {
                        store.beginExtranetSignIn()
                    } label: {
                        Text(store.extranetConnection == .connecting ? l10n.openingExtranetLogin : l10n.signInExtranet)
                    }
                    .buttonStyle(BBCPrimaryButtonStyle())
                    .disabled(store.extranetConnection == .connecting)
                }
            }
        }
    }

    private var moodleCard: some View {
        SectionContainer {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.sm) {
                HStack(spacing: BBCTheme.Spacing.sm) {
                    Image(systemName: "book.closed")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(BBCTheme.Colors.brandMagenta)
                        .frame(width: 32, height: 32)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(BBCTheme.Colors.brandMagenta.opacity(0.11))
                        )

                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.preferences.language == .german ? "Bbc Moodle" : "BBCAG Moodle")
                            .font(BBCTypography.sectionTitle)
                            .foregroundStyle(BBCTheme.Colors.inkPrimary)
                        Text(l10n.moodleSubtitle)
                            .font(BBCTypography.caption)
                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                    }
                    Spacer()
                    statusPill(for: store.moodleConnection)
                }

                if case .error(let msg) = store.moodleConnection {
                    StatusBanner(severity: .error, message: msg)
                } else if case .sessionExpired = store.moodleConnection {
                    StatusBanner(severity: .warning, message: l10n.sessionExpiredMessage)
                }

                if store.moodleConnection.isConnected {
                    HStack(spacing: BBCTheme.Spacing.sm) {
                        Button(l10n.reconnect) {
                            Task { await store.signInMoodleWithSSO() }
                        }
                        .buttonStyle(BBCSecondaryButtonStyle())

                        Button(l10n.signOut) {
                            store.logoutMoodle()
                        }
                        .buttonStyle(BBCSecondaryButtonStyle())
                    }
                } else {
                    Button {
                        Task { await store.signInMoodleWithSSO() }
                    } label: {
                        Text(store.moodleConnection == .connecting ? l10n.connectingMoodle : l10n.signInMoodleSSO)
                    }
                    .buttonStyle(BBCPrimaryButtonStyle())
                    .disabled(store.moodleConnection == .connecting)

                    DisclosureGroup(l10n.moodleLocalDisclosure, isExpanded: $showLocalMoodleForm) {
                        VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
                            Text(l10n.moodleLocalCredsHint)
                                .font(BBCTypography.caption)
                                .foregroundStyle(BBCTheme.Colors.inkSecondary)

                            TextField(l10n.usernamePlaceholder, text: $moodleUsername)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .textContentType(.username)
                                .padding(10)
                                .background(BBCTheme.Colors.surfaceSubtle)
                                .clipShape(RoundedRectangle(cornerRadius: BBCTheme.Radius.control, style: .continuous))

                            SecureField(l10n.passwordPlaceholder, text: $moodlePassword)
                                .textContentType(.password)
                                .padding(10)
                                .background(BBCTheme.Colors.surfaceSubtle)
                                .clipShape(RoundedRectangle(cornerRadius: BBCTheme.Radius.control, style: .continuous))

                            Button(l10n.signInWithCredentials) {
                                let user = moodleUsername
                                let pass = moodlePassword
                                moodlePassword = ""
                                Task { await store.signInMoodleWithCredentials(username: user, password: pass) }
                            }
                            .buttonStyle(BBCSecondaryButtonStyle())
                            .disabled(moodleUsername.trimmingCharacters(in: .whitespaces).isEmpty || moodlePassword.isEmpty || store.moodleConnection == .connecting)
                        }
                        .padding(.top, BBCTheme.Spacing.xs)
                    }
                    .font(BBCTypography.captionBold)
                    .foregroundStyle(BBCTheme.Colors.inkSecondary)
                }
            }
        }
    }

    @ViewBuilder
    private func statusPill(for state: PlatformConnectionState) -> some View {
        switch state {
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
}
