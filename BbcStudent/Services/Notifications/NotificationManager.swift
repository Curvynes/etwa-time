import Foundation
import UserNotifications

struct LocalNotificationPayload: Identifiable, Equatable, Sendable {
    enum NotificationCategory: String, Codable, Equatable, Sendable {
        case newGrade
        case cancelledSchoolLesson
        case cancelledOrDelayedTrain
        case extranetApproval
        case monthlyTimeSubmission
        case personalReminder
    }

    let id: String
    let category: NotificationCategory
    let title: String
    let body: String
}

struct ScheduledNotificationSpec: Identifiable, Equatable, Sendable {
    let id: String
    let category: LocalNotificationPayload.NotificationCategory
    let title: String
    let body: String
    let triggerDateComponents: DateComponents
}

/// Pure, unit-testable snapshot diffing and local schedule planner for Bbc Student notifications.
enum SyncChangeDetector {
    static let zurichTimeZone = TimeZone(identifier: "Europe/Zurich") ?? .current
    static let severeTrainDelayMinutes = 5

    private static let approvalKeywords: [String] = [
        "notenabzug",
        "notenauszug",
        "notenblatt",
        "zeugnis",
        "freigabe",
        "freigegeben",
        "genehmig",
        "bestätig",
        "monatsabschluss",
        "abschluss",
        "approval",
        "approved",
        "released",
        "report",
        "gradebook",
        "completion",
        "abzug",
        "auszug"
    ]

