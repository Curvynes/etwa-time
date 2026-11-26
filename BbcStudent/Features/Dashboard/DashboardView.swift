import SwiftUI

struct DashboardView: View {
    @Bindable var store: AppStore
    @Environment(\.colorScheme) private var colorScheme
    @State private var expandedConnectionID: String?
    @State private var isShowingAddExamSheet = false
    @State private var isShowingAddReminderSheet = false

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
                        store.openSettings(tab: .overview)
                    } label: {
                        HStack {
                            Label(l10n.customizeOverview, systemImage: "gearshape")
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
        .refreshable {
            await store.refreshAll(manual: true)
        }
        .sheet(isPresented: $isShowingAddExamSheet) {
            AddExamSheet(store: store)
        }
        .sheet(isPresented: $isShowingAddReminderSheet) {
            AddReminderSheet(store: store)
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
        case .reminders:
            remindersSection
        case .upcomingDeadlines:
            upcomingDeadlinesSection
        case .announcements:
            recentAnnouncementsSection
        case .quickCourses:
            quickCoursesSection
        }
    }

    private var heroTitle: String {
        let customName = store.preferences.userDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !customName.isEmpty {
            return l10n.greeting(customName)
        }
        if let name = store.extranetSnapshot?.profile?.forename, !name.isEmpty {
            return l10n.greeting(name)
        }
        if let full = store.moodleSnapshot?.siteInfo?.fullName, !full.isEmpty {
            return l10n.greeting(full)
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
        let items = Array((vm.todayEvents.isEmpty ? vm.upcomingEvents : vm.todayEvents).prefix(5))
        let cancelledCount = items.filter(\.isCancelled).count

        return VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
            SectionHeader(l10n.todayAndNextUp) {
                HStack(spacing: BBCTheme.Spacing.xs) {
                    if cancelledCount > 0 {
                        cancellationsCountBadgeView(cancelledCount)
                    }
                    Button(l10n.tabCalendar) {
                        store.selectedTab = .calendar
                    }
                    .font(BBCTypography.captionBold)
                    .foregroundStyle(BBCTheme.Colors.brandPrimary)
                }
            }

            SectionContainer(padding: 0) {
                if items.isEmpty {
                    Text(l10n.noUpcomingEventsDash)
                        .font(BBCTypography.body)
                        .foregroundStyle(BBCTheme.Colors.inkSecondary)
                        .padding(BBCTheme.Spacing.md)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { idx, event in
                            cancelledAlertSurface(isCancelled: event.isCancelled) {
                                HStack(alignment: .top, spacing: BBCTheme.Spacing.sm) {
                                    SourceAccentBar(event.source)
                                        .padding(.vertical, 2)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(event.isAllDay ? l10n.allDay : timeFormatter.string(from: event.startDate))
                                            .font(BBCTypography.bodyMedium)
                                            .strikethrough(event.isCancelled, color: BBCTheme.Colors.inkSecondary)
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

                                    VStack(alignment: .leading, spacing: 4) {
                                        if event.isCancelled {
                                            cancelledStatusPill(l10n.lessonCancelledBadge)
                                        }

                                        Text(event.title)
                                            .font(BBCTypography.cardTitle)
                                            .strikethrough(event.isCancelled, color: BBCTheme.Colors.inkSecondary)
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
                            }

                            if idx < items.count - 1 {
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
        let cancelledCount: Int = {
            if commute.mode == .sbbAPI {
                return commute.hasConfiguredRoute
                    ? vm.displayedSBBConnections.filter(\.isCancelled).count
                    : 0
            }
            return commute.manualTrains.filter { isManualTrainCancelled($0) }.count
        }()

        return VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
            SectionHeader(l10n.trainTodayTitle) {
                HStack(spacing: BBCTheme.Spacing.xs) {
                    if cancelledCount > 0 {
                        cancellationsCountBadgeView(cancelledCount)
                    }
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
            }

            SectionContainer(padding: 0) {
                if commute.mode == .manual {
                    if commute.manualTrains.isEmpty {
                        configureWidgetRow(prompt: l10n.configureRoutePrompt)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(commute.manualTrains.enumerated()), id: \.element.id) { idx, train in
                                let isCancelled = isManualTrainCancelled(train)
                                cancelledAlertSurface(isCancelled: isCancelled) {
                                    VStack(alignment: .leading, spacing: 6) {
                                        if isCancelled {
                                            trainCancelledBanner
                                        }

                                        HStack(alignment: .center, spacing: BBCTheme.Spacing.sm) {
                                            SourceAccentBar(color: BBCTheme.Colors.critical)
                                                .padding(.vertical, 2)

                                            VStack(alignment: .leading, spacing: 4) {
                                                HStack(spacing: 6) {
                                                    sbbLineBadge(train.line.isEmpty ? "SBB" : train.line)
                                                    Text("\(train.fromStation) → \(train.toStation)")
                                                        .font(BBCTypography.cardTitle)
                                                        .foregroundStyle(BBCTheme.Colors.inkPrimary)
                                                        .lineLimit(1)
                                                }
                                                Text("\(train.departureTime) – \(train.arrivalTime)")
                                                    .font(BBCTypography.caption)
                                                    .strikethrough(isCancelled, color: BBCTheme.Colors.inkSecondary)
                                                    .foregroundStyle(isCancelled ? BBCTheme.Colors.inkPrimary : BBCTheme.Colors.inkSecondary)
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
                                    }
                                }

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
                                SourceBadge(label: "SBB", color: BBCTheme.Colors.sbbRed)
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
        let depText = connection.from.departureDate.map { sbbTimeFormatter.string(from: $0) } ?? "-"
        let arrText = connection.to.arrivalDate.map { sbbTimeFormatter.string(from: $0) } ?? "-"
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
                    if connection.isCancelled {
                        trainCancelledBanner
                    }

                    HStack(alignment: .center, spacing: BBCTheme.Spacing.sm) {
                        Text(depText)
                            .font(Font.custom(BBCTypography.boldName, size: 18, relativeTo: .headline))
                            .strikethrough(connection.isCancelled, color: BBCTheme.Colors.inkSecondary)
                            .foregroundStyle(BBCTheme.Colors.inkPrimary)
                            .bbcNumeric()

                        sbbRouteTrackView(
                            duration: connection.formattedDuration,
                            transfers: transfersCount
                        )

                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(arrText)
                                .font(Font.custom(BBCTypography.boldName, size: 18, relativeTo: .headline))
                                .strikethrough(connection.isCancelled, color: BBCTheme.Colors.inkSecondary)
                                .foregroundStyle(BBCTheme.Colors.inkPrimary)
                                .bbcNumeric()

                            if delayMins > 0 && !connection.isCancelled {
                                Text("+\(delayMins)'")
                                    .font(BBCTypography.captionBold)
                                    .foregroundStyle(BBCTheme.Colors.warning)
                                    .bbcNumeric()
                            }
                        }
                    }

                    HStack(spacing: 6) {
                        sbbLineTagsStrip(lines: lineTags)

                        if let platform = connection.effectiveDeparturePlatform {
                            Text("\(l10n.platformAbbrev) \(platform)")
                                .font(BBCTypography.captionBold)
                                .foregroundStyle(
                                    connection.isDeparturePlatformChanged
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
        .modifier(CancelledAlertChrome(isCancelled: connection.isCancelled))
    }

    private func sbbRouteTrackView(duration: String?, transfers: Int) -> some View {
        VStack(spacing: 3) {
            Text(duration ?? "-")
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
        let sectionLines = connection.transitSections.enumerated().compactMap { idx, section -> String? in
            guard let journey = section.journey else { return nil }
            return connection.displayLine(forTransitIndex: idx, journey: journey)
        }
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
                sbbLineBadge(line)
            }
            if lines.count > 3 {
                Text("+\(lines.count - 3)")
                    .font(BBCTypography.badge)
                    .foregroundStyle(BBCTheme.Colors.inkTertiary)
                    .bbcNumeric()
            }
        }
    }

    private func sbbLineBadgeColor(for line: String) -> Color {
        switch SBBConnection.categoryStyle(for: line) {
        case .sBahn:
            return BBCTheme.Colors.sbbSBahnDark
        case .longDistance:
            return BBCTheme.Colors.sbbRed
        case .regional:
            return Color(red: 0.176, green: 0.200, blue: 0.251)
        }
    }

    private func sbbLineBadge(_ line: String) -> some View {
        Text(line)
            .font(Font.custom(BBCTypography.boldName, size: 11, relativeTo: .caption2))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(sbbLineBadgeColor(for: line))
            )
            .bbcNumeric()
            .lineLimit(1)
    }

    private func isManualTrainCancelled(_ train: ManualTrainEntry) -> Bool {
        let haystack = "\(train.line) \(train.platform)".lowercased()
        return haystack.contains("ausfall")
            || haystack.contains("cancelled")
            || haystack.contains("canceled")
    }

    private func cancellationsCountBadgeView(_ count: Int) -> some View {
        Text(l10n.cancellationsCountBadge(count))
            .font(BBCTypography.captionBold)
            .foregroundStyle(BBCTheme.Colors.sbbRed)
            .bbcNumeric()
            .lineLimit(1)
    }

    private func cancelledStatusPill(_ title: String) -> some View {
        Text(title)
            .font(BBCTypography.badge)
            .foregroundStyle(BBCTheme.Colors.sbbRed)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(
                Capsule()
                    .fill(BBCTheme.Colors.sbbRed.opacity(colorScheme == .dark ? 0.20 : 0.10))
            )
            .lineLimit(1)
    }

    private var trainCancelledBanner: some View {
        HStack(alignment: .center, spacing: 6) {
            cancelledStatusPill(l10n.trainCancelledBadge)

            Text(l10n.trainCancelledFallbackHint)
                .font(BBCTypography.caption)
                .foregroundStyle(BBCTheme.Colors.inkSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func cancelledAlertSurface<Content: View>(
        isCancelled: Bool,
        @ViewBuilder content: () -> Content
    ) -> some View {
        content()
            .padding(.horizontal, BBCTheme.Spacing.md)
            .padding(.vertical, BBCTheme.Spacing.sm)
            .modifier(CancelledAlertChrome(isCancelled: isCancelled))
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
                    sbbLineBadge(line)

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
            let depTime = connection.from.departureDate.map { sbbTimeFormatter.string(from: $0) } ?? "-"
            let arrTime = connection.to.arrivalDate.map { sbbTimeFormatter.string(from: $0) } ?? "-"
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
                    depPlatformChanged: connection.from.isPlatformChanged,
                    arrPlatform: connection.to.effectivePlatform,
                    arrPlatformChanged: connection.to.isPlatformChanged
                )
            ]
        }

        var items: [SBBConnectionLegItem] = []
        var index = 0
        var transitIndex = 0

        while index < sections.count {
            let section = sections[index]
            if let journey = section.journey {
                let depTime = section.departure.departureDate.map { sbbTimeFormatter.string(from: $0) } ?? "-"
                let arrTime = section.arrival.arrivalDate.map { sbbTimeFormatter.string(from: $0) } ?? "-"
                let cleanDirection = journey.to?.trimmingCharacters(in: .whitespacesAndNewlines)
                let line = connection.displayLine(forTransitIndex: transitIndex, journey: journey)
                transitIndex += 1
                items.append(
                    .transit(
                        id: "transit-\(index)-\(section.id)",
                        line: line,
                        direction: cleanDirection,
                        depTime: depTime,
                        arrTime: arrTime,
                        fromName: section.departure.station.name,
                        toName: section.arrival.station.name,
                        depPlatform: section.departure.effectivePlatform,
                        depPlatformChanged: section.departure.isPlatformChanged,
                        arrPlatform: section.arrival.effectivePlatform,
                        arrPlatformChanged: section.arrival.isPlatformChanged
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
        let rawMinutes = nextDeparture.timeIntervalSince(arrival) / 60.0
        guard rawMinutes.isFinite else { return nil }
        let mins = Int(rawMinutes.rounded())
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
        let campus = BBCCampus.allCases.first(where: { $0.weatherPlace.id == place.id })
        return SectionContainer {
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

                if let campus {
                    Text(campus.displayName)
                        .font(BBCTypography.cardTitle)
                        .foregroundStyle(BBCTheme.Colors.inkPrimary)
                        .lineLimit(1)

                    Text(campus.workplaceLabel)
                        .font(BBCTypography.badge)
                        .foregroundStyle(BBCTheme.Colors.inkSecondary)
                        .lineLimit(1)
                } else {
                    Text(place.name)
                        .font(BBCTypography.cardTitle)
                        .foregroundStyle(BBCTheme.Colors.inkPrimary)
                        .lineLimit(1)

                    if let postal = place.postalCode, !postal.isEmpty, !place.name.hasPrefix(postal) {
                        Text("\(postal) \(place.name)")
                            .font(BBCTypography.badge)
                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                            .lineLimit(1)
                    } else if !place.subtitle.isEmpty {
                        Text(place.subtitle)
                            .font(BBCTypography.badge)
                            .foregroundStyle(BBCTheme.Colors.inkTertiary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.80)
                    }
                }

                if let snapshot {
                    if snapshot.temperatureC.isFinite {
                        Text("\(Int(snapshot.temperatureC.rounded()))°C")
                            .font(BBCTypography.metricMedium)
                            .foregroundStyle(BBCTheme.Colors.inkPrimary)
                            .bbcNumeric()
                    } else {
                        Text("-")
                            .font(BBCTypography.metricMedium)
                            .foregroundStyle(BBCTheme.Colors.inkTertiary)
                    }

                    Text(WeatherConditionMapper.description(for: snapshot.weatherCode, language: store.preferences.language))
                        .font(BBCTypography.caption)
                        .foregroundStyle(BBCTheme.Colors.inkSecondary)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        if let high = snapshot.highC, let low = snapshot.lowC, high.isFinite, low.isFinite {
                            Text("\(Int(low.rounded()))°/\(Int(high.rounded()))°")
                        }
                        if let rain = snapshot.precipitationProbability {
                            Text("· \(rain)%")
                        }
                    }
                    .font(BBCTypography.caption)
                    .foregroundStyle(BBCTheme.Colors.inkTertiary)
                    .bbcNumeric()

                    Text(snapshot.sourceLabel ?? l10n.meteoSwissAttribution)
                        .font(BBCTypography.badge)
                        .foregroundStyle(BBCTheme.Colors.inkTertiary)
                        .lineLimit(1)
                } else {
                    Text("-")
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
                    isShowingAddExamSheet = true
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

                                if exam.id.hasPrefix("manual-exam-") {
                                    Button(role: .destructive) {
                                        store.updatePreferences { prefs in
                                            prefs.manualExams.removeAll { "manual-exam-\($0.id)" == exam.id }
                                        }
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 13))
                                            .foregroundStyle(BBCTheme.Colors.inkTertiary)
                                            .padding(6)
                                    }
                                    .buttonStyle(.plain)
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

    private var remindersSection: some View {
        VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
            SectionHeader(l10n.remindersTitle) {
                HStack(spacing: BBCTheme.Spacing.xs) {
                    if vm.openRemindersCount > 0 {
                        Text(l10n.openRemindersCount(vm.openRemindersCount))
                            .font(BBCTypography.captionBold)
                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                            .bbcNumeric()
                    }
                    Button {
                        isShowingAddReminderSheet = true
                    } label: {
                        Label(l10n.addReminderLabel, systemImage: "plus.circle.fill")
                            .font(BBCTypography.captionBold)
                            .foregroundStyle(BBCTheme.Colors.brandPrimary)
                    }
                }
            }

            SectionContainer(padding: 0) {
                if vm.orderedReminders.isEmpty {
                    Text(l10n.noRemindersMessage)
                        .font(BBCTypography.body)
                        .foregroundStyle(BBCTheme.Colors.inkSecondary)
                        .padding(BBCTheme.Spacing.md)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(vm.orderedReminders.enumerated()), id: \.element.id) { idx, reminder in
                            let isOverdue = !reminder.isCompleted && reminder.dueDate < Date()
                            HStack(alignment: .center, spacing: BBCTheme.Spacing.sm) {
                                Button {
                                    store.toggleReminderCompletion(id: reminder.id)
                                } label: {
                                    ZStack {
                                        if reminder.isCompleted {
                                            Circle()
                                                .fill(BBCTheme.Colors.positive)
                                                .frame(width: 16, height: 16)
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 9.5, weight: .bold))
                                                .foregroundStyle(Color.white)
                                        } else {
                                            Circle()
                                                .strokeBorder(BBCTheme.Colors.brandPrimary, lineWidth: 1.5)
                                                .frame(width: 16, height: 16)
                                        }
                                    }
                                    .frame(width: 28, height: 28)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(reminder.title)
                                        .font(BBCTypography.cardTitle)
                                        .strikethrough(reminder.isCompleted)
                                        .foregroundStyle(
                                            reminder.isCompleted
                                                ? BBCTheme.Colors.inkTertiary
                                                : BBCTheme.Colors.inkPrimary
                                        )

                                    HStack(spacing: 6) {
                                        Text(shortDateTimeFormatter.string(from: reminder.dueDate))
                                            .font(BBCTypography.captionBold)
                                            .foregroundStyle(
                                                isOverdue
                                                    ? BBCTheme.Colors.critical
                                                    : BBCTheme.Colors.inkSecondary
                                            )
                                            .bbcNumeric()

                                        if let subject = reminder.subject, !subject.isEmpty {
                                            Text("· \(subject)")
                                                .font(BBCTypography.caption)
                                                .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                                .lineLimit(1)
                                        }

                                        if reminder.notifyAtDeadline && !reminder.isCompleted {
                                            Image(systemName: "bell.fill")
                                                .font(.system(size: 10))
                                                .foregroundStyle(BBCTheme.Colors.brandPrimary)
                                        }
                                    }
                                }

                                Spacer(minLength: BBCTheme.Spacing.xs)

                                Button(role: .destructive) {
                                    store.deleteReminder(id: reminder.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 13))
                                        .foregroundStyle(BBCTheme.Colors.inkTertiary)
                                        .padding(6)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, BBCTheme.Spacing.md)
                            .padding(.vertical, BBCTheme.Spacing.sm)

                            if idx < vm.orderedReminders.count - 1 {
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
            store.openSettings(tab: .overview)
        } label: {
            HStack {
                Text(prompt)
                    .font(BBCTypography.body)
                    .foregroundStyle(BBCTheme.Colors.inkSecondary)
                Spacer()
                Image(systemName: "gearshape")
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


/// Sleek Swiss-editorial cancellation surface with a thin 2pt left red bar and whisper-soft red tint.
private struct CancelledAlertChrome: ViewModifier {
    let isCancelled: Bool
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        if isCancelled {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    BBCTheme.Colors.sbbRed.opacity(colorScheme == .dark ? 0.11 : 0.045)
                )
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(BBCTheme.Colors.sbbRed)
                        .frame(width: 2)
                }
        } else {
            content
        }
    }
}

private struct AddExamSheet: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var subject = ""
    @State private var location = ""
    @State private var examDate = Date().addingTimeInterval(60 * 60 * 24)
    @State private var didSave = false

    private var l10n: L10n {
        L10n(store.preferences.language)
    }

    private var cleanTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(l10n.examTitlePlaceholder, text: $title)
                        .font(BBCTypography.body)
                    TextField(l10n.examSubjectPlaceholder, text: $subject)
                        .font(BBCTypography.body)
                    TextField(l10n.examLocationPlaceholder, text: $location)
                        .font(BBCTypography.body)
                }

                Section {
                    DatePicker(
                        l10n.examDateTimeLabel,
                        selection: $examDate,
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    .font(BBCTypography.bodyMedium)
                    .environment(\.locale, store.preferences.language.locale)
                }

                Section {
                    Button {
                        saveExam()
                    } label: {
                        Text(l10n.saveWeight)
                    }
                    .buttonStyle(BBCPrimaryButtonStyle())
                    .disabled(cleanTitle.isEmpty || didSave)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }
            .scrollContentBackground(.hidden)
            .background(BBCTheme.Colors.canvas)
            .navigationTitle(l10n.addExamSheetTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(l10n.cancel) { dismiss() }
                        .font(BBCTypography.controlLabel)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(l10n.saveWeight) {
                        saveExam()
                    }
                    .font(BBCTypography.controlLabel)
                    .disabled(cleanTitle.isEmpty || didSave)
                }
            }
        }
        .tint(BBCTheme.Colors.brandPrimary)
    }

    private func saveExam() {
        guard !didSave, !cleanTitle.isEmpty else { return }
        didSave = true
        let cleanSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanLocation = location.trimmingCharacters(in: .whitespacesAndNewlines)
        let entry = ManualExamEntry(
            title: cleanTitle,
            subject: cleanSubject,
            date: examDate,
            location: cleanLocation.isEmpty ? nil : cleanLocation
        )
        store.updatePreferences { prefs in
            prefs.manualExams.append(entry)
        }
        dismiss()
    }
}

private struct AddReminderSheet: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var subject = ""
    @State private var dueDate = Date().addingTimeInterval(60 * 60 * 24)
    @State private var notify = true
    @State private var didSave = false

    private var l10n: L10n {
        L10n(store.preferences.language)
    }

    private var cleanTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(l10n.reminderTitlePlaceholder, text: $title)
                        .font(BBCTypography.body)
                    TextField(l10n.reminderSubjectPlaceholder, text: $subject)
                        .font(BBCTypography.body)
                }

                Section {
                    DatePicker(
                        l10n.reminderDueDateLabel,
                        selection: $dueDate,
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    .font(BBCTypography.bodyMedium)
                    .environment(\.locale, store.preferences.language.locale)

                    Toggle(l10n.notifyDeadlineToggle, isOn: $notify)
                        .font(BBCTypography.bodyMedium)
                        .tint(BBCTheme.Colors.brandPrimary)
                }

                Section {
                    Button {
                        saveReminder()
                    } label: {
                        Text(l10n.saveWeight)
                    }
                    .buttonStyle(BBCPrimaryButtonStyle())
                    .disabled(cleanTitle.isEmpty || didSave)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }
            .scrollContentBackground(.hidden)
            .background(BBCTheme.Colors.canvas)
            .navigationTitle(l10n.addReminderSheetTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(l10n.cancel) { dismiss() }
                        .font(BBCTypography.controlLabel)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(l10n.saveWeight) {
                        saveReminder()
                    }
                    .font(BBCTypography.controlLabel)
                    .disabled(cleanTitle.isEmpty || didSave)
                }
            }
        }
        .tint(BBCTheme.Colors.brandPrimary)
    }

    private func saveReminder() {
        guard !didSave, !cleanTitle.isEmpty else { return }
        didSave = true
        let cleanSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        store.addReminder(
            title: cleanTitle,
            notes: nil,
            dueDate: dueDate,
            subject: cleanSubject.isEmpty ? nil : cleanSubject,
            notify: notify
        )
        dismiss()
    }
}
