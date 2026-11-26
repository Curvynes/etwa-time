import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Compatibility wrapper presenting `OverviewSettingsContentView` inside a modal sheet.
struct DashboardCustomizeSheet: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss

    private var l10n: L10n {
        L10n(store.preferences.language)
    }

    var body: some View {
        NavigationStack {
            OverviewSettingsContentView(store: store)
                .navigationTitle(l10n.customizeOverview)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(l10n.done) { dismiss() }
                            .font(BBCTypography.controlLabel)
                    }
                }
        }
    }
}

/// Overview configuration list embedded directly in Settings -> Overview and `DashboardCustomizeSheet`.
struct OverviewSettingsContentView: View {
    @Bindable var store: AppStore

    // SBB station search state
    @State private var homeStationQuery = ""
    @State private var workplaceStationQuery = ""

    // Manual train form state
    @State private var manualLine = ""
    @State private var manualFrom = ""
    @State private var manualTo = ""
    @State private var manualDeparture = ""
    @State private var manualArrival = ""
    @State private var manualPlatform = ""

    // Weather search state
    @State private var homeCityQuery = ""
    @State private var workCityQuery = ""

    private enum RouteEndpoint {
        case home
        case workplace
    }

    private var l10n: L10n {
        L10n(store.preferences.language)
    }

    var body: some View {
        List {
            widgetsSection
            commuteSection
            weatherSection
        }
        .environment(\.editMode, .constant(.active))
        .scrollContentBackground(.hidden)
        .background(BBCTheme.Colors.canvas)
        .animation(
            .spring(response: 0.32, dampingFraction: 0.82),
            value: store.preferences.dashboardWidgets.map(\.id)
        )
        .onAppear {
            homeStationQuery = store.preferences.commute.homeStation
            workplaceStationQuery = store.preferences.commute.workplaceStation
            homeCityQuery = store.preferences.weather.homePlace?.name ?? ""
            workCityQuery = store.preferences.weather.workplacePlace?.name ?? ""
        }
    }

    // MARK: - Widgets & Ordering