    static func detectExtranetChanges(
        previous: ExtranetDashboardSnapshot?,
        current: ExtranetDashboardSnapshot,
        preferences: NotificationPreferences,
        language: AppLanguage
    ) -> [LocalNotificationPayload] {
        guard preferences.isEnabled, let previous else { return [] }

        var payloads: [LocalNotificationPayload] = []

        if preferences.notifyNewGrades {
            let previousGradeIDs = Set(previous.grades.map(\.id))
            for grade in current.grades where !previousGradeIDs.contains(grade.id) {
                let module = (grade.moduleName?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap {
                    $0.isEmpty ? nil : $0
                } ?? "Module \(grade.moduleID)"
                let formatted = formatGrade(grade.grade)
                let title = language == .german ? "Neue Note: \(module)" : "New Grade: \(module)"
                let body = language == .german
                    ? "Note \(formatted) wurde im Extranet erfasst."
                    : "Grade \(formatted) was recorded in Extranet."
                payloads.append(
                    LocalNotificationPayload(
                        id: "grade-\(grade.id)",
                        category: .newGrade,
                        title: title,
                        body: body
                    )
                )
            }
        }

        if preferences.notifyExtranetApprovals {
            let previousStates = Dictionary(
                previous.monthlyCompletions.map { ($0.id, $0.state) },
                uniquingKeysWith: { first, _ in first }
            )

            for completion in current.monthlyCompletions {
                let prevState = previousStates[completion.id]
                let monthLabel = formattedMonth(for: completion, language: language)

                if completion.state == .released && prevState != .released {
                    let title = language == .german
                        ? "Monatsabschluss freigegeben"
                        : "Monthly Timesheet Approved"
                    let body = language == .german
                        ? "Dein Monatsabschluss (\(monthLabel)) wurde im Extranet freigegeben."
                        : "Your monthly timesheet (\(monthLabel)) was released in Extranet."
                    payloads.append(
                        LocalNotificationPayload(
                            id: "completion-released-\(completion.id)",
                            category: .extranetApproval,
                            title: title,
                            body: body
                        )
                    )
                } else if completion.state == .rejected && prevState != .rejected {
                    let title = language == .german
                        ? "Monatsabschluss abgelehnt"
                        : "Monthly Timesheet Rejected"
                    let body = language == .german
                        ? "Dein Monatsabschluss (\(monthLabel)) erfordert eine Korrektur."
                        : "Your monthly timesheet (\(monthLabel)) requires a correction."
                    payloads.append(
                        LocalNotificationPayload(
                            id: "completion-rejected-\(completion.id)",
                            category: .extranetApproval,
                            title: title,
                            body: body
                        )
                    )
                }
            }

            let previousNotificationIDs = Set(previous.notifications.map(\.id))
            for notification in current.notifications where !previousNotificationIDs.contains(notification.id) && !notification.seen {
                guard isApprovalOrReportNotification(notification) else { continue }
                let bodyText = notification.message.trimmingCharacters(in: .whitespacesAndNewlines)
                payloads.append(
                    LocalNotificationPayload(
                        id: "extranet-notif-\(notification.id)",
                        category: .extranetApproval,
                        title: notification.title,
                        body: bodyText.isEmpty ? notification.title : bodyText
                    )
                )
            }
        }

        return payloads
    }

    static func detectCancelledLessons(
        previous: [ICSEvent],
        current: [ICSEvent],
        schoolWeekdays: [Int] = [2, 3],
        preferences: NotificationPreferences,
        language: AppLanguage,
        minDate: Date? = nil
    ) -> [LocalNotificationPayload] {
        guard preferences.isEnabled, preferences.notifyCancelledSchoolLessons else { return [] }

        let allowedWeekdays = Set(schoolWeekdays.isEmpty ? [2, 3] : schoolWeekdays)
        let previouslyCancelledIDs = Set(previous.filter(\.isCancelled).map(\.id))

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zurichTimeZone

        let timeFormatter = DateFormatter()
        timeFormatter.locale = Locale(identifier: "en_US_POSIX")
        timeFormatter.timeZone = zurichTimeZone
        timeFormatter.dateFormat = "HH:mm"

        var payloads: [LocalNotificationPayload] = []
        for event in current where event.isCancelled && !previouslyCancelledIDs.contains(event.id) {
            if let minDate, event.endDate < minDate {
                continue
            }
            let weekday = calendar.component(.weekday, from: event.startDate)
            guard allowedWeekdays.contains(weekday) else { continue }

            let startText = timeFormatter.string(from: event.startDate)
            let locationSuffix = (event.location?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap {
                $0.isEmpty ? nil : " · \($0)"
            } ?? ""

            let title = language == .german
                ? "Lektion fällt aus: \(event.title)"
                : "Lesson Cancelled: \(event.title)"
            let body = language == .german
                ? "Stundenplan ab \(startText)\(locationSuffix) wurde abgesagt."
                : "Scheduled lesson at \(startText)\(locationSuffix) is cancelled."

            payloads.append(
                LocalNotificationPayload(
                    id: "lesson-cancelled-\(event.id)",
                    category: .cancelledSchoolLesson,
                    title: title,
                    body: body
                )
            )
        }

        return payloads
    }

    static func detectSBBDisruptions(
        previous: [SBBConnection],
        current: [SBBConnection],
        preferences: NotificationPreferences,
        language: AppLanguage,
        severeDelayThresholdMinutes: Int = SyncChangeDetector.severeTrainDelayMinutes
    ) -> [LocalNotificationPayload] {
        guard preferences.isEnabled, preferences.notifyCancelledTrains else { return [] }

        var previousByID: [String: (isCancelled: Bool, maxDelay: Int)] = [:]
        var previousBySig: [String: (isCancelled: Bool, maxDelay: Int)] = [:]
        for conn in previous {
            let state = (isCancelled: conn.isCancelled, maxDelay: maximumDelayMinutes(for: conn))
            previousByID[conn.id] = state
            previousBySig[conn.signature] = state
        }

        var payloads: [LocalNotificationPayload] = []
        for conn in current {
            let prev = previousByID[conn.id] ?? previousBySig[conn.signature]
            let route = "\(conn.from.station.name) -> \(conn.to.station.name)"
            let maxDelay = maximumDelayMinutes(for: conn)

            if conn.isCancelled && (prev?.isCancelled != true) {
                let title = language == .german
                    ? "Zugausfall: \(conn.primaryProduct)"
                    : "Train Cancelled: \(conn.primaryProduct)"
                let body = language == .german
                    ? "Verbindung \(route) fällt aus."
                    : "Connection \(route) is cancelled."
                payloads.append(
                    LocalNotificationPayload(
                        id: "sbb-cancelled-\(conn.id)",
                        category: .cancelledOrDelayedTrain,
                        title: title,
                        body: body
                    )
                )
            } else if maxDelay >= severeDelayThresholdMinutes && ((prev?.maxDelay ?? 0) < severeDelayThresholdMinutes) {
                let title = language == .german
                    ? "Verspätung +\(maxDelay) Min.: \(conn.primaryProduct)"
                    : "Delay +\(maxDelay) min: \(conn.primaryProduct)"
                let body = language == .german
                    ? "Verbindung \(route) hat +\(maxDelay) Minuten Verspätung."
                    : "Connection \(route) is delayed by +\(maxDelay) minutes."
                payloads.append(
                    LocalNotificationPayload(
                        id: "sbb-delay-\(conn.id)",
                        category: .cancelledOrDelayedTrain,
                        title: title,
                        body: body
                    )
                )
            }
        }

        return payloads
    }

    static func buildScheduledSpecs(
        preferences: DisplayPreferences,
        now: Date = Date(),
        timeZone: TimeZone = zurichTimeZone
    ) -> [ScheduledNotificationSpec] {
        guard preferences.notifications.isEnabled else { return [] }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone

        var specs: [ScheduledNotificationSpec] = []

        if preferences.notifications.notifyMonthlyTimeSubmission {
            let monthlyDates = upcomingMonthlySubmissionDates(from: now, count: 3, timeZone: timeZone)
            let title = preferences.language == .german
                ? "Monatsabschluss Arbeitszeit"
                : "Monthly Time Submission"
            let body = preferences.language == .german
                ? "Monatsende steht bevor: Bitte Arbeitszeit im Bbc-Extranet prüfen und abgeben."
                : "Month end is approaching: please review and submit your working hours in BBCAG Extranet."

            for (offset, date) in monthlyDates.enumerated() {
                var comps = calendar.dateComponents([.timeZone, .year, .month, .day, .hour, .minute], from: date)
                comps.timeZone = timeZone
                specs.append(
                    ScheduledNotificationSpec(
                        id: "bbc.monthly.\(offset)",
                        category: .monthlyTimeSubmission,
                        title: title,
                        body: body,
                        triggerDateComponents: comps
                    )
                )
            }
        }

        if preferences.notifications.notifyPersonalReminders {
            let pendingReminders = preferences.reminders
                .filter { !$0.isCompleted && $0.notifyAtDeadline && $0.dueDate > now }
                .sorted { $0.dueDate < $1.dueDate }
            let remainingCapacity = max(0, 60 - specs.count)
            for reminder in pendingReminders.prefix(remainingCapacity) {
                var comps = calendar.dateComponents([.timeZone, .year, .month, .day, .hour, .minute], from: reminder.dueDate)
                comps.timeZone = timeZone
                let detail = [reminder.subject, reminder.notes]
                    .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                    .joined(separator: " · ")
                let body = detail.isEmpty
                    ? (preferences.language == .german ? "Frist erreicht." : "Reminder deadline reached.")
                    : detail

                specs.append(
                    ScheduledNotificationSpec(
                        id: "bbc.reminder.\(reminder.id)",
                        category: .personalReminder,
                        title: reminder.title,
                        body: body,
                        triggerDateComponents: comps
                    )
                )
            }
        }

        return specs
    }

    /// Computes upcoming month-end working-time hand-in reminder dates (last weekday of each month at 16:00 Zurich time).
    static func upcomingMonthlySubmissionDates(
        from now: Date = Date(),
        count: Int = 3,
        timeZone: TimeZone = zurichTimeZone
    ) -> [Date] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone

        var results: [Date] = []
        var monthOffset = 0
        while results.count < count && monthOffset < 12 {
            guard let anchor = calendar.date(byAdding: .month, value: monthOffset, to: now),
                  let monthInterval = calendar.dateInterval(of: .month, for: anchor),
                  let lastDayOfMonth = calendar.date(byAdding: .day, value: -1, to: monthInterval.end) else {
                monthOffset += 1
                continue
            }

            var candidate = lastDayOfMonth
            // Step back from Sunday (1) or Saturday (7) to Friday.
            while [1, 7].contains(calendar.component(.weekday, from: candidate)) {
                guard let previousDay = calendar.date(byAdding: .day, value: -1, to: candidate) else { break }
                candidate = previousDay
            }

            var comps = calendar.dateComponents([.year, .month, .day], from: candidate)
            comps.hour = 16
            comps.minute = 0
            comps.second = 0

            if let scheduled = calendar.date(from: comps), scheduled > now {
                results.append(scheduled)
            }
            monthOffset += 1
        }
        return results
    }

    private static func maximumDelayMinutes(for connection: SBBConnection) -> Int {
        var maxDelay = max(connection.from.delay ?? 0, connection.to.delay ?? 0)
        for section in connection.sections ?? [] {
            maxDelay = max(maxDelay, section.departure.delay ?? 0, section.arrival.delay ?? 0)
        }
        return maxDelay
    }

    private static func isApprovalOrReportNotification(_ notification: ExtranetNotification) -> Bool {
        let haystack = [
            notification.title,
            notification.message,
            notification.type ?? ""
        ]
        .joined(separator: " ")
        .lowercased()
        return approvalKeywords.contains { haystack.contains($0) }
    }

    private static func formatGrade(_ grade: Double) -> String {
        guard grade.isFinite else { return "-" }
        let formatted = String(format: "%.2f", grade)
        if formatted.hasSuffix("0") {
            return String(formatted.dropLast())
        }
        return formatted
    }

    private static func formattedMonth(for completion: MonthlyCompletion, language: AppLanguage) -> String {
        if let date = completion.affectingDate {
            let formatter = DateFormatter()
            formatter.locale = language.locale
            formatter.timeZone = zurichTimeZone
            formatter.dateFormat = "MMMM yyyy"
            return formatter.string(from: date)
        }
        return completion.rawAffectingDate ?? completion.id
    }
}

/// Schedules local iOS notifications via `UNUserNotificationCenter` for sync alerts and deadlines.
final class NotificationManager: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let foregroundBannerOptions: UNNotificationPresentationOptions = [.banner, .list, .sound, .badge]

