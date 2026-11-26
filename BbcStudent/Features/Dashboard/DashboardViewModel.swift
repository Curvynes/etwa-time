import Foundation

struct DashboardAnnouncementItem: Identifiable, Equatable {
    let id: String
    let title: String
    let body: String
    let subtitle: String
    let date: Date?
    let source: DataSourceKind
    let course: MoodleCourse?
    let extranetURL: String?
}

@MainActor
struct DashboardViewModel {
    let store: AppStore

    var l10n: L10n {
        L10n(store.preferences.language)
    }

    var headerDateText: String {
        let formatter = DateFormatter()
        formatter.locale = store.preferences.language.locale
        formatter.dateFormat = "EEEE, d. MMMM"
        return formatter.string(from: Date())
    }

    var todayEvents: [UnifiedCalendarEvent] {
        let calendar = Calendar.current
        return store.unifiedCalendarEvents.filter { calendar.isDateInToday($0.startDate) }
    }

    var upcomingEvents: [UnifiedCalendarEvent] {
        let now = Date()
        return store.unifiedCalendarEvents
            .filter { $0.endDate >= now }
            .prefix(5)
            .map { $0 }
    }

    var upcomingExams: [UnifiedCalendarEvent] {
        let now = Date()
        return store.unifiedCalendarEvents
            .filter { $0.category == .exam && $0.endDate >= now }
            .prefix(5)
            .map { $0 }
    }

    var enabledWidgets: [DashboardWidgetKind] {
        store.preferences.dashboardWidgets
            .filter(\.isEnabled)
            .map(\.kind)
    }

    var hasAnyOverviewContent: Bool {
        store.hasAnyConnection
            || store.extranetSnapshot != nil
            || store.moodleSnapshot != nil
            || !store.unifiedCalendarEvents.isEmpty
            || store.preferences.commute.hasConfiguredRoute
            || !store.preferences.commute.manualTrains.isEmpty
            || store.preferences.weather.homePlace != nil
            || store.preferences.weather.workplacePlace != nil
            || !store.preferences.manualExams.isEmpty
            || !store.preferences.reminders.isEmpty
    }

    var orderedReminders: [PersonalReminder] {
        let open = store.preferences.reminders
            .filter { !$0.isCompleted }
            .sorted { $0.dueDate < $1.dueDate }
        let completed = store.preferences.reminders
            .filter(\.isCompleted)
            .sorted { $0.dueDate > $1.dueDate }
        return open + completed
    }

    var openRemindersCount: Int {
        store.preferences.reminders.filter { !$0.isCompleted }.count
    }

    var displayedSBBConnections: [SBBConnection] {
        let connections = store.sbbConnections
        guard let preferred = store.preferences.commute.preferredTrainSignature,
              let pinnedIdx = connections.firstIndex(where: { $0.signature == preferred }) else {
            return Array(connections.prefix(3))
        }
        var ordered = connections
        let pinned = ordered.remove(at: pinnedIdx)
        ordered.insert(pinned, at: 0)
        return Array(ordered.prefix(3))
    }

    var upcomingAssignments: [MoodleAssignment] {
        let cutoff = Date().addingTimeInterval(-60 * 60 * 12)
        return (store.moodleSnapshot?.assignments ?? [])
            .filter { ($0.dueDate ?? .distantPast) >= cutoff }
            .sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
            .prefix(5)
            .map { $0 }
    }

    var recentAnnouncements: [DashboardAnnouncementItem] {
        var items: [DashboardAnnouncementItem] = []
        let courseLookup = Dictionary(
            uniqueKeysWithValues: (store.moodleSnapshot?.courses ?? []).map { ($0.id, $0) }
        )

        for announcement in (store.moodleSnapshot?.announcements ?? []).prefix(6) {
            items.append(
                DashboardAnnouncementItem(
                    id: "moodle-\(announcement.id)",
                    title: announcement.subject,
                    body: announcement.cleanMessage,
                    subtitle: [announcement.courseName, announcement.authorName]
                        .compactMap { $0 }
                        .filter { !$0.isEmpty }
                        .joined(separator: " · "),
                    date: announcement.createdAt,
                    source: .moodle,
                    course: courseLookup[announcement.courseID],
                    extranetURL: nil
                )
            )
        }

        for notification in (store.extranetSnapshot?.notifications ?? []).prefix(6) {
            items.append(
                DashboardAnnouncementItem(
                    id: "extranet-\(notification.id)",
                    title: notification.title,
                    body: notification.message,
                    subtitle: notification.seen ? "Extranet" : "Extranet · Unread",
                    date: notification.createdAt,
                    source: .extranet,
                    course: nil,
                    extranetURL: notification.url
                )
            )
        }

        return items
            .sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
            .prefix(5)
            .map { $0 }
    }

    var quickAccessCourses: [MoodleCourse] {
        Array((store.moodleSnapshot?.courses ?? []).prefix(4))
    }

    var latestGrade: ExtranetGrade? {
        store.extranetSnapshot?.grades.first
    }

    var keyMetrics: [MetricStripItem] {
        let hoursValue: String
        let hoursDetail: String?
        if let summary = store.workingHoursSummary {
            hoursValue = WorkingHoursSummary.formatMinutes(summary.todayMinutes)
            if let flex = summary.flextimeSeconds {
                hoursDetail = "Flex \(WorkingHoursSummary.formatSeconds(flex))"
            } else if summary.hasOpenIntervalToday {
                hoursDetail = l10n.ongoing
            } else {
                hoursDetail = l10n.today
            }
        } else {
            hoursValue = "-"
            hoursDetail = store.extranetConnection.isConnected ? l10n.noData : "Extranet"
        }

        let gradeValue: String
        let gradeDetail: String?
        if let latest = latestGrade {
            gradeValue = GradeBadge.format(latest.grade)
            gradeDetail = latest.moduleName
        } else {
            gradeValue = "-"
            gradeDetail = store.extranetConnection.isConnected ? l10n.noGradesShort : "Extranet"
        }

        let deadlineValue: String
        let deadlineDetail: String?
        if store.moodleSnapshot != nil {
            let count = upcomingAssignments.count
            deadlineValue = "\(count)"
            if let next = upcomingAssignments.first?.dueDate {
                let rel = RelativeDateTimeFormatter()
                rel.locale = store.preferences.language.locale
                deadlineDetail = rel.localizedString(for: next, relativeTo: Date())
            } else {
                deadlineDetail = l10n.upcomingShort
            }
        } else {
            deadlineValue = "-"
            deadlineDetail = store.moodleConnection.isConnected ? l10n.noData : "Moodle"
        }

        return [
            MetricStripItem(
                id: "hours",
                label: l10n.metricHoursToday,
                value: hoursValue,
                detail: hoursDetail,
                tone: .neutral
            ),
            MetricStripItem(
                id: "grade",
                label: l10n.metricLatestGrade,
                value: gradeValue,
                detail: gradeDetail,
                tone: latestGrade.map { $0.isPassing ? .positive : .critical } ?? .neutral
            ),
            MetricStripItem(
                id: "deadlines",
                label: l10n.metricDeadlines,
                value: deadlineValue,
                detail: deadlineDetail,
                tone: .brand
            )
        ]
    }
}