    private var widgetsSection: some View {
        Section {
            ForEach(store.preferences.dashboardWidgets) { widget in
                Toggle(isOn: Binding(
                    get: {
                        store.preferences.dashboardWidgets
                            .first(where: { $0.id == widget.id })?.isEnabled ?? widget.isEnabled
                    },
                    set: { enabled in
                        store.updatePreferences { prefs in
                            guard let idx = prefs.dashboardWidgets.firstIndex(where: { $0.id == widget.id }),
                                  prefs.dashboardWidgets[idx].isEnabled != enabled else {
                                return
                            }
                            prefs.dashboardWidgets[idx].isEnabled = enabled
                        }
                    }
                )) {
                    Text(widget.kind.displayLabel(language: store.preferences.language))
                        .font(BBCTypography.bodyMedium)
                        .foregroundStyle(BBCTheme.Colors.inkPrimary)
                }
                .tint(BBCTheme.Colors.brandPrimary)
            }
            .onMove(perform: moveWidgets)
            .deleteDisabled(true)

            Button(l10n.resetToDefaults) {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                    store.updatePreferences { prefs in
                        prefs.dashboardWidgets = DashboardWidgetKind.defaultOrder.map {
                            DashboardWidgetConfig(kind: $0, isEnabled: true)
                        }
                    }
                }
            }
            .buttonStyle(.borderless)
            .font(BBCTypography.captionBold)
            .foregroundStyle(BBCTheme.Colors.brandPrimary)
        } header: {
            Text(l10n.overviewWidgetsSection)
        } footer: {
            Text(l10n.dragToReorderHint)
        }
    }

    private func moveWidgets(from source: IndexSet, to destination: Int) {
        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
            store.updatePreferences { prefs in
                prefs.dashboardWidgets.move(fromOffsets: source, toOffset: destination)
            }
        }
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }

    // MARK: - SBB & Manual Train Setup

    private var commuteSection: some View {
        Section {
            Picker("", selection: Binding(
                get: { store.preferences.commute.mode },
                set: { newMode in
                    store.updatePreferences { $0.commute.mode = newMode }
                    if newMode == .sbbAPI {
                        Task { await store.refreshSBBConnections() }
                    }
                }
            )) {
                ForEach(CommuteMode.allCases) { mode in
                    Text(mode.displayLabel(language: store.preferences.language)).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            if store.preferences.commute.mode == .sbbAPI {
                stationSearchBlock(
                    label: l10n.homeStationLabel,
                    savedName: store.preferences.commute.homeStation,
                    query: $homeStationQuery,
                    endpoint: .home
                )

                bbcCampusSelector(selectedCampus: selectedCommuteCampus)

                stationSearchBlock(
                    label: l10n.workplaceStationLabel,
                    savedName: store.preferences.commute.workplaceStation,
                    query: $workplaceStationQuery,
                    endpoint: .workplace
                )

                commuteTimeSetting(
                    toggleLabel: l10n.morningArrivalToggle,
                    pickerLabel: l10n.arriveByPrefix,
                    enabledKeyPath: \.useMorningArrivalTime,
                    timeKeyPath: \.morningArrivalTime,
                    fallbackHour: 7,
                    fallbackMinute: 39
                )

                commuteTimeSetting(
                    toggleLabel: l10n.eveningDepartureToggle,
                    pickerLabel: l10n.departFromPrefix,
                    enabledKeyPath: \.useEveningDepartureTime,
                    timeKeyPath: \.eveningDepartureTime,
                    fallbackHour: 17,
                    fallbackMinute: 5
                )

                if store.preferences.commute.hasConfiguredRoute {
                    Button {
                        store.swapCommuteDirection()
                    } label: {
                        HStack {
                            Label(l10n.reverseDirectionLabel, systemImage: "arrow.left.arrow.right")
                                .font(BBCTypography.bodyMedium)
                            Spacer()
                            Text("\(store.preferences.commute.activeFromStation) → \(store.preferences.commute.activeToStation)")
                                .font(BBCTypography.caption)
                                .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(.borderless)

                    if let preferred = store.preferences.commute.preferredTrainSignature {
                        HStack {
                            Text("\(l10n.preferredTrainLabel): \(preferred.replacingOccurrences(of: "|", with: " · "))")
                                .font(BBCTypography.caption)
                                .foregroundStyle(BBCTheme.Colors.inkSecondary)
                            Spacer()
                            Button(l10n.clearPreferredTrain, role: .destructive) {
                                store.updatePreferences { $0.commute.preferredTrainSignature = nil }
                            }
                            .buttonStyle(.borderless)
                            .font(BBCTypography.captionBold)
                        }
                    }
                }
            } else {
                ForEach(store.preferences.commute.manualTrains) { train in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(train.line) · \(train.fromStation) → \(train.toStation)")
                                .font(BBCTypography.bodyMedium)
                                .foregroundStyle(BBCTheme.Colors.inkPrimary)
                            Text("\(train.departureTime) – \(train.arrivalTime)\(train.platform.isEmpty ? "" : " · \(l10n.platformAbbrev) \(train.platform)")")
                                .font(BBCTypography.caption)
                                .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                .bbcNumeric()
                        }
                        Spacer()
                        Button(role: .destructive) {
                            store.updatePreferences { prefs in
                                prefs.commute.manualTrains.removeAll { $0.id == train.id }
                            }
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 13))
                                .foregroundStyle(BBCTheme.Colors.critical)
                        }
                        .buttonStyle(.plain)
                    }
                }

                VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
                    TextField(l10n.trainLinePlaceholder, text: $manualLine)
                        .font(BBCTypography.body)
                    TextField(l10n.homeStationLabel, text: $manualFrom)
                        .font(BBCTypography.body)
                    TextField(l10n.workplaceStationLabel, text: $manualTo)
                        .font(BBCTypography.body)
                    HStack(spacing: BBCTheme.Spacing.xs) {
                        TextField(l10n.trainDeparturePlaceholder, text: $manualDeparture)
                            .font(BBCTypography.caption)
                            .bbcNumeric()
                        TextField(l10n.trainArrivalPlaceholder, text: $manualArrival)
                            .font(BBCTypography.caption)
                            .bbcNumeric()
                        TextField(l10n.trainPlatformPlaceholder, text: $manualPlatform)
                            .font(BBCTypography.caption)
                    }
                    Button(l10n.addLabel) {
                        let entry = ManualTrainEntry(
                            line: manualLine.trimmingCharacters(in: .whitespacesAndNewlines),
                            fromStation: manualFrom.trimmingCharacters(in: .whitespacesAndNewlines),
                            toStation: manualTo.trimmingCharacters(in: .whitespacesAndNewlines),
                            departureTime: manualDeparture.trimmingCharacters(in: .whitespacesAndNewlines),
                            arrivalTime: manualArrival.trimmingCharacters(in: .whitespacesAndNewlines),
                            platform: manualPlatform.trimmingCharacters(in: .whitespacesAndNewlines)
                        )
                        guard !entry.fromStation.isEmpty || !entry.departureTime.isEmpty else { return }
                        store.updatePreferences { $0.commute.manualTrains.append(entry) }
                        manualLine = ""
                        manualFrom = ""
                        manualTo = ""
                        manualDeparture = ""
                        manualArrival = ""
                        manualPlatform = ""
                    }
                    .buttonStyle(.borderless)
                    .font(BBCTypography.captionBold)
                    .foregroundStyle(BBCTheme.Colors.brandPrimary)
                }
                .padding(.vertical, 4)
            }
        } header: {
            Text(l10n.trainTodayTitle)
        } footer: {
            if store.preferences.commute.mode == .sbbAPI {
                Text(l10n.tapToPinTrainHint)
            }
        }
    }

    @ViewBuilder
    private func stationSearchBlock(
        label: String,
        savedName: String,
        query: Binding<String>,
        endpoint: RouteEndpoint
    ) -> some View {
        PlaceSearchBlock(
            label: label,
            placeholder: l10n.searchStationPlaceholder,
            savedName: savedName,
            hintText: l10n.searchAnyPlaceHint,
            clearTitle: nil,
            clearAccessibilityLabel: nil,
            query: query,
            itemID: \.stableID,
            useCustomLabel: { l10n.useCustomPlaceLabel($0) },
            onClear: nil,
            onSearch: { trimmed in
                await store.searchSBBStations(query: trimmed)
            },
            onSelect: { station in
                query.wrappedValue = station.name
                saveStationName(station.name, endpoint: endpoint)
                Task { await store.refreshSBBConnections() }
            },
            onUseCustom: { customName in
                query.wrappedValue = customName
                saveStationName(customName, endpoint: endpoint)
                Task { await store.refreshSBBConnections() }
            },
            resultRow: { station, savedTrimmed in
                HStack {
                    Text(station.name)
                        .font(BBCTypography.captionBold)
                        .foregroundStyle(BBCTheme.Colors.inkPrimary)
                    Spacer()
                    if station.name == savedTrimmed {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12))
                            .foregroundStyle(BBCTheme.Colors.positive)
                    }
                }
                .padding(.vertical, 4)
            }
        )
    }

    private func saveStationName(_ stationName: String, endpoint: RouteEndpoint) {
        store.updatePreferences { prefs in
            if endpoint == .home {
                prefs.commute.homeStation = stationName
            } else {
                prefs.commute.workplaceStation = stationName
                if prefs.commute.selectedCampus?.nearestSBBStation != stationName {
                    prefs.commute.selectedCampus = nil
                }
            }
        }
    }

    // MARK: - Weather Configuration

    private var weatherSection: some View {
        Section {
            weatherSearchBlock(
                label: l10n.homeWeatherLabel,
                savedPlace: store.preferences.weather.homePlace,
                query: $homeCityQuery,
                endpoint: .home
            )

            bbcCampusSelector(selectedCampus: selectedWeatherCampus)

            weatherSearchBlock(
                label: l10n.workplaceWeatherLabel,
                savedPlace: store.preferences.weather.workplacePlace,
                query: $workCityQuery,
                endpoint: .workplace
            )
        } header: {
            Text(l10n.weatherTitle)
        }
    }

    @ViewBuilder
    private func weatherSearchBlock(
        label: String,
        savedPlace: SavedWeatherPlace?,
        query: Binding<String>,
        endpoint: RouteEndpoint
    ) -> some View {
        PlaceSearchBlock(
            label: label,
            placeholder: l10n.searchCityPlaceholder,
            savedName: savedPlace?.name ?? "",
            hintText: l10n.searchAnyPlaceHint,
            clearTitle: savedPlace != nil ? l10n.clearLabel : nil,
            clearAccessibilityLabel: savedPlace.map { "Clear \($0.name)" },
            query: query,
            itemID: \.id,
            useCustomLabel: { l10n.useCustomPlaceLabel($0) },
            onClear: savedPlace == nil ? nil : {
                query.wrappedValue = ""
                saveWeatherPlace(nil, endpoint: endpoint)
                Task { await store.refreshWeather() }
            },
            onSearch: { trimmed in
                await store.searchWeatherLocations(query: trimmed)
            },
            onSelect: { place in
                query.wrappedValue = place.name
                saveWeatherPlace(place, endpoint: endpoint)
                Task { await store.refreshWeather() }
            },
            onUseCustom: { customName in
                query.wrappedValue = customName
                // Save immediately so custom villages/addresses work offline without waiting on geocoding.
                let fallbackPlace = SavedWeatherPlace(
                    id: "custom-\(customName.lowercased())",
                    name: customName,
                    region: nil,
                    countryCode: "CH",
                    latitude: 47.3769,
                    longitude: 8.5417
                )
                saveWeatherPlace(fallbackPlace, endpoint: endpoint)
                Task {
                    if !store.isOffline {
                        let matches = await store.searchWeatherLocations(query: customName)
                        if let best = matches.first(where: {
                            $0.name.caseInsensitiveCompare(customName) == .orderedSame
                        }) ?? matches.first {
                            let currentSaved = endpoint == .home
                                ? store.preferences.weather.homePlace?.name
                                : store.preferences.weather.workplacePlace?.name
                            if currentSaved == customName {
                                saveWeatherPlace(
                                    SavedWeatherPlace(
                                        id: best.id,
                                        name: customName,
                                        region: best.region,
                                        countryCode: best.countryCode,
                                        latitude: best.latitude,
                                        longitude: best.longitude
                                    ),
                                    endpoint: endpoint
                                )
                            }
                        }
                    }
                    await store.refreshWeather()
                }
            },
            resultRow: { place, savedTrimmed in
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(place.name)
                            .font(BBCTypography.captionBold)
                            .foregroundStyle(BBCTheme.Colors.inkPrimary)
                        if !place.subtitle.isEmpty {
                            Text(place.subtitle)
                                .font(BBCTypography.caption)
                                .foregroundStyle(BBCTheme.Colors.inkSecondary)
                        }
                    }
                    Spacer()
                    if place.name == savedTrimmed {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12))
                            .foregroundStyle(BBCTheme.Colors.positive)
                    }
                }
                .padding(.vertical, 3)
            }
        )
    }

    private func saveWeatherPlace(_ place: SavedWeatherPlace?, endpoint: RouteEndpoint) {
        store.updatePreferences { prefs in
            if endpoint == .home {
                prefs.weather.homePlace = place
            } else {
                prefs.weather.workplacePlace = place
            }
        }
    }

    @ViewBuilder
    private func bbcCampusSelector(selectedCampus: BBCCampus?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(l10n.bbcCampusesLabel)
                .font(BBCTypography.captionBold)
                .foregroundStyle(BBCTheme.Colors.inkSecondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: BBCTheme.Spacing.xs) {
                    ForEach(BBCCampus.allCases) { campus in
                        let selected = selectedCampus == campus
                        Button {
                            selectCampus(campus)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 4) {
                                    Text(campus.displayName)
                                        .font(BBCTypography.captionBold)
                                        .foregroundStyle(selected ? BBCTheme.Colors.brandPrimary : BBCTheme.Colors.inkPrimary)
                                    Spacer(minLength: 4)
                                    if selected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(BBCTheme.Colors.brandPrimary)
                                    }
                                }

                                Text(campus.streetAddress)
                                    .font(BBCTypography.badge)
                                    .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                    .lineLimit(1)

                                HStack(spacing: 4) {
                                    Image(systemName: "tram.fill")
                                        .font(.system(size: 9, weight: .semibold))
                                    Text(campus.nearestSBBStation)
                                        .lineLimit(1)
                                }
                                .font(BBCTypography.badge)
                                .foregroundStyle(selected ? BBCTheme.Colors.brandPrimary : BBCTheme.Colors.inkTertiary)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .frame(minWidth: 168, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(selected ? BBCTheme.Colors.brandPrimary.opacity(0.10) : BBCTheme.Colors.surfaceSubtle)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(
                                        selected ? BBCTheme.Colors.brandPrimary : BBCTheme.Colors.border,
                                        lineWidth: selected ? 1.5 : BBCTheme.Border.hairline
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .padding(.vertical, 4)
    }

    private func selectCampus(_ campus: BBCCampus) {
        workplaceStationQuery = campus.nearestSBBStation
        workCityQuery = campus.weatherPlace.name
        store.selectBBCCampus(campus)
    }

    private var selectedCommuteCampus: BBCCampus? {
        let commute = store.preferences.commute
        return commute.selectedCampus
            ?? BBCCampus.allCases.first { $0.nearestSBBStation == commute.workplaceStation }
    }

    private var selectedWeatherCampus: BBCCampus? {
        guard let place = store.preferences.weather.workplacePlace else { return nil }
        return BBCCampus.allCases.first { $0.weatherPlace.id == place.id }
    }

    @ViewBuilder
    private func commuteTimeSetting(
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
                guard store.preferences.commute[keyPath: enabledKeyPath] != enabled else { return }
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
                selection: commuteTimeBinding(timeKeyPath, fallbackHour: fallbackHour, fallbackMinute: fallbackMinute),
                displayedComponents: .hourAndMinute
            )
            .font(BBCTypography.bodyMedium)
            .foregroundStyle(BBCTheme.Colors.inkPrimary)
            .environment(\.locale, store.preferences.language.locale)
        }
    }

    private func commuteTimeBinding(
        _ keyPath: WritableKeyPath<CommutePreferences, String>,
        fallbackHour: Int,
        fallbackMinute: Int
    ) -> Binding<Date> {
        Binding(
            get: {
                dateFromHHmm(
                    store.preferences.commute[keyPath: keyPath],
                    fallbackHour: fallbackHour,
                    fallbackMinute: fallbackMinute
                )
            },
            set: { newDate in
                let formatted = formatHHmm(newDate)
                guard store.preferences.commute[keyPath: keyPath] != formatted else { return }
                store.updatePreferences { $0.commute[keyPath: keyPath] = formatted }
                Task { await store.refreshSBBConnections() }
            }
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

/// Shared debounced autocomplete search block with immediate custom-place fallback for stations and cities.
private struct PlaceSearchBlock<Item, RowContent: View>: View {
    let label: String
    let placeholder: String
    let savedName: String
    let hintText: String
    let clearTitle: String?
    let clearAccessibilityLabel: String?
    @Binding var query: String
    let itemID: KeyPath<Item, String>
    let useCustomLabel: (String) -> String
    let onClear: (() -> Void)?
    let onSearch: (String) async -> [Item]
    let onSelect: (Item) -> Void
    let onUseCustom: (String) -> Void
    @ViewBuilder let resultRow: (Item, String) -> RowContent

    @State private var results: [Item] = []
    @State private var isSearching = false
    @State private var isExpanded = false

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var savedTrimmed: String {
        savedName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var showsCustomFallback: Bool {
        !trimmedQuery.isEmpty && trimmedQuery != savedTrimmed
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label)
                    .font(BBCTypography.captionBold)
                    .foregroundStyle(BBCTheme.Colors.inkSecondary)
                Spacer()
                if let clearTitle, let onClear {
                    Button(clearTitle, role: .destructive) {
                        results = []
                        isExpanded = false
                        onClear()
                    }
                    .font(BBCTypography.caption)
                    .buttonStyle(.plain)
                    .accessibilityLabel(clearAccessibilityLabel ?? clearTitle)
                }
            }

            HStack(spacing: BBCTheme.Spacing.xs) {
                TextField(placeholder, text: $query)
                    .font(BBCTypography.body)
                    .autocorrectionDisabled()
                    .onSubmit(triggerImmediateSearch)

                if !query.isEmpty {
                    Button {
                        query = ""
                        results = []
                        isExpanded = false
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(BBCTheme.Colors.inkTertiary)
                    }
                    .buttonStyle(.plain)
                }

                Button(action: triggerImmediateSearch) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(BBCTheme.Colors.brandPrimary)
                }
                .buttonStyle(.plain)
            }

            Text(hintText)
                .font(BBCTypography.caption)
                .foregroundStyle(BBCTheme.Colors.inkTertiary)
                .fixedSize(horizontal: false, vertical: true)

            if showsCustomFallback {
                Button {
                    let chosen = trimmedQuery
                    isExpanded = false
                    results = []
                    isSearching = false
                    onUseCustom(chosen)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(BBCTheme.Colors.brandPrimary)
                        Text(useCustomLabel(trimmedQuery))
                            .font(BBCTypography.captionBold)
                            .foregroundStyle(BBCTheme.Colors.brandPrimary)
                            .multilineTextAlignment(.leading)
                        Spacer()
                    }
                    .padding(.vertical, 5)
                    .padding(.horizontal, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(BBCTheme.Colors.brandPrimary.opacity(0.08))
                    )
                }
                .buttonStyle(.plain)
            }

            if isSearching {
                ProgressView().controlSize(.small)
            } else if isExpanded && !results.isEmpty {
                ForEach(Array(results.prefix(8)), id: itemID) { item in
                    Button {
                        onSelect(item)
                        isExpanded = false
                        results = []
                        isSearching = false
                    } label: {
                        resultRow(item, savedTrimmed)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.vertical, 4)
        .task(id: query) {
            let current = trimmedQuery
            let saved = savedTrimmed
            guard current.count >= 2, current != saved else {
                results = []
                isSearching = false
                if current.isEmpty || current == saved {
                    isExpanded = false
                }
                return
            }
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            await runSearch(for: current)
        }
        .onChange(of: savedName) { _, newValue in
            let saved = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedQuery == saved {
                isExpanded = false
                results = []
                isSearching = false
            }
        }
    }

    private func triggerImmediateSearch() {
        let current = trimmedQuery
        guard !current.isEmpty else { return }
        Task {
            await runSearch(for: current)
        }
    }

    private func runSearch(for current: String) async {
        isExpanded = true
        isSearching = true
        let found = await onSearch(current)
        guard !Task.isCancelled,
              trimmedQuery == current,
              current != savedTrimmed else {
            isSearching = false
            return
        }
        results = Array(found.prefix(8))
        isSearching = false
    }
}
