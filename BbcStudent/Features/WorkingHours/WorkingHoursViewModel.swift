import Foundation

@MainActor
struct WorkingHoursViewModel {
    let store: AppStore

    var l10n: L10n {
        L10n(store.preferences.language)
    }

    var summary: WorkingHoursSummary? {
        store.workingHoursSummary
    }

    var todayRecords: [TimesheetRecord] {
        store.extranetSnapshot?.todayRecords ?? []
    }

    var monthlyCompletions: [MonthlyCompletion] {
        ExtranetService.visibleMonthlyCompletions(store.extranetSnapshot?.monthlyCompletions ?? [])
    }

    func flexSeconds(for completion: MonthlyCompletion) -> Double? {
        if completion.id == summary?.latestCompletion?.id {
            return summary?.flextimeSeconds
        }
        return completion.workTimeAccount?.computedSeconds
    }

    var accountMetrics: [MetricStripItem] {
        guard let summary else {
            return [
                MetricStripItem(id: "flex", label: l10n.metricFlextime, value: "-", detail: "Extranet"),
                MetricStripItem(id: "vac", label: l10n.metricVacation, value: "-", detail: "Extranet"),
                MetricStripItem(id: "comp", label: l10n.metricCompDays, value: "-", detail: "Extranet")
            ]
        }

        let flexText = summary.flextimeSeconds.map { WorkingHoursSummary.formatSeconds($0) } ?? "-"
        let flexTone: MetricStripItem.Tone = summary.flextimeSeconds.map { $0 >= 0 ? .positive : .warning } ?? .neutral

        let vacText = summary.vacationSeconds.map {
            WorkingHoursSummary.formatDays(fromSeconds: $0, language: store.preferences.language)
        } ?? "-"
        let compText = summary.compensationSeconds.map {
            WorkingHoursSummary.formatDays(fromSeconds: $0, language: store.preferences.language)
        } ?? "-"

        let monthLabel: String
        if let aff = summary.latestCompletion?.affectingDate {
            let f = DateFormatter()
            f.locale = store.preferences.language.locale
            f.dateFormat = "MMM yyyy"
            monthLabel = f.string(from: aff)
        } else {
            monthLabel = "Extranet"
        }

        return [
            MetricStripItem(id: "flex", label: l10n.metricFlextime, value: flexText, detail: summary.currentMonthFlextimeSeconds == nil ? monthLabel : (store.preferences.language == .german ? "Stand heute" : "Through today"), tone: flexTone),
            MetricStripItem(id: "vac", label: l10n.metricVacation, value: vacText, detail: monthLabel, tone: .neutral),
            MetricStripItem(id: "comp", label: l10n.metricCompDays, value: compText, detail: monthLabel, tone: .neutral)
        ]
    }
}
