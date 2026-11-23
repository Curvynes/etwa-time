import SwiftUI

/// Lets the student configure Overview widgets, SBB commute or manual trains,
/// Home & Workplace weather locations, and manual exam entries.
struct DashboardCustomizeSheet: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss

    // SBB station search state
    @State private var homeStationQuery = ""
    @State private var workplaceStationQuery = ""
    @State private var activeStationField: RouteEndpoint?
    @State private var stationResults: [SBBStation] = []
    @State private var isSearchingStations = false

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
    @State private var activeWeatherField: RouteEndpoint?
    @State private var weatherResults: [SavedWeatherPlace] = []
    @State private var isSearchingWeather = false

    // Manual exam form state
    @State private var examTitle = ""
    @State private var examSubject = ""
    @State private var examLocation = ""
    @State private var examDate = Date().addingTimeInterval(60 * 60 * 24 * 3)

    private enum RouteEndpoint {
        case home
        case workplace
    }

    private var l10n: L10n {
        L10n(store.preferences.language)
    }

    var body: some View {
        NavigationStack {
            List {
                widgetsSection
                commuteSection
                weatherSection
                manualExamsSection
            }
            .scrollContentBackground(.hidden)
            .background(BBCTheme.Colors.canvas)
            .navigationTitle(l10n.customizeOverview)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(l10n.done) { dismiss() }
                        .font(BBCTypography.controlLabel)
                }
            }
            .onAppear {
                homeStationQuery = store.preferences.commute.homeStation
                workplaceStationQuery = store.preferences.commute.workplaceStation
                homeCityQuery = store.preferences.weather.homePlace?.name ?? ""
                workCityQuery = store.preferences.weather.workplacePlace?.name ?? ""
            }
        }
    }

    // MARK: - Widgets & Ordering

    private var widgetsSection: some View {
        Section {
            ForEach(Array(store.preferences.dashboardWidgets.enumerated()), id: \.element.id) { index, widget in
                HStack(spacing: BBCTheme.Spacing.xs) {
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

                    HStack(spacing: 4) {
                        Button {
                            moveWidget(id: widget.id, offset: -1)
                        } label: {
                            Image(systemName: "chevron.up")
                                .font(.system(size: 11, weight: .semibold))
                                .padding(6)
                        }
                        .buttonStyle(.borderless)
                        .disabled(index == 0)
                        .foregroundStyle(index == 0 ? BBCTheme.Colors.inkTertiary : BBCTheme.Colors.brandPrimary)

                        Button {
                            moveWidget(id: widget.id, offset: 1)
                        } label: {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 11, weight: .semibold))
                                .padding(6)
                        }
                        .buttonStyle(.borderless)
                        .disabled(index == store.preferences.dashboardWidgets.count - 1)
                        .foregroundStyle(index == store.preferences.dashboardWidgets.count - 1 ? BBCTheme.Colors.inkTertiary : BBCTheme.Colors.brandPrimary)
                    }
                }
            }

            Button(l10n.resetToDefaults) {
                store.updatePreferences { prefs in
                    prefs.dashboardWidgets = DashboardWidgetKind.defaultOrder.map {
                        DashboardWidgetConfig(kind: $0, isEnabled: true)
                    }
                }
            }
            .font(BBCTypography.captionBold)
            .foregroundStyle(BBCTheme.Colors.brandPrimary)
        } header: {
            Text(l10n.overviewWidgetsSection)
        }
    }

    private func moveWidget(id: String, offset: Int) {
        guard let index = store.preferences.dashboardWidgets.firstIndex(where: { $0.id == id }) else { return }
        let target = index + offset
        guard store.preferences.dashboardWidgets.indices.contains(target) else { return }
        withAnimation(.easeInOut(duration: 0.2)) {
            store.updatePreferences { prefs in
                prefs.dashboardWidgets.swapAt(index, target)
            }
        }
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

                    if let preferred = store.preferences.commute.preferredTrainSignature {
                        HStack {
                            Text("\(l10n.preferredTrainLabel): \(preferred.replacingOccurrences(of: "|", with: " · "))")
                                .font(BBCTypography.caption)
                                .foregroundStyle(BBCTheme.Colors.inkSecondary)
                            Spacer()
                            Button(l10n.clearPreferredTrain, role: .destructive) {
                                store.updatePreferences { $0.commute.preferredTrainSignature = nil }
                            }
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
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(BBCTypography.captionBold)
                .foregroundStyle(BBCTheme.Colors.inkSecondary)

            HStack(spacing: BBCTheme.Spacing.xs) {
                TextField(l10n.searchStationPlaceholder, text: query)
                    .font(BBCTypography.body)
                    .autocorrectionDisabled()
                    .onSubmit {
                        triggerStationSearch(query: query.wrappedValue, endpoint: endpoint)
                    }

                Button {
                    triggerStationSearch(query: query.wrappedValue, endpoint: endpoint)
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(BBCTheme.Colors.brandPrimary)
                }
                .buttonStyle(.plain)
            }

            if activeStationField == endpoint {
                if isSearchingStations {
                    ProgressView().controlSize(.small)
                } else {
                    ForEach(stationResults.prefix(5), id: \.stableID) { station in
                        Button {
                            query.wrappedValue = station.name
                            store.updatePreferences { prefs in
                                if endpoint == .home {
                                    prefs.commute.homeStation = station.name
                                } else {
                                    prefs.commute.workplaceStation = station.name
                                    if prefs.commute.selectedCampus?.nearestSBBStation != station.name {
                                        prefs.commute.selectedCampus = nil
                                    }
                                }
                            }
                            activeStationField = nil
                            stationResults = []
                            Task { await store.refreshSBBConnections() }
                        } label: {
                            HStack {
                                Text(station.name)
                                    .font(BBCTypography.captionBold)
                                    .foregroundStyle(BBCTheme.Colors.inkPrimary)
                                Spacer()
                                if station.name == savedName {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 12))
                                        .foregroundStyle(BBCTheme.Colors.positive)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func triggerStationSearch(query: String, endpoint: RouteEndpoint) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        activeStationField = endpoint
        isSearchingStations = true
        Task {
            let results = await store.searchSBBStations(query: trimmed)
            stationResults = results
            isSearchingStations = false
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
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label)
                    .font(BBCTypography.captionBold)
                    .foregroundStyle(BBCTheme.Colors.inkSecondary)
                Spacer()
                if let savedPlace {
                    Button(l10n.clearLabel, role: .destructive) {
                        query.wrappedValue = ""
                        store.updatePreferences { prefs in
                            if endpoint == .home {
                                prefs.weather.homePlace = nil
                            } else {
                                prefs.weather.workplacePlace = nil
                            }
                        }
                        Task { await store.refreshWeather() }
                    }
                    .font(BBCTypography.caption)
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear \(savedPlace.name)")
                }
            }

            HStack(spacing: BBCTheme.Spacing.xs) {
                TextField(l10n.searchCityPlaceholder, text: query)
                    .font(BBCTypography.body)
                    .autocorrectionDisabled()
                    .onSubmit {
                        triggerWeatherSearch(query: query.wrappedValue, endpoint: endpoint)
                    }

                Button {
                    triggerWeatherSearch(query: query.wrappedValue, endpoint: endpoint)
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(BBCTheme.Colors.brandPrimary)
                }
                .buttonStyle(.plain)
            }

            if activeWeatherField == endpoint {
                if isSearchingWeather {
                    ProgressView().controlSize(.small)
                } else {
                    ForEach(weatherResults.prefix(5)) { place in
                        Button {
                            query.wrappedValue = place.name
                            store.updatePreferences { prefs in
                                if endpoint == .home {
                                    prefs.weather.homePlace = place
                                } else {
                                    prefs.weather.workplacePlace = place
                                }
                            }
                            activeWeatherField = nil
                            weatherResults = []
                            Task { await store.refreshWeather() }
                        } label: {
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
                            }
                            .padding(.vertical, 3)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func triggerWeatherSearch(query: String, endpoint: RouteEndpoint) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        activeWeatherField = endpoint
        isSearchingWeather = true
        Task {
            let results = await store.searchWeatherLocations(query: trimmed)
            weatherResults = results
            isSearchingWeather = false
        }
    }

    // MARK: - Manual Exams

    private var manualExamsSection: some View {
        Section {
            ForEach(store.preferences.manualExams) { exam in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(exam.title)
                            .font(BBCTypography.bodyMedium)
                            .foregroundStyle(BBCTheme.Colors.inkPrimary)
                        Text("\(exam.subject) · \(examDateFormatter.string(from: exam.date))")
                            .font(BBCTypography.caption)
                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                            .bbcNumeric()
                    }
                    Spacer()
                    Button(role: .destructive) {
                        store.updatePreferences { prefs in
                            prefs.manualExams.removeAll { $0.id == exam.id }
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
                TextField(l10n.examTitlePlaceholder, text: $examTitle)
                    .font(BBCTypography.body)
                TextField(l10n.examSubjectPlaceholder, text: $examSubject)
                    .font(BBCTypography.body)
                TextField(l10n.examLocationPlaceholder, text: $examLocation)
                    .font(BBCTypography.caption)
                DatePicker("", selection: $examDate, displayedComponents: [.date, .hourAndMinute])
                    .labelsHidden()
                    .environment(\.locale, store.preferences.language.locale)

                Button(l10n.addExamLabel) {
                    let cleanTitle = examTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                    let cleanSub = examSubject.trimmingCharacters(in: .whitespacesAndNewlines)
                    let cleanLoc = examLocation.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !cleanTitle.isEmpty else { return }
                    let entry = ManualExamEntry(
                        title: cleanTitle,
                        subject: cleanSub.isEmpty ? "BMS / Bbc" : cleanSub,
                        date: examDate,
                        location: cleanLoc.isEmpty ? nil : cleanLoc
                    )
                    store.updatePreferences { $0.manualExams.append(entry) }
                    examTitle = ""
                    examSubject = ""
                    examLocation = ""
                }
                .font(BBCTypography.captionBold)
                .foregroundStyle(BBCTheme.Colors.brandPrimary)
                .disabled(examTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.vertical, 4)
        } header: {
            Text(l10n.manualExamsSection)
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
        activeStationField = nil
        activeWeatherField = nil
        stationResults = []
        weatherResults = []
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

    private var examDateFormatter: DateFormatter {
        let f = DateFormatter()
        f.locale = store.preferences.language.locale
        f.dateFormat = "d.M.yyyy, H:mm"
        return f
    }
}
