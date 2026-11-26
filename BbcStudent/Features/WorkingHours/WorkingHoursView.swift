import SwiftUI

struct WorkingHoursView: View {
    @Bindable var store: AppStore

    private var vm: WorkingHoursViewModel {
        WorkingHoursViewModel(store: store)
    }

    private var l10n: L10n {
        L10n(store.preferences.language)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.md) {
                if !store.extranetConnection.isConnected && store.extranetSnapshot == nil {
                    EmptyStateView(
                        iconName: "clock",
                        title: "Extranet \(l10n.notConnected)",
                        message: l10n.extranetNotConnectedHours,
                        actionTitle: "\(l10n.connect) Extranet",
                        action: { store.beginExtranetSignIn() }
                    )
                } else {
                    if store.extranetSync.freshness.isCached {
                        StatusBanner(
                            severity: .info,
                            message: l10n.cachedAt(store.extranetSync.lastSyncedAt.map { dateTimeFormatter.string(from: $0) } ?? "")
                        )
                    }

                    HeroSummaryCard(
                        gradient: .victoryGreen,
                        eyebrow: l10n.hoursEyebrow,
                        title: vm.summary?.activeCalculationBase?.workModelName ?? l10n.hoursTitle,
                        badgeText: store.extranetSync.freshness.isCached ? l10n.cached : "Extranet",
                        metrics: vm.accountMetrics
                    )

                    todaySection
                    periodSummariesSection
                    monthlyCompletionsSection

                    Button {
                        store.openExtranetTimesheetWeb()
                    } label: {
                        HStack {
                            Text(l10n.recordEditHours)
                            Spacer()
                            SourceBadge(label: "Extranet Web View", color: BBCTheme.Colors.brandBlue)
                        }
                    }
                    .buttonStyle(BBCSecondaryButtonStyle())
                }
            }
            .padding(BBCTheme.Spacing.md)
        }
        .background(BBCTheme.Colors.canvas)
        .navigationTitle(l10n.navHours)
        .refreshable {
            await store.refreshExtranet()
        }
    }

    private var todaySection: some View {
        let dailyTarget = vm.summary?.effectiveDailyTargetMinutes ?? WorkingHoursSummary.defaultDailyTargetMinutes
        return VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
            SectionHeader(l10n.today) {
                if let summary = vm.summary {
                    Text(WorkingHoursSummary.formatMinutes(summary.todayMinutes))
                        .font(BBCTypography.cardTitle)
                        .foregroundStyle(BBCTheme.Colors.brandPrimary)
                        .bbcNumeric()
                }
            }

            SectionContainer(padding: 0) {
                if vm.todayRecords.isEmpty {
                    HStack {
                        Text(l10n.noEntriesToday)
                            .font(BBCTypography.body)
                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                        Spacer()
                        Text(l10n.targetPrefix(WorkingHoursSummary.formatMinutes(dailyTarget)))
                            .font(BBCTypography.caption)
                            .foregroundStyle(BBCTheme.Colors.inkTertiary)
                            .bbcNumeric()
                    }
                    .padding(BBCTheme.Spacing.md)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(vm.todayRecords.enumerated()), id: \.element.id) { idx, record in
                            HStack(spacing: BBCTheme.Spacing.sm) {
                                if record.isOpenInterval {
                                    Circle()
                                        .fill(BBCTheme.Colors.positive)
                                        .frame(width: 6.5, height: 6.5)
                                }

                                Text("\(record.interval.from ?? "--:--") – \(record.interval.to ?? l10n.ongoing)")
                                    .font(BBCTypography.bodyMedium)
                                    .foregroundStyle(record.isOpenInterval ? BBCTheme.Colors.positive : BBCTheme.Colors.inkPrimary)
                                    .bbcNumeric()

                                Spacer()

                                if let mins = record.durationMinutes() {
                                    Text(WorkingHoursSummary.formatMinutes(mins))
                                        .font(BBCTypography.body)
                                        .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                        .bbcNumeric()
                                }
                            }
                            .padding(.horizontal, BBCTheme.Spacing.md)
                            .padding(.vertical, BBCTheme.Spacing.sm)

                            if idx < vm.todayRecords.count - 1 {
                                HairlineDivider()
                            }
                        }

                        if let summary = vm.summary {
                            HairlineDivider()
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(l10n.dailyTarget)
                                        .font(BBCTypography.caption)
                                        .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                    Spacer()
                                    Text("\(WorkingHoursSummary.formatMinutes(summary.todayMinutes)) / \(WorkingHoursSummary.formatMinutes(dailyTarget))")
                                        .font(BBCTypography.captionBold)
                                        .foregroundStyle(BBCTheme.Colors.inkPrimary)
                                        .bbcNumeric()
                                }
                                let fraction = dailyTarget > 0 ? min(1.0, Double(summary.todayMinutes) / Double(dailyTarget)) : 0
                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule()
                                            .fill(BBCTheme.Colors.border)
                                        Capsule()
                                            .fill(BBCTheme.Colors.positive)
                                            .frame(width: max(0, geo.size.width * fraction))
                                    }
                                }
                                .frame(height: 5)
                            }
                            .padding(.horizontal, BBCTheme.Spacing.md)
                            .padding(.vertical, 10)
                            .background(BBCTheme.Colors.surfaceSubtle)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var periodSummariesSection: some View {
        if let summary = vm.summary {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
                SectionHeader(l10n.periodsWorkModel)

                SectionContainer(padding: 0) {
                    VStack(spacing: 0) {
                        summaryRow(
                            title: l10n.thisWeek,
                            value: WorkingHoursSummary.formatMinutes(summary.weekMinutes),
                            target: l10n.targetPrefix(WorkingHoursSummary.formatMinutes(summary.effectiveWeeklyTargetMinutes))
                        )

                        HairlineDivider()

                        summaryRow(
                            title: l10n.thisMonthLogged,
                            value: WorkingHoursSummary.formatMinutes(summary.monthMinutes),
                            target: nil
                        )

                        if let base = summary.activeCalculationBase {
                            HairlineDivider()
                            VStack(alignment: .leading, spacing: 2) {
                                Text(base.workModelName ?? l10n.periodsWorkModel)
                                    .font(BBCTypography.cardTitle)
                                    .foregroundStyle(BBCTheme.Colors.inkPrimary)

                                let details = [
                                    base.workTimePercentage.flatMap { $0.isFinite ? "\(Int($0.rounded()))%" : nil },
                                    base.numberOfVacationDaysPerYear.flatMap {
                                        $0.isFinite ? "\(Int($0.rounded())) \(store.preferences.language == .german ? "Ferientage/Jahr" : "vacation days/yr")" : nil
                                    },
                                    base.calendarName
                                ]
                                .compactMap { $0 }
                                .joined(separator: " · ")

                                if !details.isEmpty {
                                    Text(details)
                                        .font(BBCTypography.caption)
                                        .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                        .bbcNumeric()
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, BBCTheme.Spacing.md)
                            .padding(.vertical, BBCTheme.Spacing.sm)
                        }
                    }
                }
            }
        }
    }

    private var monthlyCompletionsSection: some View {
        VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
            SectionHeader(l10n.monthlyCompletions)

            SectionContainer(padding: 0) {
                if vm.monthlyCompletions.isEmpty {
                    Text(l10n.noCompletions)
                        .font(BBCTypography.body)
                        .foregroundStyle(BBCTheme.Colors.inkSecondary)
                        .padding(BBCTheme.Spacing.md)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(vm.monthlyCompletions.enumerated()), id: \.element.id) { idx, completion in
                            let content = HStack(spacing: BBCTheme.Spacing.sm) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(completion.affectingDate.map { monthFormatter.string(from: $0) } ?? (completion.rawAffectingDate ?? "Month"))
                                        .font(BBCTypography.cardTitle)
                                        .foregroundStyle(BBCTheme.Colors.inkPrimary)

                                    HStack(spacing: BBCTheme.Spacing.sm) {
                                        if let flex = vm.flexSeconds(for: completion) {
                                            Text("\(l10n.metricFlextime) \(WorkingHoursSummary.formatSeconds(flex))")
                                                .font(BBCTypography.caption)
                                                .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                                .bbcNumeric()
                                        }
                                        if let vac = completion.vacationAccount {
                                            Text("\(l10n.metricVacation) \(WorkingHoursSummary.formatDays(fromSeconds: vac.computedSeconds, language: store.preferences.language))")
                                                .font(BBCTypography.caption)
                                                .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                                .bbcNumeric()
                                        }
                                    }
                                }

                                Spacer()

                                SourceBadge(label: localizedStateLabel(completion.state), color: statusColor(for: completion.state))

                                if completion.reportURL != nil || completion.frontendURL != nil {
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(BBCTheme.Colors.inkTertiary)
                                }
                            }
                            .padding(.horizontal, BBCTheme.Spacing.md)
                            .padding(.vertical, BBCTheme.Spacing.sm)

                            if let target = completion.reportURL ?? completion.frontendURL {
                                Button {
                                    let title = completion.affectingDate.map { monthFormatter.string(from: $0) } ?? l10n.monthlyCompletions
                                    store.openExtranetURL(target, title: title)
                                } label: {
                                    content
                                }
                                .buttonStyle(.plain)
                            } else {
                                content
                            }

                            if idx < vm.monthlyCompletions.count - 1 {
                                HairlineDivider()
                            }
                        }
                    }
                }
            }
        }
    }

    private func summaryRow(title: String, value: String, target: String?) -> some View {
        HStack {
            Text(title)
                .font(BBCTypography.cardTitle)
                .foregroundStyle(BBCTheme.Colors.inkPrimary)
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(value)
                    .font(BBCTypography.bodyMedium)
                    .foregroundStyle(BBCTheme.Colors.inkPrimary)
                    .bbcNumeric()
                if let target {
                    Text(target)
                        .font(BBCTypography.caption)
                        .foregroundStyle(BBCTheme.Colors.inkSecondary)
                        .bbcNumeric()
                }
            }
        }
        .padding(.horizontal, BBCTheme.Spacing.md)
        .padding(.vertical, BBCTheme.Spacing.sm)
    }

    private func localizedStateLabel(_ state: MonthlyCompletion.State) -> String {
        let isDe = store.preferences.language == .german
        switch state {
        case .open: return isDe ? "Offen" : "Open"
        case .completed: return isDe ? "Eingereicht" : "Submitted"
        case .rejected: return isDe ? "Abgelehnt" : "Rejected"
        case .released: return isDe ? "Freigegeben" : "Released"
        case .unknown: return "Status"
        }
    }

    private func statusColor(for state: MonthlyCompletion.State) -> Color {
        switch state {
        case .released: return BBCTheme.Colors.positive
        case .completed: return BBCTheme.Colors.brandBlue
        case .rejected: return BBCTheme.Colors.critical
        case .open, .unknown: return BBCTheme.Colors.inkSecondary
        }
    }

    private var monthFormatter: DateFormatter {
        let f = DateFormatter()
        f.locale = store.preferences.language.locale
        f.dateFormat = "MMMM yyyy"
        return f
    }

    private var dateTimeFormatter: DateFormatter {
        let f = DateFormatter()
        f.locale = store.preferences.language.locale
        f.dateFormat = "d.M, H:mm"
        return f
    }
}