    private static let eventPrefix = "bbc.event."
    private static let reminderPrefix = "bbc.reminder."
    private static let monthlyPrefix = "bbc.monthly."
    private let syncSerializer = NotificationSyncSerializer()

    override init() {
        super.init()
    }

    func installForegroundDelegate() {
        UNUserNotificationCenter.current().delegate = self
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        Self.foregroundBannerOptions
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {}

    func requestAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        do {
            return try await center.requestAuthorization(options: [.alert, .badge, .sound])
        } catch {
            return false
        }
    }

    func checkAuthorizationStatus() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .denied, .notDetermined:
            return false
        @unknown default:
            return false
        }
    }

    func scheduleImmediateNotifications(_ payloads: [LocalNotificationPayload]) async {
        guard !payloads.isEmpty else { return }
        guard await checkAuthorizationStatus() else { return }

        let center = UNUserNotificationCenter.current()
        var seenIDs = Set<String>()

        for payload in payloads where seenIDs.insert(payload.id).inserted {
            let content = UNMutableNotificationContent()
            content.title = payload.title
            content.body = payload.body
            content.sound = .default

            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
            let request = UNNotificationRequest(
                identifier: "\(Self.eventPrefix)\(payload.id)",
                content: content,
                trigger: trigger
            )
            try? await center.add(request)
        }
    }

    func syncScheduledNotifications(preferences: DisplayPreferences, now: Date = Date()) async {
        let generation = await syncSerializer.nextGeneration()
        await syncSerializer.acquire()
        await performSyncScheduledNotifications(preferences: preferences, now: now, generation: generation)
        await syncSerializer.release()
    }

    private func performSyncScheduledNotifications(
        preferences: DisplayPreferences,
        now: Date,
        generation: UInt64
    ) async {
        guard await syncSerializer.isCurrent(generation) else { return }

        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        guard await syncSerializer.isCurrent(generation) else { return }

        let managedIDs = pending
            .map(\.identifier)
            .filter { $0.hasPrefix(Self.reminderPrefix) || $0.hasPrefix(Self.monthlyPrefix) }

        if !managedIDs.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: managedIDs)
        }

        guard preferences.notifications.isEnabled else { return }
        guard await checkAuthorizationStatus() else { return }
        guard await syncSerializer.isCurrent(generation) else { return }

        let specs = SyncChangeDetector.buildScheduledSpecs(preferences: preferences, now: now)
        for spec in specs {
            guard await syncSerializer.isCurrent(generation) else { return }
            let content = UNMutableNotificationContent()
            content.title = spec.title
            content.body = spec.body
            content.sound = .default

            let trigger = UNCalendarNotificationTrigger(dateMatching: spec.triggerDateComponents, repeats: false)
            guard trigger.nextTriggerDate() != nil else { continue }
            let request = UNNotificationRequest(
                identifier: spec.id,
                content: content,
                trigger: trigger
            )
            try? await center.add(request)
        }
    }
}

private actor NotificationSyncSerializer {
    private var latestGeneration: UInt64 = 0
    private var isRunning = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func nextGeneration() -> UInt64 {
        latestGeneration &+= 1
        return latestGeneration
    }

    func isCurrent(_ generation: UInt64) -> Bool {
        generation == latestGeneration
    }

    func acquire() async {
        if !isRunning {
            isRunning = true
            return
        }
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }

    func release() {
        if waiters.isEmpty {
            isRunning = false
        } else {
            let next = waiters.removeFirst()
            next.resume()
        }
    }
}
