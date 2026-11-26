import EventKit
import SwiftUI
import UIKit

/// First-launch 4-step paged onboarding wizard styled in Design 1 (Bbc Editorial).
struct OnboardingView: View {
    @Bindable var store: AppStore

    @State private var currentStep = 0
    @State private var tamSlugDraft = ""
    @State private var tamICSURLDraft = ""
    @State private var showLocalMoodleForm = false
    @State private var moodleUsername = ""
    @State private var moodlePassword = ""
    @State private var homeStationQuery = ""
    @State private var stationResults: [SBBStation] = []
    @State private var isSearchingStations = false
    @State private var homeCityQuery = ""
    @State private var weatherResults: [SavedWeatherPlace] = []
    @State private var isSearchingWeather = false

    private let totalSteps = 4

    private var l10n: L10n {
        L10n(store.preferences.language)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar

            TabView(selection: $currentStep) {
                languageAndAppearanceStep.tag(0)
                locationCommuteAndWeatherStep.tag(1)
                accountsStep.tag(2)
                notificationsStep.tag(3)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            footerBar
        }
        .background(BBCTheme.Colors.canvas.ignoresSafeArea())
        .tint(BBCTheme.Colors.brandPrimary)
        .preferredColorScheme(store.preferredColorScheme)
        .environment(\.locale, store.preferences.language.locale)
        .onAppear(perform: syncDraftsFromStore)
        .onChange(of: store.preferences.tam.stundenplanICSURL) { _, newValue in
            tamICSURLDraft = newValue
        }
        .sheet(isPresented: onboardingTAMSyncBinding) {
            TAMLoginAndSyncSheet(store: store)
                .tint(BBCTheme.Colors.brandPrimary)
        }
        .sheet(item: onboardingExtranetBinding, onDismiss: {
            store.handleExtranetOAuthSheetDismissed()
        }) { request in
            ExtranetOAuthSheet(store: store, request: request)
        }
        .sheet(item: onboardingWebDestinationBinding) { destination in
            AuthenticatedWebViewSheet(destination: destination, doneTitle: l10n.done, retryTitle: l10n.retry)
        }
    }

    // MARK: - Header & Footer Chrome

    private var headerBar: some View {
        VStack(alignment: .leading, spacing: BBCTheme.Spacing.sm) {
            HStack(alignment: .center) {
                Text("\(currentStep + 1) / \(totalSteps)")
                    .font(BBCTypography.captionBold)
                    .foregroundStyle(BBCTheme.Colors.inkSecondary)
                    .bbcNumeric()

                Spacer()

                Button(l10n.onboardingSkip) {
                    store.completeOnboarding()
                }
                .font(BBCTypography.captionBold)
                .foregroundStyle(BBCTheme.Colors.inkSecondary)
            }

            HStack(spacing: 6) {
                ForEach(0..<totalSteps, id: \.self) { step in
                    Capsule()
                        .fill(step <= currentStep ? BBCTheme.Colors.brandPrimary : BBCTheme.Colors.surfaceSubtle)
                        .frame(height: 4)
                        .animation(.easeInOut(duration: 0.2), value: currentStep)
                }
            }

            Text(stepTitle(for: currentStep))
                .font(BBCTypography.pageTitle)
                .foregroundStyle(BBCTheme.Colors.inkPrimary)
                .padding(.top, 2)
        }
        .padding(.horizontal, BBCTheme.Spacing.md)
        .padding(.top, BBCTheme.Spacing.md)
        .padding(.bottom, BBCTheme.Spacing.sm)
    }

