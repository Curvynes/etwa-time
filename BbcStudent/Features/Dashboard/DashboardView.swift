import SwiftUI

struct DashboardView: View {
    @Bindable var store: AppStore
    @State private var isShowingCustomizeSheet = false
    @State private var expandedConnectionID: String?

    private var vm: DashboardViewModel {
        DashboardViewModel(store: store)
    }

    private var l10n: L10n {
        L10n(store.preferences.language)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.md) {
                statusBanners

                if !vm.hasAnyOverviewContent {
                    EmptyStateView(
                        iconName: "person.badge.key",
                        title: l10n.connectPromptTitle,
                        message: l10n.connectPromptBody,
                        actionTitle: l10n.navConnectAccounts,
                        action: { store.isShowingConnectionSheet = true }
                    )

                    Button {
                        isShowingCustomizeSheet = true
                    } label: {
                        HStack {
                            Label(l10n.customizeOverview, systemImage: "slider.horizontal.3")
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(BBCTheme.Colors.inkTertiary)
                        }
                    }
                    .buttonStyle(BBCSecondaryButtonStyle())
                } else {
                    ForEach(vm.enabledWidgets) { widget in
                        widgetSection(for: widget)
                    }
                }
            }
            .padding(BBCTheme.Spacing.md)
        }
        .background(BBCTheme.Colors.canvas)
        .navigationTitle(l10n.navOverview)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isShowingCustomizeSheet = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(BBCTheme.Colors.brandPrimary)
                }
                .accessibilityLabel(l10n.customizeOverview)
            }
        }
        .sheet(isPresented: $isShowingCustomizeSheet) {
            DashboardCustomizeSheet(store: store)
        }
        .refreshable {
            await store.refreshAll(manual: true)
        }
    }

    @ViewBuilder
    private func widgetSection(for kind: DashboardWidgetKind) -> some View {
        switch kind {
        case .summary:
            HeroSummaryCard(
                gradient: .mysticBlue,
                eyebrow: vm.headerDateText.uppercased(),
                title: heroTitle,
                badgeText: syncBadgeText,
                metrics: vm.keyMetrics
            )
        case .trainToday:
            trainTodaySection
        case .weather:
            weatherSection
        case .calendarToday:
            todayAndNextSection
        case .upcomingExams:
            upcomingExamsSection
        case .upcomingDeadlines:
            upcomingDeadlinesSection
        case .announcements:
            recentAnnouncementsSection
        case .quickCourses:
            quickCoursesSection
        }
    }

    private var heroTitle: String {
        if let name = store.extranetSnapshot?.profile?.forename, !name.isEmpty {
            return l10n.greeting(name)
        }
        if let full = store.moodleSnapshot?.siteInfo?.fullName, !full.isEmpty {
            return full
        }
        return l10n.greeting(nil)
    }

    private var syncBadgeText: String? {
        guard let lastSync = store.lastOverallSyncDate else { return nil }
        let time = timeFormatter.string(from: lastSync)
        return store.isDisplayingAnyCachedData ? l10n.cachedAt(time) : l10n.syncedAt(time)
    }

    @ViewBuilder
    private var statusBanners: some View {
        if store.isOffline {
            if let lastSync = store.lastOverallSyncDate {
                StatusBanner(
                    severity: .warning,
                    message: l10n.offlineCachedMessage(shortDateTimeFormatter.string(from: lastSync))
                )
            } else {
                StatusBanner(
                    severity: .warning,
                    message: l10n.offlineCachedMessage(nil)
                )
            }
        } else if case .sessionExpired = store.extranetConnection {
            StatusBanner(
                severity: .error,
                message: "Extranet \(l10n.expired.lowercased()).",
                actionTitle: l10n.signIn,
                action: { store.beginExtranetSignIn() }
            )
        } else if case .sessionExpired = store.moodleConnection {
            StatusBanner(
                severity: .error,
                message: "Moodle \(l10n.expired.lowercased()).",
                actionTitle: l10n.signIn,
                action: { Task { await store.signInMoodleWithSSO() } }
            )
        } else if let error = store.extranetSync.lastError ?? store.moodleSync.lastError {
            StatusBanner(
                severity: .error,
                message: error,
                actionTitle: l10n.retry,
                action: { Task { await store.refreshAll(manual: true) } }
            )
        }
    }

    private var todayAndNextSection: some View {
        VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
            SectionHeader(l10n.todayAndNextUp) {
                Button(l10n.tabCalendar) {
                    store.selectedTab = .calendar
                }
                .font(BBCTypography.captionBold)
                .foregroundStyle(BBCTheme.Colors.brandPrimary)
            }

            SectionContainer(padding: 0) {
                let items = vm.todayEvents.isEmpty ? vm.upcomingEvents : vm.todayEvents
                if items.isEmpty {
                    Text(l10n.noUpcomingEventsDash)
                        .font(BBCTypography.body)
                        .foregroundStyle(BBCTheme.Colors.inkSecondary)
                        .padding(BBCTheme.Spacing.md)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(items.prefix(5).enumerated()), id: \.element.id) { idx, event in
                            HStack(alignment: .top, spacing: BBCTheme.Spacing.sm) {
                                SourceAccentBar(event.source)
                                    .padding(.vertical, 2)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(event.isAllDay ? l10n.allDay : timeFormatter.string(from: event.startDate))
                                        .font(BBCTypography.bodyMedium)
                                        .foregroundStyle(BBCTheme.Colors.inkPrimary)
                                        .bbcNumeric()
                                    if !Calendar.current.isDateInToday(event.startDate) {
                                        Text(shortDateFormatter.string(from: event.startDate))
                                            .font(BBCTypography.caption)
                                            .foregroundStyle(BBCTheme.Colors.inkTertiary)
                                            .bbcNumeric()
                                    }
                                }
                                .frame(width: 58, alignment: .leading)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(event.title)
                                        .font(BBCTypography.cardTitle)
                                        .foregroundStyle(BBCTheme.Colors.inkPrimary)
                                    let sub = [event.subtitle, event.location]
                                        .compactMap { $0 }
                                        .filter { !$0.isEmpty }
                                        .joined(separator: " · ")
                                    if !sub.isEmpty {
                                        Text(sub)
                                            .font(BBCTypography.caption)
                                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                            .lineLimit(1)
                                    }
                                }

                                Spacer(minLength: BBCTheme.Spacing.xs)
                                SourceBadge(event.source)
                            }
                            .padding(.horizontal, BBCTheme.Spacing.md)
                            .padding(.vertical, BBCTheme.Spacing.sm)

                            if idx < min(items.count, 5) - 1 {
                                HairlineDivider()
                            }
                        }
                    }
                }
            }
        }
    }

    private var trainTodaySection: some View {
        let commute = store.preferences.commute
        return VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
            SectionHeader(l10n.trainTodayTitle) {
                if commute.mode == .sbbAPI && commute.hasConfiguredRoute {
                    Button {
                        expandedConnectionID = nil
                        store.swapCommuteDirection()
                    } label: {
                        Image(systemName: "arrow.left.arrow.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(BBCTheme.Colors.brandPrimary)
                    }
                    .accessibilityLabel(l10n.reverseDirectionLabel)
                }
            }

            SectionContainer(padding: 0) {
                if commute.mode == .manual {
                    if commute.manualTrains.isEmpty {
                        configureWidgetRow(prompt: l10n.configureRoutePrompt)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(commute.manualTrains.enumerated()), id: \.element.id) { idx, train in
                                HStack(alignment: .center, spacing: BBCTheme.Spacing.sm) {
                                    SourceAccentBar(color: BBCTheme.Colors.critical)
                                        .padding(.vertical, 2)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("\(train.line.isEmpty ? "SBB" : train.line) · \(train.fromStation) → \(train.toStation)")
                                            .font(BBCTypography.cardTitle)
                                            .foregroundStyle(BBCTheme.Colors.inkPrimary)
                                            .lineLimit(1)
                                        Text("\(train.departureTime) – \(train.arrivalTime)")
                                            .font(BBCTypography.caption)
                                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                            .bbcNumeric()
                                    }

                                    Spacer()

                                    if !train.platform.isEmpty {
                                        Text("\(l10n.platformAbbrev) \(train.platform)")
                                            .font(BBCTypography.captionBold)
                                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                            .bbcNumeric()
                                    }
                                }
                                .padding(.horizontal, BBCTheme.Spacing.md)
                                .padding(.vertical, BBCTheme.Spacing.sm)

                                if idx < commute.manualTrains.count - 1 {
                                    HairlineDivider()
                                }
                            }
                        }
                    }
                } else if !commute.hasConfiguredRoute {
                    configureWidgetRow(prompt: l10n.configureRoutePrompt)
                } else {
                    VStack(spacing: 0) {
                        commutePeriodBar(commute: commute)
                            .padding(.horizontal, BBCTheme.Spacing.md)
                            .padding(.top, BBCTheme.Spacing.sm)
                            .padding(.bottom, BBCTheme.Spacing.xs)

                        HStack(spacing: BBCTheme.Spacing.xs) {
                            Text("\(commute.activeFromStation) → \(commute.activeToStation)")
                                .font(BBCTypography.captionBold)
                                .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                .bbcNumeric()
                                .lineLimit(2)
                            Spacer()
                            if store.sbbSync.isSyncing {
                                ProgressView().controlSize(.small)
                            } else {
                                SourceBadge(label: "SBB", color: BBCTheme.Colors.critical)
                            }
                        }
                        .padding(.horizontal, BBCTheme.Spacing.md)
                        .padding(.vertical, BBCTheme.Spacing.xs)
                        .background(BBCTheme.Colors.surfaceSubtle)

                        HairlineDivider()

                        if let err = store.sbbSync.lastError, vm.displayedSBBConnections.isEmpty {
                            Text(err)
                                .font(BBCTypography.caption)
                                .foregroundStyle(BBCTheme.Colors.critical)
                                .padding(BBCTheme.Spacing.md)
                        } else if vm.displayedSBBConnections.isEmpty {
                            Text(l10n.noData)
                                .font(BBCTypography.body)
                                .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                .padding(BBCTheme.Spacing.md)
                        } else {
                            ForEach(Array(vm.displayedSBBConnections.enumerated()), id: \.element.id) { idx, conn in
                                sbbConnectionCardRow(
                                    conn,
                                    isPreferred: commute.preferredTrainSignature == conn.signature
                                )

                                if idx < vm.displayedSBBConnections.count - 1 {
                                    HairlineDivider()
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func periodLabel(for period: CommuteLegPeriod, commute: CommutePreferences) -> String {
        switch period {
        case .morning:
            return "\(l10n.commuteMorning)\(commute.useMorningArrivalTime ? " · ≤ \(commute.morningArrivalTime)" : "")"
        case .evening:
            return "\(l10n.commuteEvening)\(commute.useEveningDepartureTime ? " · ≥ \(commute.eveningDepartureTime)" : "")"
        }
    }

    private func commutePeriodBar(commute: CommutePreferences) -> some View {
        HStack(spacing: 4) {
            ForEach(CommuteLegPeriod.allCases) { period in
                let isSelected = commute.activePeriod == period
                Button {
                    guard commute.activePeriod != period else { return }
                    withAnimation(.easeInOut(duration: 0.18)) {
                        expandedConnectionID = nil
                    }
                    store.setCommutePeriod(period)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: period == .morning ? "sunrise.fill" : "sunset.fill")
                            .font(.system(size: 11, weight: .semibold))
                        Text(periodLabel(for: period, commute: commute))
                            .font(BBCTypography.captionBold)
                            .bbcNumeric()
                            .lineLimit(1)
                            .minimumScaleFactor(0.80)
                    }
                    .foregroundStyle(isSelected ? BBCTheme.Colors.inkPrimary : BBCTheme.Colors.inkSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .padding(.horizontal, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(isSelected ? BBCTheme.Colors.surface : Color.clear)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(isSelected ? BBCTheme.Colors.border : Color.clear, lineWidth: BBCTheme.Border.hairline)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(BBCTheme.Colors.surfaceSubtle)
        )
    }

    private func sbbConnectionCardRow(_ connection: SBBConnection, isPreferred: Bool) -> some View {
        let isExpanded = expandedConnectionID == connection.id
        let depText = connection.from.departureDate.map { sbbTimeFormatter.string(from: $0) } ?? "—"
        let arrText = connection.to.arrivalDate.map { sbbTimeFormatter.string(from: $0) } ?? "—"
        let delayMins = connection.to.delay ?? connection.from.delay ?? 0
        let transfersCount = max(connection.transfers ?? 0, max(0, connection.transitSections.count - 1))
        let lineTags = connectionLineTags(for: connection)

        return VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    expandedConnectionID = isExpanded ? nil : connection.id
                }
            } label: {
                VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
                    HStack(alignment: .center, spacing: BBCTheme.Spacing.sm) {
                        Text(depText)
                            .font(Font.custom(BBCTypography.boldName, size: 18, relativeTo: .headline))
                            .foregroundStyle(BBCTheme.Colors.inkPrimary)
                            .bbcNumeric()

                        sbbRouteTrackView(
                            duration: connection.formattedDuration,
                            transfers: transfersCount
                        )

                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(arrText)
                                .font(Font.custom(BBCTypography.boldName, size: 18, relativeTo: .headline))
                                .foregroundStyle(BBCTheme.Colors.inkPrimary)
                                .bbcNumeric()

                            if delayMins > 0 {
                                Text("+\(delayMins)'")
                                    .font(BBCTypography.captionBold)
                                    .foregroundStyle(BBCTheme.Colors.warning)
                                    .bbcNumeric()
                            }
                        }
                    }

                    HStack(spacing: 6) {
                        sbbLineTagsStrip(lines: lineTags)

                        if let platform = connection.from.effectivePlatform {
                            Text("\(l10n.platformAbbrev) \(platform)")
                                .font(BBCTypography.captionBold)
                                .foregroundStyle(
                                    connection.from.prognosis?.platform != nil
                                        ? BBCTheme.Colors.warning
                                        : BBCTheme.Colors.inkSecondary
                                )
                                .bbcNumeric()
                        }

                        if isPreferred {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(BBCTheme.Colors.brandPrimary)
                        }

                        Spacer(minLength: 4)

                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(BBCTheme.Colors.inkTertiary)
                    }
                }
                .padding(.horizontal, BBCTheme.Spacing.md)
                .padding(.vertical, BBCTheme.Spacing.sm)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(l10n.showStopsDetails)

            if isExpanded {
                sbbExpandedItineraryView(connection: connection, isPreferred: isPreferred)
                    .padding(.horizontal, BBCTheme.Spacing.md)
                    .padding(.bottom, BBCTheme.Spacing.sm)
            }
        }
    }

    private func sbbRouteTrackView(duration: String?, transfers: Int) -> some View {
        VStack(spacing: 3) {
            Text(duration ?? "—")
                .font(BBCTypography.badge)
                .foregroundStyle(BBCTheme.Colors.inkSecondary)
                .bbcNumeric()
                .lineLimit(1)

            HStack(spacing: 0) {
                Circle()
                    .strokeBorder(BBCTheme.Colors.inkSecondary, lineWidth: 1.5)
                    .background(Circle().fill(BBCTheme.Colors.surface))
                    .frame(width: 6, height: 6)

                ZStack {
                    Rectangle()
                        .fill(BBCTheme.Colors.border)
                        .frame(height: 2)

                    if transfers > 0 {
                        HStack(spacing: 0) {
                            ForEach(0..<min(transfers, 3), id: \.self) { _ in
                                Spacer(minLength: 4)
                                Circle()
                                    .fill(BBCTheme.Colors.surface)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(BBCTheme.Colors.brandPrimary, lineWidth: 1.5)
                                    )
                                    .frame(width: 7, height: 7)
                                Spacer(minLength: 4)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity)

                Circle()
                    .fill(transfers == 0 ? BBCTheme.Colors.positive : BBCTheme.Colors.inkSecondary)
                    .frame(width: 6, height: 6)
            }
            .frame(height: 8)

            Text(transfers > 0 ? "\(transfers)× \(l10n.transferLabel)" : l10n.directLabel)
                .font(BBCTypography.badge)
                .foregroundStyle(transfers > 0 ? BBCTheme.Colors.inkSecondary : BBCTheme.Colors.positive)
                .bbcNumeric()
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    private func connectionLineTags(for connection: SBBConnection) -> [String] {
        let sectionLines = connection.transitSections.compactMap { $0.journey?.displayLine }
        if !sectionLines.isEmpty {
            return sectionLines
        }
        if let products = connection.products, !products.isEmpty {
            return products
        }
        return [connection.primaryProduct]
    }

    @ViewBuilder
    private func sbbLineTagsStrip(lines: [String]) -> some View {
        HStack(spacing: 4) {
            ForEach(Array(lines.prefix(3).enumerated()), id: \.offset) { idx, line in
                if idx > 0 {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(BBCTheme.Colors.inkTertiary)
                }
                Text(line)
                    .font(BBCTypography.badge)
                    .foregroundStyle(idx == 0 ? BBCTheme.Colors.critical : BBCTheme.Colors.inkPrimary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2.5)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(idx == 0 ? BBCTheme.Colors.critical.opacity(0.12) : BBCTheme.Colors.surfaceSubtle)
                    )
                    .bbcNumeric()
                    .lineLimit(1)
            }
            if lines.count > 3 {
                Text("+\(lines.count - 3)")
                    .font(BBCTypography.badge)
                    .foregroundStyle(BBCTheme.Colors.inkTertiary)
                    .bbcNumeric()
            }
        }
    }

    private func sbbExpandedItineraryView(connection: SBBConnection, isPreferred: Bool) -> some View {
        let legItems = legBreakdownItems(for: connection)
        return VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
            HStack(spacing: BBCTheme.Spacing.xs) {
                Text(l10n.showStopsDetails.uppercased())
                    .font(BBCTypography.badge)
                    .foregroundStyle(BBCTheme.Colors.inkTertiary)

                Spacer()

                Button {
                    store.updatePreferences { prefs in
                        prefs.commute.preferredTrainSignature = isPreferred ? nil : connection.signature
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: isPreferred ? "pin.slash" : "pin")
                            .font(.system(size: 10, weight: .semibold))
                        Text(isPreferred ? l10n.clearPreferredTrain : l10n.preferredTrainLabel)
                            .font(BBCTypography.badge)
                    }
                    .foregroundStyle(isPreferred ? BBCTheme.Colors.inkSecondary : BBCTheme.Colors.brandPrimary)
                }
                .buttonStyle(.plain)
            }

            HairlineDivider()

            VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
                ForEach(legItems) { item in
                    switch item {
                    case let .transit(_, line, direction, depTime, arrTime, fromName, toName, depPlatform, depChanged, arrPlatform, arrChanged):
                        sbbTransitStepView(
                            line: line,
                            direction: direction,
                            depTime: depTime,
                            arrTime: arrTime,
                            fromName: fromName,
                            toName: toName,
                            depPlatform: depPlatform,
                            depChanged: depChanged,
                            arrPlatform: arrPlatform,
                            arrChanged: arrChanged
                        )

                    case let .transfer(_, station, fromPlatform, toPlatform, walkMinutes, waitMinutes):
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.left.arrow.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(BBCTheme.Colors.brandPrimary)

                            Text(transferDetailText(
                                station: station,
                                fromPlatform: fromPlatform,
                                toPlatform: toPlatform,
                                walkMinutes: walkMinutes,
                                waitMinutes: waitMinutes
                            ))
                            .font(BBCTypography.caption)
                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                            .bbcNumeric()
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(BBCTheme.Colors.brandPrimary.opacity(0.08))
                        )

                    case let .walk(_, minutes, fromName, toName):
                        HStack(spacing: 6) {
                            Image(systemName: "figure.walk")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(BBCTheme.Colors.inkTertiary)

                            let walkText = minutes.map { "\(l10n.walkLabel) \($0) min" } ?? l10n.walkLabel
                            Text("\(walkText) · \(fromName) → \(toName)")
                                .font(BBCTypography.caption)
                                .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                .bbcNumeric()
                                .lineLimit(2)
                        }
                        .padding(.leading, 4)
                    }
                }
            }
        }
        .padding(BBCTheme.Spacing.sm)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(BBCTheme.Colors.surfaceSubtle)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(BBCTheme.Colors.border, lineWidth: BBCTheme.Border.hairline)
        )
    }

    private func sbbTransitStepView(
        line: String,
        direction: String?,
        depTime: String,
        arrTime: String,
        fromName: String,
        toName: String,
        depPlatform: String?,
        depChanged: Bool,
        arrPlatform: String?,
        arrChanged: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            stationStopRow(
                time: depTime,
                stationName: fromName,
                platform: depPlatform,
                platformChanged: depChanged,
                isDeparture: true
            )

            HStack(spacing: BBCTheme.Spacing.xs) {
                Color.clear
                    .frame(width: 40, height: 18)

                Rectangle()
                    .fill(BBCTheme.Colors.critical.opacity(0.55))
                    .frame(width: 2, height: 22)
                    .frame(width: 10)

                HStack(spacing: 6) {
                    Text(line)
                        .font(BBCTypography.badge)
                        .foregroundStyle(BBCTheme.Colors.critical)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(BBCTheme.Colors.surface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .stroke(BBCTheme.Colors.border, lineWidth: BBCTheme.Border.hairline)
                        )
                        .bbcNumeric()

                    if let direction, !direction.isEmpty {
                        Text("→ \(direction)")
                            .font(BBCTypography.badge)
                            .foregroundStyle(BBCTheme.Colors.inkTertiary)
                            .lineLimit(1)
                    }
                }
            }

            stationStopRow(
                time: arrTime,
                stationName: toName,
                platform: arrPlatform,
                platformChanged: arrChanged,
                isDeparture: false
            )
        }
    }

    private func stationStopRow(
        time: String,
        stationName: String,
        platform: String?,
        platformChanged: Bool,
        isDeparture: Bool
    ) -> some View {
        HStack(spacing: BBCTheme.Spacing.xs) {
            Text(time)
                .font(BBCTypography.captionBold)
                .foregroundStyle(BBCTheme.Colors.inkPrimary)
                .bbcNumeric()
                .frame(width: 40, alignment: .leading)

            Group {
                if isDeparture {
                    Circle()
                        .fill(BBCTheme.Colors.critical)
                } else {
                    Circle()
                        .fill(BBCTheme.Colors.surface)
                        .overlay(
                            Circle()
                                .strokeBorder(BBCTheme.Colors.critical, lineWidth: 1.5)
                        )
                }
            }
            .frame(width: 7, height: 7)
            .frame(width: 10)

            Text(stationName)
                .font(BBCTypography.captionBold)
                .foregroundStyle(BBCTheme.Colors.inkPrimary)
                .lineLimit(1)

            Spacer(minLength: 4)

            if let platform {
                Text("\(l10n.platformAbbrev) \(platform)")
                    .font(BBCTypography.captionBold)
                    .foregroundStyle(platformChanged ? BBCTheme.Colors.warning : BBCTheme.Colors.inkSecondary)
                    .bbcNumeric()
            }
        }
    }

    private func transferDetailText(
        station: String,
        fromPlatform: String?,
        toPlatform: String?,
        walkMinutes: Int?,
        waitMinutes: Int?
    ) -> String {
        var parts = ["\(l10n.transferLabel): \(station)"]
        if let fromPlatform, let toPlatform {
            parts.append("\(l10n.platformAbbrev) \(fromPlatform) → \(l10n.platformAbbrev) \(toPlatform)")
        } else if let fromPlatform {
            parts.append("\(l10n.platformAbbrev) \(fromPlatform)")
        } else if let toPlatform {
            parts.append("\(l10n.platformAbbrev) \(toPlatform)")
        }
        if let walkMinutes {
            parts.append("\(l10n.walkLabel) \(walkMinutes) min")
        } else if let waitMinutes, waitMinutes > 0 {
            parts.append("\(waitMinutes) min")
        }
        return parts.joined(separator: " · ")
    }

    private func legBreakdownItems(for connection: SBBConnection) -> [SBBConnectionLegItem] {
        guard let sections = connection.sections, !sections.isEmpty else {
            let depTime = connection.from.departureDate.map { sbbTimeFormatter.string(from: $0) } ?? "—"
            let arrTime = connection.to.arrivalDate.map { sbbTimeFormatter.string(from: $0) } ?? "—"
            return [
                .transit(
                    id: "fallback-\(connection.id)",
                    line: connection.primaryProduct,
                    direction: nil,
                    depTime: depTime,
                    arrTime: arrTime,
                    fromName: connection.from.station.name,
                    toName: connection.to.station.name,
                    depPlatform: connection.from.effectivePlatform,
                    depPlatformChanged: connection.from.prognosis?.platform != nil,
                    arrPlatform: connection.to.effectivePlatform,
                    arrPlatformChanged: connection.to.prognosis?.platform != nil
                )
            ]
        }

        var items: [SBBConnectionLegItem] = []
        var index = 0

        while index < sections.count {
            let section = sections[index]
            if let journey = section.journey {
                let depTime = section.departure.departureDate.map { sbbTimeFormatter.string(from: $0) } ?? "—"
                let arrTime = section.arrival.arrivalDate.map { sbbTimeFormatter.string(from: $0) } ?? "—"
                let cleanDirection = journey.to?.trimmingCharacters(in: .whitespacesAndNewlines)
                items.append(
                    .transit(
                        id: "transit-\(index)-\(section.id)",
                        line: journey.displayLine,
                        direction: cleanDirection,
                        depTime: depTime,
                        arrTime: arrTime,
                        fromName: section.departure.station.name,
                        toName: section.arrival.station.name,
                        depPlatform: section.departure.effectivePlatform,
                        depPlatformChanged: section.departure.prognosis?.platform != nil,
                        arrPlatform: section.arrival.effectivePlatform,
                        arrPlatformChanged: section.arrival.prognosis?.platform != nil
                    )
                )

                if index + 1 < sections.count {
                    let next = sections[index + 1]
                    if next.journey != nil {
                        items.append(
                            .transfer(
                                id: "transfer-\(index)-\(section.id)",
                                station: section.arrival.station.name,
                                fromPlatform: section.arrival.effectivePlatform,
                                toPlatform: next.departure.effectivePlatform,
                                walkMinutes: nil,
                                waitMinutes: transferWaitMinutes(arrival: section.arrival.arrivalDate, nextDeparture: next.departure.departureDate)
                            )
                        )
                    } else if next.isWalk, index + 2 < sections.count, sections[index + 2].journey != nil {
                        let followingTransit = sections[index + 2]
                        items.append(
                            .transfer(
                                id: "transfer-\(index)-\(section.id)",
                                station: section.arrival.station.name,
                                fromPlatform: section.arrival.effectivePlatform,
                                toPlatform: followingTransit.departure.effectivePlatform,
                                walkMinutes: next.walk?.minutes,
                                waitMinutes: transferWaitMinutes(arrival: section.arrival.arrivalDate, nextDeparture: followingTransit.departure.departureDate)
                            )
                        )
                        index += 1
                    }
                }
            } else if section.isWalk {
                items.append(
                    .walk(
                        id: "walk-\(index)-\(section.id)",
                        minutes: section.walk?.minutes,
                        fromName: section.departure.station.name,
                        toName: section.arrival.station.name
                    )
                )
            }
            index += 1
        }

        return items
    }

    private func transferWaitMinutes(arrival: Date?, nextDeparture: Date?) -> Int? {
        guard let arrival, let nextDeparture else { return nil }
        let mins = Int((nextDeparture.timeIntervalSince(arrival) / 60.0).rounded())
        return mins > 0 ? mins : nil
    }

    private var weatherSection: some View {
        let hasHome = store.preferences.weather.homePlace != nil
        let hasWork = store.preferences.weather.workplacePlace != nil

        return VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
            SectionHeader(l10n.weatherTitle)

            if !hasHome && !hasWork {
                SectionContainer(padding: 0) {
                    configureWidgetRow(prompt: l10n.configureWeatherPrompt)
                }
            } else {
                HStack(alignment: .top, spacing: BBCTheme.Spacing.sm) {
                    if let home = store.preferences.weather.homePlace {
                        weatherTile(
                            roleLabel: l10n.homeWeatherLabel,
                            place: home,
                            snapshot: store.homeWeather
                        )
                    }
                    if let work = store.preferences.weather.workplacePlace {
                        weatherTile(
                            roleLabel: l10n.workplaceWeatherLabel,
                            place: work,
                            snapshot: store.workplaceWeather
                        )
                    }
                }
            }
        }
    }

    private func weatherTile(
        roleLabel: String,
        place: SavedWeatherPlace,
        snapshot: WeatherSnapshot?
    ) -> some View {
        SectionContainer {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 4) {
                    Text(roleLabel.uppercased())
                        .font(BBCTypography.badge)
                        .foregroundStyle(BBCTheme.Colors.inkTertiary)
                    Spacer()
                    if let snapshot {
                        Image(systemName: WeatherConditionMapper.sfSymbol(for: snapshot.weatherCode))
                            .font(.system(size: 16))
                            .foregroundStyle(BBCTheme.Colors.brandBlue)
                    }
                }

                Text(place.name)
                    .font(BBCTypography.cardTitle)
                    .foregroundStyle(BBCTheme.Colors.inkPrimary)
                    .lineLimit(1)

                if let campusAddress = BBCCampus.allCases.first(where: { $0.weatherPlace.id == place.id })?.streetAddress {
                    Text(campusAddress)
                        .font(BBCTypography.badge)
                        .foregroundStyle(BBCTheme.Colors.inkTertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.80)
                }

                if let snapshot {
                    Text("\(Int(snapshot.temperatureC.rounded()))°C")
                        .font(BBCTypography.metricMedium)
                        .foregroundStyle(BBCTheme.Colors.inkPrimary)
                        .bbcNumeric()

                    Text(WeatherConditionMapper.description(for: snapshot.weatherCode, language: store.preferences.language))
                        .font(BBCTypography.caption)
                        .foregroundStyle(BBCTheme.Colors.inkSecondary)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        if let high = snapshot.highC, let low = snapshot.lowC {
                            Text("\(Int(low.rounded()))°/\(Int(high.rounded()))°")
                        }
                        if let rain = snapshot.precipitationProbability {
                            Text("· \(rain)%")
                        }
                    }
                    .font(BBCTypography.caption)
                    .foregroundStyle(BBCTheme.Colors.inkTertiary)
                    .bbcNumeric()
                } else {
                    Text("—")
                        .font(BBCTypography.metricMedium)
                        .foregroundStyle(BBCTheme.Colors.inkTertiary)
                }
            }
        }
    }

    private var upcomingExamsSection: some View {
        VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
            SectionHeader(l10n.upcomingExamsTitle) {
                Button(l10n.addExamLabel) {
                    isShowingCustomizeSheet = true
                }
                .font(BBCTypography.captionBold)
                .foregroundStyle(BBCTheme.Colors.brandPrimary)
            }

            SectionContainer(padding: 0) {
                if vm.upcomingExams.isEmpty {
                    Text(l10n.noUpcomingExams)
                        .font(BBCTypography.body)
                        .foregroundStyle(BBCTheme.Colors.inkSecondary)
                        .padding(BBCTheme.Spacing.md)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(vm.upcomingExams.enumerated()), id: \.element.id) { idx, exam in
                            HStack(alignment: .center, spacing: BBCTheme.Spacing.sm) {
                                SourceAccentBar(color: BBCTheme.Colors.critical)
                                    .padding(.vertical, 2)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(exam.title)
                                        .font(BBCTypography.cardTitle)
                                        .foregroundStyle(BBCTheme.Colors.inkPrimary)

                                    let sub = [exam.subtitle, exam.location]
                                        .compactMap { $0 }
                                        .filter { !$0.isEmpty }
                                        .joined(separator: " · ")
                                    if !sub.isEmpty {
                                        Text(sub)
                                            .font(BBCTypography.caption)
                                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                            .lineLimit(1)
                                    }
                                }

                                Spacer()

                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(shortDateTimeFormatter.string(from: exam.startDate))
                                        .font(BBCTypography.captionBold)
                                        .foregroundStyle(BBCTheme.Colors.critical)
                                        .bbcNumeric()
                                    SourceBadge(exam.source)
                                }
                            }
                            .padding(.horizontal, BBCTheme.Spacing.md)
                            .padding(.vertical, BBCTheme.Spacing.sm)

                            if idx < vm.upcomingExams.count - 1 {
                                HairlineDivider()
                            }
                        }
                    }
                }
            }
        }
    }

    private func configureWidgetRow(prompt: String) -> some View {
        Button {
            isShowingCustomizeSheet = true
        } label: {
            HStack {
                Text(prompt)
                    .font(BBCTypography.body)
                    .foregroundStyle(BBCTheme.Colors.inkSecondary)
                Spacer()
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(BBCTheme.Colors.brandPrimary)
            }
            .padding(BBCTheme.Spacing.md)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var upcomingDeadlinesSection: some View {
        if store.moodleConnection.isConnected || !vm.upcomingAssignments.isEmpty {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
                SectionHeader(l10n.upcomingDeadlines) {
                    Button(l10n.tabCourses) {
                        store.selectedTab = .courses
                    }
                    .font(BBCTypography.captionBold)
                    .foregroundStyle(BBCTheme.Colors.brandPrimary)
                }

                SectionContainer(padding: 0) {
                    if vm.upcomingAssignments.isEmpty {
                        Text(l10n.noUpcomingDeadlines)
                            .font(BBCTypography.body)
                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                            .padding(BBCTheme.Spacing.md)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(vm.upcomingAssignments.enumerated()), id: \.element.id) { idx, assignment in
                                Button {
                                    if let url = assignment.webURL {
                                        store.openMoodleWeb(urlString: url, title: assignment.name)
                                    }
                                } label: {
                                    HStack(alignment: .center, spacing: BBCTheme.Spacing.sm) {
                                        let isUrgent = assignment.dueDate.map { $0.timeIntervalSinceNow <= 48 * 3600 && $0 >= Date() } ?? false
                                        SourceAccentBar(color: isUrgent ? BBCTheme.Colors.warning : BBCTheme.Colors.brandMagenta)
                                            .padding(.vertical, 2)

                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(assignment.name)
                                                .font(BBCTypography.cardTitle)
                                                .foregroundStyle(BBCTheme.Colors.inkPrimary)
                                                .multilineTextAlignment(.leading)

                                            if let courseName = assignment.courseName {
                                                Text(courseName)
                                                    .font(BBCTypography.caption)
                                                    .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                                    .lineLimit(1)
                                            }
                                        }

                                        Spacer()

                                        if let due = assignment.dueDate {
                                            Text(shortDateTimeFormatter.string(from: due))
                                                .font(BBCTypography.captionBold)
                                                .bbcNumeric()
                                                .foregroundStyle(isUrgent ? BBCTheme.Colors.warning : BBCTheme.Colors.inkSecondary)
                                        }
                                    }
                                    .padding(.horizontal, BBCTheme.Spacing.md)
                                    .padding(.vertical, BBCTheme.Spacing.sm)
                                }
                                .buttonStyle(.plain)

                                if idx < vm.upcomingAssignments.count - 1 {
                                    HairlineDivider()
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var recentAnnouncementsSection: some View {
        if !vm.recentAnnouncements.isEmpty {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
                SectionHeader(l10n.recentAnnouncements)

                SectionContainer(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(Array(vm.recentAnnouncements.enumerated()), id: \.element.id) { idx, item in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(alignment: .center, spacing: BBCTheme.Spacing.xs) {
                                    SourceBadge(item.source)
                                    if let date = item.date {
                                        Text(shortDateFormatter.string(from: date))
                                            .font(BBCTypography.caption)
                                            .foregroundStyle(BBCTheme.Colors.inkTertiary)
                                            .bbcNumeric()
                                    }
                                    Spacer()
                                }

                                Text(item.title)
                                    .font(BBCTypography.cardTitle)
                                    .foregroundStyle(BBCTheme.Colors.inkPrimary)

                                if !item.subtitle.isEmpty {
                                    Text(item.subtitle)
                                        .font(BBCTypography.caption)
                                        .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                        .lineLimit(1)
                                }

                                if !item.body.isEmpty {
                                    Text(item.body)
                                        .font(BBCTypography.caption)
                                        .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                        .lineLimit(2)
                                }
                            }
                            .padding(.horizontal, BBCTheme.Spacing.md)
                            .padding(.vertical, BBCTheme.Spacing.sm)

                            if idx < vm.recentAnnouncements.count - 1 {
                                HairlineDivider()
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var quickCoursesSection: some View {
        if !vm.quickAccessCourses.isEmpty {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
                SectionHeader(l10n.quickAccessCourses) {
                    Button(l10n.allCoursesCount(store.moodleSnapshot?.courses.count ?? 0)) {
                        store.selectedTab = .courses
                    }
                    .font(BBCTypography.captionBold)
                    .foregroundStyle(BBCTheme.Colors.brandPrimary)
                }

                SectionContainer(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(Array(vm.quickAccessCourses.enumerated()), id: \.element.id) { idx, course in
                            let gradient = BBCBrandGradient.forCourseID(course.id)
                            NavigationLink {
                                CourseDetailView(store: store, course: course)
                            } label: {
                                HStack(spacing: BBCTheme.Spacing.sm) {
                                    Text(String((course.shortName.isEmpty ? course.fullName : course.shortName).prefix(4)).uppercased())
                                        .font(BBCTypography.badge)
                                        .foregroundStyle(Color.white)
                                        .frame(width: 36, height: 36)
                                        .background(
                                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                .fill(gradient.linearGradient)
                                        )

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(course.fullName)
                                            .font(BBCTypography.cardTitle)
                                            .foregroundStyle(BBCTheme.Colors.inkPrimary)
                                            .lineLimit(1)
                                        if !course.shortName.isEmpty {
                                            Text(course.shortName)
                                                .font(BBCTypography.caption)
                                                .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                        }
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(BBCTheme.Colors.inkTertiary)
                                }
                                .padding(.horizontal, BBCTheme.Spacing.md)
                                .padding(.vertical, BBCTheme.Spacing.sm)
                            }
                            .buttonStyle(.plain)

                            if idx < vm.quickAccessCourses.count - 1 {
                                HairlineDivider()
                            }
                        }
                    }
                }
            }
        }
    }

    private var timeFormatter: DateFormatter {
        let f = DateFormatter()
        f.locale = store.preferences.language.locale
        f.dateFormat = "H:mm"
        return f
    }

    private var sbbTimeFormatter: DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Europe/Zurich") ?? .current
        f.dateFormat = "HH:mm"
        return f
    }

    private var shortDateFormatter: DateFormatter {
        let f = DateFormatter()
        f.locale = store.preferences.language.locale
        f.dateFormat = "d.M.yyyy"
        return f
    }

    private var shortDateTimeFormatter: DateFormatter {
        let f = DateFormatter()
        f.locale = store.preferences.language.locale
        f.dateFormat = "d.M, H:mm"
        return f
    }
}

private enum SBBConnectionLegItem: Identifiable {
    case transit(
        id: String,
        line: String,
        direction: String?,
        depTime: String,
        arrTime: String,
        fromName: String,
        toName: String,
        depPlatform: String?,
        depPlatformChanged: Bool,
        arrPlatform: String?,
        arrPlatformChanged: Bool
    )
    case transfer(
        id: String,
        station: String,
        fromPlatform: String?,
        toPlatform: String?,
        walkMinutes: Int?,
        waitMinutes: Int?
    )
    case walk(
        id: String,
        minutes: Int?,
        fromName: String,
        toName: String
    )

    var id: String {
        switch self {
        case .transit(let id, _, _, _, _, _, _, _, _, _, _): return id
        case .transfer(let id, _, _, _, _, _): return id
        case .walk(let id, _, _, _): return id
        }
    }
}