    private var footerBar: some View {
        VStack(spacing: 0) {
            HairlineDivider()

            HStack(spacing: BBCTheme.Spacing.sm) {
                if currentStep > 0 {
                    Button(l10n.onboardingBack) {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            currentStep = max(0, currentStep - 1)
                        }
                    }
                    .buttonStyle(BBCSecondaryButtonStyle())
                }

                Button(currentStep < totalSteps - 1 ? l10n.onboardingNext : l10n.onboardingFinish) {
                    if currentStep < totalSteps - 1 {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            currentStep += 1
                        }
                    } else {
                        store.completeOnboarding()
                    }
                }
                .buttonStyle(BBCPrimaryButtonStyle())
            }
            .padding(.horizontal, BBCTheme.Spacing.md)
            .padding(.vertical, BBCTheme.Spacing.sm)
        }
        .background(BBCTheme.Colors.canvas)
    }

    private func stepTitle(for step: Int) -> String {
        switch step {
        case 0: return l10n.onboardingStepLanguage
        case 1: return l10n.onboardingStepLocationCommute
        case 2: return l10n.onboardingStepAccounts
        default: return l10n.onboardingStepNotifications
        }
    }

    // MARK: - Step 1: Welcome, Language & Appearance

    private var languageAndAppearanceStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.md) {
                SectionContainer {
                    VStack(alignment: .leading, spacing: BBCTheme.Spacing.sm) {
                        HStack(spacing: BBCTheme.Spacing.xs) {
                            Image(systemName: "graduationcap.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(BBCTheme.Colors.brandPrimary)
                                .frame(width: 34, height: 34)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(BBCTheme.Colors.brandPrimary.opacity(0.10))
                                )

                            SourceBadge(label: "Bbc Student", color: BBCTheme.Colors.brandPrimary)
                        }

                        Text(l10n.onboardingWelcomeTitle)
                            .font(BBCTypography.sectionTitle)
                            .foregroundStyle(BBCTheme.Colors.inkPrimary)

                        Text(l10n.onboardingWelcomeBody)
                            .font(BBCTypography.body)
                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                    }
                }

                SectionContainer {
                    VStack(alignment: .leading, spacing: BBCTheme.Spacing.sm) {
                        Text(l10n.displayNameLabel)
                            .font(BBCTypography.cardTitle)
                            .foregroundStyle(BBCTheme.Colors.inkPrimary)

                        TextField(
                            l10n.displayNamePlaceholder,
                            text: Binding(
                                get: { store.preferences.userDisplayName },
                                set: { newValue in store.updatePreferences { $0.userDisplayName = newValue } }
                            )
                        )
                        .font(BBCTypography.body)
                        .textContentType(.username)
                        .autocorrectionDisabled()
                        .padding(10)
                        .background(BBCTheme.Colors.canvas)
                        .clipShape(RoundedRectangle(cornerRadius: BBCTheme.Radius.control, style: .continuous))
                    }
                }

                SectionContainer {
                    VStack(alignment: .leading, spacing: BBCTheme.Spacing.sm) {
                        Text(l10n.languageLabel)
                            .font(BBCTypography.cardTitle)
                            .foregroundStyle(BBCTheme.Colors.inkPrimary)

                        Picker(l10n.languageLabel, selection: Binding(
                            get: { store.preferences.language },
                            set: { newValue in store.updatePreferences { $0.language = newValue } }
                        )) {
                            ForEach(AppLanguage.allCases) { lang in
                                Text(lang.displayLabel).tag(lang)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                }

                SectionContainer {
                    VStack(alignment: .leading, spacing: BBCTheme.Spacing.sm) {
                        Text(l10n.appearanceLabel)
                            .font(BBCTypography.cardTitle)
                            .foregroundStyle(BBCTheme.Colors.inkPrimary)

                        Picker(l10n.appearanceLabel, selection: Binding(
                            get: { store.preferences.appearance },
                            set: { newValue in store.updatePreferences { $0.appearance = newValue } }
                        )) {
                            ForEach(AppearancePreference.allCases) { pref in
                                Text(pref.displayLabel(language: store.preferences.language)).tag(pref)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                }
            }
            .padding(BBCTheme.Spacing.md)
        }
    }

    // MARK: - Step 2: Campus, Commute & Weather

    private var locationCommuteAndWeatherStep: some View {
        let trimmedStation = homeStationQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let savedStation = store.preferences.commute.homeStation.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayedStations = Array(stationResults.prefix(8))

        let trimmedCity = homeCityQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let savedCity = store.preferences.weather.homePlace?.name.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let displayedPlaces = Array(weatherResults.prefix(8))

        return ScrollView {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.md) {
                SectionContainer {
                    VStack(alignment: .leading, spacing: BBCTheme.Spacing.sm) {
                        HStack {
                            Image(systemName: "building.2.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(BBCTheme.Colors.brandPrimary)
                            Text(l10n.bbcCampusesLabel)
                                .font(BBCTypography.cardTitle)
                                .foregroundStyle(BBCTheme.Colors.inkPrimary)
                        }

                        VStack(spacing: BBCTheme.Spacing.xs) {
                            ForEach(BBCCampus.allCases) { campus in
                                campusOptionRow(campus)
                            }
                        }
                    }
                }

                commuteStationSection(
                    trimmedStation: trimmedStation,
                    savedStation: savedStation,
                    displayedStations: displayedStations
                )
                .task(id: homeStationQuery) {
                    await runDebouncedStationSearch(query: homeStationQuery)
                }

                homeWeatherSection(
                    trimmedCity: trimmedCity,
                    savedCity: savedCity,
                    displayedPlaces: displayedPlaces
                )
                .task(id: homeCityQuery) {
                    await runDebouncedWeatherSearch(query: homeCityQuery)
                }
            }
            .padding(BBCTheme.Spacing.md)
        }
    }

    private func commuteStationSection(
        trimmedStation: String,
        savedStation: String,
        displayedStations: [SBBStation]
    ) -> some View {
        SectionContainer {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.sm) {
                HStack(spacing: BBCTheme.Spacing.xs) {
                    Image(systemName: "tram.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(BBCTheme.Colors.sbbRed)
                    Text(l10n.homeStationLabel)
                        .font(BBCTypography.cardTitle)
                        .foregroundStyle(BBCTheme.Colors.inkPrimary)
                    Spacer()
                    if !savedStation.isEmpty {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 11, weight: .semibold))
                            Text(savedStation)
                                .lineLimit(1)
                        }
                        .font(BBCTypography.captionBold)
                        .foregroundStyle(BBCTheme.Colors.positive)
                    }
                }

                HStack(spacing: BBCTheme.Spacing.xs) {
                    TextField(l10n.searchStationPlaceholder, text: $homeStationQuery)
                        .font(BBCTypography.body)
                        .autocorrectionDisabled()
                        .padding(10)
                        .background(BBCTheme.Colors.canvas)
                        .clipShape(RoundedRectangle(cornerRadius: BBCTheme.Radius.control, style: .continuous))
                        .onSubmit(triggerStationSearch)

                    Button(action: triggerStationSearch) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(BBCTheme.Colors.brandPrimary)
                            .frame(width: 36, height: 36)
                            .background(BBCTheme.Colors.canvas)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                }

                Text(l10n.searchAnyPlaceHint)
                    .font(BBCTypography.caption)
                    .foregroundStyle(BBCTheme.Colors.inkSecondary)

                if !trimmedStation.isEmpty && trimmedStation != savedStation {
                    Button {
                        applyCustomHomeStation(trimmedStation)
                    } label: {
                        HStack(spacing: BBCTheme.Spacing.xs) {
                            Image(systemName: "plus.circle.fill")
                                .font(.system(size: 14, weight: .semibold))
                            Text(l10n.useCustomPlaceLabel(trimmedStation))
                                .font(BBCTypography.captionBold)
                            Spacer()
                        }
                        .foregroundStyle(BBCTheme.Colors.brandPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(BBCTheme.Colors.brandPrimary.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: BBCTheme.Radius.control, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }

                if isSearchingStations {
                    ProgressView().controlSize(.small)
                } else if !displayedStations.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(displayedStations.enumerated()), id: \.element.stableID) { idx, station in
                            Button {
                                applyCustomHomeStation(station.name)
                            } label: {
                                HStack {
                                    Text(station.name)
                                        .font(BBCTypography.bodyMedium)
                                        .foregroundStyle(BBCTheme.Colors.inkPrimary)
                                    Spacer()
                                    if station.name == store.preferences.commute.homeStation {
                                        Image(systemName: "checkmark")
                                            .foregroundStyle(BBCTheme.Colors.positive)
                                    }
                                }
                                .padding(.vertical, 8)
                                .padding(.horizontal, 10)
                            }
                            .buttonStyle(.plain)

                            if idx < displayedStations.count - 1 {
                                HairlineDivider()
                            }
                        }
                    }
                    .background(BBCTheme.Colors.canvas)
                    .clipShape(RoundedRectangle(cornerRadius: BBCTheme.Radius.control, style: .continuous))
                }

                if !store.preferences.commute.workplaceStation.isEmpty {
                    HStack {
                        Text(l10n.workplaceStationLabel)
                            .font(BBCTypography.caption)
                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                        Spacer()
                        Text(store.preferences.commute.workplaceStation)
                            .font(BBCTypography.captionBold)
                            .foregroundStyle(BBCTheme.Colors.inkPrimary)
                    }
                }

                HairlineDivider()

                commuteTimeControl(
                    toggleLabel: l10n.morningArrivalToggle,
                    pickerLabel: l10n.arriveByPrefix,
                    enabledKeyPath: \.useMorningArrivalTime,
                    timeKeyPath: \.morningArrivalTime,
                    fallbackHour: 7,
                    fallbackMinute: 39
                )

                HairlineDivider()

                commuteTimeControl(
                    toggleLabel: l10n.eveningDepartureToggle,
                    pickerLabel: l10n.departFromPrefix,
                    enabledKeyPath: \.useEveningDepartureTime,
                    timeKeyPath: \.eveningDepartureTime,
                    fallbackHour: 17,
                    fallbackMinute: 5
                )
            }
        }
    }

    private func homeWeatherSection(
        trimmedCity: String,
        savedCity: String,
        displayedPlaces: [SavedWeatherPlace]
    ) -> some View {
        SectionContainer {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.sm) {
                HStack(spacing: BBCTheme.Spacing.xs) {
                    Image(systemName: "cloud.sun.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(BBCTheme.Colors.brandBlue)
                    Text(l10n.homeWeatherLabel)
                        .font(BBCTypography.cardTitle)
                        .foregroundStyle(BBCTheme.Colors.inkPrimary)
                    Spacer()
                    if !savedCity.isEmpty {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 11, weight: .semibold))
                            Text(savedCity)
                                .lineLimit(1)
                        }
                        .font(BBCTypography.captionBold)
                        .foregroundStyle(BBCTheme.Colors.positive)
                    }
                }

                HStack(spacing: BBCTheme.Spacing.xs) {
                    TextField(l10n.searchCityPlaceholder, text: $homeCityQuery)
                        .font(BBCTypography.body)
                        .autocorrectionDisabled()
                        .padding(10)
                        .background(BBCTheme.Colors.canvas)
                        .clipShape(RoundedRectangle(cornerRadius: BBCTheme.Radius.control, style: .continuous))
                        .onSubmit(triggerWeatherSearch)

                    Button(action: triggerWeatherSearch) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(BBCTheme.Colors.brandPrimary)
                            .frame(width: 36, height: 36)
                            .background(BBCTheme.Colors.canvas)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                }

                Text(l10n.searchAnyPlaceHint)
                    .font(BBCTypography.caption)
                    .foregroundStyle(BBCTheme.Colors.inkSecondary)

                if !trimmedCity.isEmpty && trimmedCity != savedCity {
                    Button {
                        applyCustomHomeCity(trimmedCity)
                    } label: {
                        HStack(spacing: BBCTheme.Spacing.xs) {
                            Image(systemName: "plus.circle.fill")
                                .font(.system(size: 14, weight: .semibold))
                            Text(l10n.useCustomPlaceLabel(trimmedCity))
                                .font(BBCTypography.captionBold)
                            Spacer()
                        }
                        .foregroundStyle(BBCTheme.Colors.brandPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(BBCTheme.Colors.brandPrimary.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: BBCTheme.Radius.control, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }

                if isSearchingWeather {
                    ProgressView().controlSize(.small)
                } else if !displayedPlaces.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(displayedPlaces.enumerated()), id: \.element.id) { idx, place in
                            Button {
                                store.updatePreferences { $0.weather.homePlace = place }
                                homeCityQuery = place.name
                                weatherResults = []
                                Task { await store.refreshWeather() }
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(place.name)
                                            .font(BBCTypography.bodyMedium)
                                            .foregroundStyle(BBCTheme.Colors.inkPrimary)
                                        if !place.subtitle.isEmpty {
                                            Text(place.subtitle)
                                                .font(BBCTypography.caption)
                                                .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                        }
                                    }
                                    Spacer()
                                }
                                .padding(.vertical, 8)
                                .padding(.horizontal, 10)
                            }
                            .buttonStyle(.plain)

                            if idx < displayedPlaces.count - 1 {
                                HairlineDivider()
                            }
                        }
                    }
                    .background(BBCTheme.Colors.canvas)
                    .clipShape(RoundedRectangle(cornerRadius: BBCTheme.Radius.control, style: .continuous))
                }

                if let workPlace = store.preferences.weather.workplacePlace {
                    HStack {
                        Text(l10n.workplaceWeatherLabel)
                            .font(BBCTypography.caption)
                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                        Spacer()
                        Text(workPlace.name)
                            .font(BBCTypography.captionBold)
                            .foregroundStyle(BBCTheme.Colors.inkPrimary)
                    }
                }
            }
        }
    }

    private func campusOptionRow(_ campus: BBCCampus) -> some View {
        let selected = store.preferences.commute.selectedCampus == campus
        return Button {
            store.selectBBCCampus(campus)
        } label: {
            HStack(spacing: BBCTheme.Spacing.sm) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(campus.displayName)
                            .font(BBCTypography.cardTitle)
                            .foregroundStyle(BBCTheme.Colors.inkPrimary)
                        Text("· \(campus.workplaceLabel)")
                            .font(BBCTypography.captionBold)
                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                    }
                    Text(campus.streetAddress)
                        .font(BBCTypography.caption)
                        .foregroundStyle(BBCTheme.Colors.inkSecondary)
                    HStack(spacing: 4) {
                        Image(systemName: "tram.fill")
                            .font(.system(size: 10, weight: .semibold))
                        Text(campus.nearestSBBStation)
                            .font(BBCTypography.caption)
                    }
                    .foregroundStyle(selected ? BBCTheme.Colors.brandPrimary : BBCTheme.Colors.inkTertiary)
                }

                Spacer()

                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18))
                    .foregroundStyle(selected ? BBCTheme.Colors.brandPrimary : BBCTheme.Colors.inkTertiary)
            }
            .padding(BBCTheme.Spacing.sm)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(BBCTheme.Colors.canvas)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(
                        selected ? BBCTheme.Colors.brandPrimary : BBCTheme.Colors.border,
                        lineWidth: selected ? 1.5 : BBCTheme.Border.hairline
                    )
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Step 3: Accounts & Calendars

    private var accountsStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.md) {
                Text(l10n.connectSubtitle)
                    .font(BBCTypography.body)
                    .foregroundStyle(BBCTheme.Colors.inkSecondary)

                extranetAccountCard
                moodleAccountCard
                tamAccountCard
                calendarAccessCard

                Button(l10n.onboardingSkipStep) {
                    withAnimation(.easeInOut(duration: 0.22)) {
                        if currentStep < totalSteps - 1 {
                            currentStep += 1
                        }
                    }
                }
                .buttonStyle(BBCSecondaryButtonStyle())
            }
            .padding(BBCTheme.Spacing.md)
        }
    }

    private var extranetAccountCard: some View {
        SectionContainer {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.sm) {
                HStack(spacing: BBCTheme.Spacing.sm) {
                    iconTile("building.columns", tint: BBCTheme.Colors.brandBlue)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("BBCAG Extranet")
                            .font(BBCTypography.sectionTitle)
                            .foregroundStyle(BBCTheme.Colors.inkPrimary)
                        Text(l10n.extranetSubtitle)
                            .font(BBCTypography.caption)
                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                    }
                    Spacer()
                    SourceBadge(connection: store.extranetConnection, l10n: l10n)
                }

                if case .error(let message) = store.extranetConnection {
                    StatusBanner(severity: .error, message: message)
                }

                if store.extranetConnection.isConnected {
                    HStack(spacing: BBCTheme.Spacing.xs) {
                        Button(l10n.reconnect) {
                            store.beginExtranetSignIn()
                        }
                        .buttonStyle(CompactAuthPillButtonStyle(variant: .secondary))

                        Button(l10n.signOut) {
                            Task { await store.logoutExtranet() }
                        }
                        .buttonStyle(CompactAuthPillButtonStyle(variant: .neutral))
                    }
                } else {
                    Button {
                        store.beginExtranetSignIn()
                    } label: {
                        Text(store.extranetConnection == .connecting ? l10n.openingExtranetLogin : l10n.signInExtranet)
                    }
                    .buttonStyle(CompactAuthPillButtonStyle(variant: .primary))
                    .disabled(store.extranetConnection == .connecting)
                }
            }
        }
    }

    private var moodleAccountCard: some View {
        SectionContainer {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.sm) {
                HStack(spacing: BBCTheme.Spacing.sm) {
                    iconTile("book.closed", tint: BBCTheme.Colors.brandMagenta)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("BBCAG Moodle")
                            .font(BBCTypography.sectionTitle)
                            .foregroundStyle(BBCTheme.Colors.inkPrimary)
                        Text(l10n.moodleSubtitle)
                            .font(BBCTypography.caption)
                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                    }
                    Spacer()
                    SourceBadge(connection: store.moodleConnection, l10n: l10n)
                }

                if case .error(let message) = store.moodleConnection {
                    StatusBanner(severity: .error, message: message)
                }

                if store.moodleConnection.isConnected {
                    HStack(spacing: BBCTheme.Spacing.xs) {
                        Button(l10n.reconnect) {
                            Task { await store.signInMoodleWithSSO() }
                        }
                        .buttonStyle(CompactAuthPillButtonStyle(variant: .secondary))

                        Button(l10n.signOut) {
                            store.logoutMoodle()
                        }
                        .buttonStyle(CompactAuthPillButtonStyle(variant: .neutral))
                    }
                } else {
                    Button {
                        Task { await store.signInMoodleWithSSO() }
                    } label: {
                        Text(store.moodleConnection == .connecting ? l10n.connectingMoodle : l10n.signInMoodleSSO)
                    }
                    .buttonStyle(CompactAuthPillButtonStyle(variant: .primary))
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
                                .background(BBCTheme.Colors.canvas)
                                .clipShape(RoundedRectangle(cornerRadius: BBCTheme.Radius.control, style: .continuous))

                            SecureField(l10n.passwordPlaceholder, text: $moodlePassword)
                                .textContentType(.password)
                                .padding(10)
                                .background(BBCTheme.Colors.canvas)
                                .clipShape(RoundedRectangle(cornerRadius: BBCTheme.Radius.control, style: .continuous))

                            Button(l10n.signInWithCredentials) {
                                let user = moodleUsername
                                let pass = moodlePassword
                                moodlePassword = ""
                                Task { await store.signInMoodleWithCredentials(username: user, password: pass) }
                            }
                            .buttonStyle(CompactAuthPillButtonStyle(variant: .secondary))
                            .disabled(
                                moodleUsername.trimmingCharacters(in: .whitespaces).isEmpty
                                    || moodlePassword.isEmpty
                                    || store.moodleConnection == .connecting
                            )
                        }
                        .padding(.top, BBCTheme.Spacing.xs)
                    }
                    .font(BBCTypography.captionBold)
                    .foregroundStyle(BBCTheme.Colors.inkSecondary)
                }
            }
        }
    }

    private var tamAccountCard: some View {
        SectionContainer { TAMConnectionsView(store: store) }
    }

    private var calendarAccessCard: some View {
        SectionContainer {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.sm) {
                HStack(spacing: BBCTheme.Spacing.sm) {
                    iconTile("calendar.badge.plus", tint: BBCTheme.Colors.mysticBlue)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l10n.outlookDeviceSection)
                            .font(BBCTypography.sectionTitle)
                            .foregroundStyle(BBCTheme.Colors.inkPrimary)
                        Text(l10n.outlookConnectPrompt)
                            .font(BBCTypography.caption)
                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                    }
                    Spacer()
                    if store.deviceCalendarAuthStatus == .fullAccess {
                        SourceBadge(label: l10n.connected, color: BBCTheme.Colors.positive)
                    }
                }

                switch store.deviceCalendarAuthStatus {
                case .fullAccess:
                    if !store.availableDeviceCalendars.isEmpty {
                        Text("\(store.preferences.selectedDeviceCalendarIDs.count) / \(store.availableDeviceCalendars.count)")
                            .font(BBCTypography.caption)
                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                            .bbcNumeric()
                    }
                case .denied, .restricted:
                    StatusBanner(
                        severity: .warning,
                        message: l10n.calendarAccessDenied,
                        actionTitle: l10n.open,
                        action: {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                    )
                default:
                    Button(l10n.connectOutlookCalendars) {
                        Task { await store.requestDeviceCalendarAccess() }
                    }
                    .buttonStyle(CompactAuthPillButtonStyle(variant: .primary))
                }
            }
        }
    }

    // MARK: - Step 4: Notifications

    private var notificationsStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.md) {
                SectionContainer {
                    VStack(alignment: .leading, spacing: BBCTheme.Spacing.sm) {
                        HStack(spacing: BBCTheme.Spacing.sm) {
                            iconTile("bell.badge.fill", tint: BBCTheme.Colors.brandPrimary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(l10n.settingsNotifications)
                                    .font(BBCTypography.sectionTitle)
                                    .foregroundStyle(BBCTheme.Colors.inkPrimary)
                            }
                            Spacer()
                            if store.notificationAuthGranted {
                                SourceBadge(label: l10n.connected, color: BBCTheme.Colors.positive)
                            }
                        }

                        Button(l10n.enableNotificationsLabel) {
                            Task {
                                await store.requestNotificationPermission()
                            }
                        }
                        .buttonStyle(EditorialActionButtonStyle(isPrimary: !store.notificationAuthGranted))
                    }
                }

                SectionContainer {
                    let items = NotificationCategoryItem.allItems(l10n: l10n)
                    VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            Toggle(isOn: Binding(
                                get: { store.preferences.notifications[keyPath: item.keyPath] },
                                set: { newValue in
                                    store.updatePreferences { $0.notifications[keyPath: item.keyPath] = newValue }
                                    store.syncNotificationSchedules()
                                }
                            )) {
                                Text(item.title)
                                    .font(BBCTypography.bodyMedium)
                                    .foregroundStyle(BBCTheme.Colors.inkPrimary)
                            }
                            .padding(.vertical, 4)

                            if index < items.count - 1 {
                                HairlineDivider()
                            }
                        }
                    }
                }
            }
            .padding(BBCTheme.Spacing.md)
        }
    }

    // MARK: - Helpers

    private var onboardingTAMSyncBinding: Binding<Bool> {
        Binding(
            get: { store.isShowingOnboarding && store.isShowingTAMSyncSheet },
            set: { newValue in
                if store.isShowingOnboarding {
                    store.isShowingTAMSyncSheet = newValue
                }
            }
        )
    }

    private var onboardingExtranetBinding: Binding<ExtranetAuthorizationRequest?> {
        Binding(
            get: { store.isShowingOnboarding ? store.activeExtranetAuthRequest : nil },
            set: { newValue in
                if store.isShowingOnboarding {
                    store.activeExtranetAuthRequest = newValue
                }
            }
        )
    }

    private var onboardingWebDestinationBinding: Binding<WebFallbackDestination?> {
        Binding(
            get: { store.isShowingOnboarding ? store.activeWebDestination : nil },
            set: { newValue in
                if store.isShowingOnboarding {
                    store.activeWebDestination = newValue
                }
            }
        )
    }

    private func syncDraftsFromStore() {
        tamSlugDraft = store.preferences.tam.schoolSlug
        tamICSURLDraft = store.preferences.tam.stundenplanICSURL
        homeStationQuery = store.preferences.commute.homeStation
        homeCityQuery = store.preferences.weather.homePlace?.name ?? ""
    }

    private func triggerStationSearch() {
        let trimmed = homeStationQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isSearchingStations = true
        Task {
            let results = Array((await store.searchSBBStations(query: trimmed)).prefix(8))
            let currentQuery = homeStationQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            let latestSaved = store.preferences.commute.homeStation.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !Task.isCancelled,
                  currentQuery == trimmed,
                  trimmed.caseInsensitiveCompare(latestSaved) != .orderedSame else {
                isSearchingStations = false
                return
            }
            stationResults = results
            isSearchingStations = false
        }
    }

    private func triggerWeatherSearch() {
        let trimmed = homeCityQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isSearchingWeather = true
        Task {
            let results = Array((await store.searchWeatherLocations(query: trimmed)).prefix(8))
            let currentQuery = homeCityQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            let latestSaved = store.preferences.weather.homePlace?.name.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !Task.isCancelled,
                  currentQuery == trimmed,
                  trimmed.caseInsensitiveCompare(latestSaved) != .orderedSame else {
                isSearchingWeather = false
                return
            }
            weatherResults = results
            isSearchingWeather = false
        }
    }

    private func runDebouncedStationSearch(query: String) async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let saved = store.preferences.commute.homeStation.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2,
              trimmed.caseInsensitiveCompare(saved) != .orderedSame else {
            stationResults = []
            isSearchingStations = false
            return
        }
        isSearchingStations = true
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else {
            isSearchingStations = false
            return
        }
        let results = await store.searchSBBStations(query: trimmed)
        let latestSaved = store.preferences.commute.homeStation.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !Task.isCancelled,
              trimmed.caseInsensitiveCompare(latestSaved) != .orderedSame else {
            stationResults = []
            isSearchingStations = false
            return
        }
        stationResults = Array(results.prefix(8))
        isSearchingStations = false
    }

    private func runDebouncedWeatherSearch(query: String) async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let saved = store.preferences.weather.homePlace?.name.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard trimmed.count >= 2,
              trimmed.caseInsensitiveCompare(saved) != .orderedSame else {
            weatherResults = []
            isSearchingWeather = false
            return
        }
        isSearchingWeather = true
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else {
            isSearchingWeather = false
            return
        }
        let results = await store.searchWeatherLocations(query: trimmed)
        let latestSaved = store.preferences.weather.homePlace?.name.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !Task.isCancelled,
              trimmed.caseInsensitiveCompare(latestSaved) != .orderedSame else {
            weatherResults = []
            isSearchingWeather = false
            return
        }
        weatherResults = Array(results.prefix(8))
        isSearchingWeather = false
    }

    private func applyCustomHomeStation(_ stationName: String) {
        store.updatePreferences { $0.commute.homeStation = stationName }
        homeStationQuery = stationName
        stationResults = []
        isSearchingStations = false
        Task { await store.refreshSBBConnections() }
    }

    private func applyCustomHomeCity(_ cityName: String) {
        let place: SavedWeatherPlace
        if let exactMatch = weatherResults.first(where: { $0.name.caseInsensitiveCompare(cityName) == .orderedSame }) {
            place = exactMatch
        } else {
            place = SavedWeatherPlace(
                id: "custom-\(cityName.lowercased())",
                name: cityName,
                region: nil,
                countryCode: "CH",
                latitude: 47.3769,
                longitude: 8.5417
            )
        }
        store.updatePreferences { $0.weather.homePlace = place }
        homeCityQuery = place.name
        weatherResults = []
        isSearchingWeather = false
        Task { await store.refreshWeather() }
    }

    @ViewBuilder
    private func commuteTimeControl(
        toggleLabel: String,
        pickerLabel: String,
        enabledKeyPath: WritableKeyPath<CommutePreferences, Bool>,
        timeKeyPath: WritableKeyPath<CommutePreferences, String>,
        fallbackHour: Int,
        fallbackMinute: Int
    ) -> some View {
        Toggle(isOn: Binding(
            get: { store.preferences.commute[keyPath: enabledKeyPath] },
            set: { enabled in
                store.updatePreferences { $0.commute[keyPath: enabledKeyPath] = enabled }
                Task { await store.refreshSBBConnections() }
            }
        )) {
            Text(toggleLabel)
                .font(BBCTypography.bodyMedium)
                .foregroundStyle(BBCTheme.Colors.inkPrimary)
        }

        if store.preferences.commute[keyPath: enabledKeyPath] {
            DatePicker(
                pickerLabel,
                selection: Binding(
                    get: {
                        dateFromHHmm(
                            store.preferences.commute[keyPath: timeKeyPath],
                            fallbackHour: fallbackHour,
                            fallbackMinute: fallbackMinute
                        )
                    },
                    set: { newDate in
                        let formatted = formatHHmm(newDate)
                        store.updatePreferences { $0.commute[keyPath: timeKeyPath] = formatted }
                        Task { await store.refreshSBBConnections() }
                    }
                ),
                displayedComponents: .hourAndMinute
            )
            .font(BBCTypography.bodyMedium)
            .foregroundStyle(BBCTheme.Colors.inkPrimary)
        }
    }

    private func iconTile(_ systemName: String, tint: Color) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 32, height: 32)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(tint.opacity(0.11))
            )
    }

    private func dateFromHHmm(_ hhmm: String, fallbackHour: Int, fallbackMinute: Int) -> Date {
        let parts = hhmm.split(separator: ":").compactMap { Int($0) }
        let hour = parts.count >= 1 ? min(23, max(0, parts[0])) : fallbackHour
        let minute = parts.count >= 2 ? min(59, max(0, parts[1])) : fallbackMinute
        var components = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        components.hour = hour
        components.minute = minute
        components.second = 0
        return Calendar.current.date(from: components) ?? Date()
    }

    private func formatHHmm(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar.current
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
}

private struct CompactAuthPillButtonStyle: ButtonStyle {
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
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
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

private struct EditorialActionButtonStyle: ButtonStyle {
    let isPrimary: Bool

    @ViewBuilder
    func makeBody(configuration: Configuration) -> some View {
        if isPrimary {
            BBCPrimaryButtonStyle().makeBody(configuration: configuration)
        } else {
            BBCSecondaryButtonStyle().makeBody(configuration: configuration)
        }
    }
}
