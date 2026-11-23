import Foundation

/// Fetches student profile, grades, modules, timesheet records, monthly completions, calculation bases,
/// and notifications from the verified BBCAG Extranet REST endpoints.
final class ExtranetService: Sendable {
    private let apiClient: ExtranetAPIClient
    private let authService: ExtranetAuthService

    init(apiClient: ExtranetAPIClient, authService: ExtranetAuthService) {
        self.apiClient = apiClient
        self.authService = authService
    }

    func fetchSnapshot() async throws -> ExtranetDashboardSnapshot {
        // Ensure we have a fresh token and resolve the student's Extranet Person ID (`extra_person` JWT claim).
        _ = try await authService.validAccessToken()
        guard let personID = await authService.currentToken()?.personID, !personID.isEmpty else {
            throw HTTPError.decodingFailed("Missing 'extra_person' claim in Extranet access token.")
        }

        var warnings: [String] = []

        async let profileTask = captureResult { try await self.fetchPersonProfile(personID: personID) }
        async let gradeBooksTask = captureResult { try await self.fetchGradeBooks(personID: personID) }
        async let gradesTask = captureResult { try await self.fetchGradesWithModules(personID: personID) }
        async let todayRecordsTask = captureResult { try await self.fetchTodaysRecords() }
        async let periodRecordsTask = captureResult { try await self.fetchCurrentMonthAndWeekRecords(personID: personID) }
        async let completionsTask = captureResult { try await self.fetchMonthlyCompletions(personID: personID) }
        async let calcBasesTask = captureResult { try await self.fetchCalculationBases(personID: personID) }
        async let notificationsTask = captureResult { try await self.fetchNotifications() }

        let (
            profileResult,
            gradeBooksResult,
            gradesResult,
            todayRecordsResult,
            periodRecordsResult,
            completionsResult,
            calcBasesResult,
            notificationsResult
        ) = await (
            profileTask,
            gradeBooksTask,
            gradesTask,
            todayRecordsTask,
            periodRecordsTask,
            completionsTask,
            calcBasesTask,
            notificationsTask
        )

        // If every core endpoint failed with unauthorized, propagate session expiration immediately.
        let resultsToCheck: [Error?] = [
            profileResult.error,
            gradesResult.error,
            todayRecordsResult.error,
            completionsResult.error
        ]
        if resultsToCheck.compactMap({ $0 }).contains(where: { isUnauthorized($0) }) {
            throw HTTPError.unauthorized
        }

        let profile = profileResult.value
        if let err = profileResult.error { warnings.append("Profile: \(err.localizedDescription)") }

        let gradeBooks = gradeBooksResult.value ?? []
        if let err = gradeBooksResult.error, !isForbidden(err) {
            warnings.append("GradeBooks: \(err.localizedDescription)")
        }

        let grades = gradesResult.value ?? []
        if let err = gradesResult.error, !isForbidden(err) {
            warnings.append("Grades: \(err.localizedDescription)")
        }

        let todayRecords = todayRecordsResult.value ?? []
        if let err = todayRecordsResult.error, !isForbidden(err) {
            warnings.append("Today's records: \(err.localizedDescription)")
        }

        let periodRecords = periodRecordsResult.value ?? []
        if let err = periodRecordsResult.error, !isForbidden(err) {
            warnings.append("Period records: \(err.localizedDescription)")
        }

        let completions = completionsResult.value ?? []
        if let err = completionsResult.error, !isForbidden(err) {
            warnings.append("Monthly completions: \(err.localizedDescription)")
        }

        let calcBases = calcBasesResult.value ?? []
        if let err = calcBasesResult.error, !isForbidden(err) {
            warnings.append("Calculation bases: \(err.localizedDescription)")
        }

        let notifications = notificationsResult.value ?? []
        if let err = notificationsResult.error, !isForbidden(err) {
            warnings.append("Notifications: \(err.localizedDescription)")
        }

        return ExtranetDashboardSnapshot(
            profile: profile,
            grades: grades,
            gradeBooks: gradeBooks,
            todayRecords: todayRecords,
            periodRecords: periodRecords,
            monthlyCompletions: completions,
            calculationBases: calcBases,
            notifications: notifications,
            partialWarnings: warnings
        )
    }

    // MARK: - Verified Endpoints

    func fetchPersonProfile(personID: String) async throws -> ExtranetPersonProfile {
        try await apiClient.get(
            ExtranetPersonProfile.self,
            path: "/api/person/v1/person/\(personID)",
            queryItems: [URLQueryItem(name: "expand", value: "relatedResources,additionalInformation")]
        )
    }

    func fetchGradeBooks(personID: String) async throws -> [ExtranetGradeBook] {
        try await apiClient.get(
            [ExtranetGradeBook].self,
            path: "/api/gradebook/v1/gradebook",
            queryItems: [
                URLQueryItem(name: "personId", value: personID),
                URLQueryItem(name: "per_page", value: "100")
            ]
        )
    }

    func fetchGradesWithModules(personID: String) async throws -> [ExtranetGrade] {
        let grades = try await apiClient.get(
            [ExtranetGrade].self,
            path: "/api/gradebook/v1/grade",
            queryItems: [URLQueryItem(name: "personId", value: personID)]
        )

        let moduleIDs = Array(Set(grades.map(\.moduleID).filter { !$0.isEmpty }))
        var moduleNamesByID: [String: String] = [:]

        // Fetch module names in chunks of 50 to respect URL length limits.
        let chunkSize = 50
        for start in stride(from: 0, to: moduleIDs.count, by: chunkSize) {
            let chunk = Array(moduleIDs[start..<min(start + chunkSize, moduleIDs.count)])
            if let modules = try? await apiClient.get(
                [ExtranetModule].self,
                path: "/api/gradebook/v1/module",
                queryItems: [URLQueryItem(name: "pids", value: chunk.joined(separator: ","))]
            ) {
                for module in modules {
                    moduleNamesByID[module.id] = module.name
                }
            }
        }

        return grades
            .map { grade in
                var enriched = grade
                if enriched.moduleName == nil || enriched.moduleName?.isEmpty == true {
                    enriched.moduleName = moduleNamesByID[grade.moduleID] ?? "Module \(grade.moduleID)"
                }
                return enriched
            }
            .sorted { ($0.createdAt ?? .distantPast) > ($1.createdAt ?? .distantPast) }
    }

    func fetchTodaysRecords() async throws -> [TimesheetRecord] {
        try await apiClient.get([TimesheetRecord].self, path: "/api/timesheet/v1/records/today")
    }

    func fetchCurrentMonthAndWeekRecords(personID: String, now: Date = Date()) async throws -> [TimesheetRecord] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2

        let startOfWeek = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        let startOfMonth = calendar.dateInterval(of: .month, for: now)?.start ?? now
        let windowStart = min(startOfWeek, startOfMonth)
        let windowEnd = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now

        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime]

        return try await apiClient.get(
            [TimesheetRecord].self,
            path: "/api/timesheet/v1/records",
            queryItems: [
                URLQueryItem(name: "personId", value: personID),
                URLQueryItem(name: "startTime", value: isoFormatter.string(from: windowStart)),
                URLQueryItem(name: "endTime", value: isoFormatter.string(from: windowEnd))
            ]
        )
    }

    func fetchMonthlyCompletions(personID: String) async throws -> [MonthlyCompletion] {
        let completions = try await apiClient.get(
            [MonthlyCompletion].self,
            path: "/api/timesheet/v1/completion",
            queryItems: [
                URLQueryItem(name: "userId", value: personID),
                URLQueryItem(name: "expand", value: "accounts"),
                URLQueryItem(name: "sort_by", value: "affectingDate"),
                URLQueryItem(name: "sort_order", value: "DESC"),
                URLQueryItem(name: "per_page", value: "200")
            ]
        )
        return completions.sorted { ($0.affectingDate ?? .distantPast) > ($1.affectingDate ?? .distantPast) }
    }

    func fetchCalculationBases(personID: String) async throws -> [CalculationBase] {
        let timesheets = try await apiClient.get(
            [ExtranetTimesheetInfo].self,
            path: "/api/timesheet/v1/timesheet",
            queryItems: [
                URLQueryItem(name: "personId", value: personID),
                URLQueryItem(name: "expand", value: "lastreleased,unreleased"),
                URLQueryItem(name: "per_page", value: "20")
            ]
        )

        guard let primaryID = timesheets.first?.id else { return [] }
        return try await apiClient.get(
            [CalculationBase].self,
            path: "/api/timesheet/v1/timesheet/\(primaryID)/calculationbase"
        )
    }

    func fetchNotifications() async throws -> [ExtranetNotification] {
        try await apiClient.get(
            [ExtranetNotification].self,
            path: "/api/person/v1/notification",
            queryItems: [
                URLQueryItem(name: "page", value: "1"),
                URLQueryItem(name: "per_page", value: "25")
            ]
        )
    }

    // MARK: - Domain Aggregation Helpers

    static func summarizeWorkingHours(from snapshot: ExtranetDashboardSnapshot, now: Date = Date()) -> WorkingHoursSummary {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2

        let todayMinutes = snapshot.todayRecords
            .compactMap { $0.durationMinutes(referenceNow: now) }
            .reduce(0, +)
        let hasOpenToday = snapshot.todayRecords.contains(where: \.isOpenInterval)

        let weekInterval = calendar.dateInterval(of: .weekOfYear, for: now)
        let monthInterval = calendar.dateInterval(of: .month, for: now)

        // Avoid double-counting today if periodRecords also includes today.
        let nonTodayPeriodRecords = snapshot.periodRecords.filter { record in
            guard let date = record.date else { return true }
            return !calendar.isDate(date, inSameDayAs: now)
        }

        let weekMinutesFromPeriod = nonTodayPeriodRecords
            .filter { record in
                guard let date = record.date, let weekInterval else { return false }
                return weekInterval.contains(date)
            }
            .compactMap { $0.durationMinutes(referenceNow: now) }
            .reduce(0, +)

        let monthMinutesFromPeriod = nonTodayPeriodRecords
            .filter { record in
                guard let date = record.date, let monthInterval else { return false }
                return monthInterval.contains(date)
            }
            .compactMap { $0.durationMinutes(referenceNow: now) }
            .reduce(0, +)

        let activeBase = snapshot.calculationBases.first(where: { $0.isActive(on: now) })
            ?? snapshot.calculationBases.first

        let latestCompletion = snapshot.monthlyCompletions
            .sorted { ($0.affectingDate ?? .distantPast) > ($1.affectingDate ?? .distantPast) }
            .first

        return WorkingHoursSummary(
            todayMinutes: todayMinutes,
            hasOpenIntervalToday: hasOpenToday,
            weekMinutes: weekMinutesFromPeriod + todayMinutes,
            monthMinutes: monthMinutesFromPeriod + todayMinutes,
            activeCalculationBase: activeBase,
            latestCompletion: latestCompletion
        )
    }

    // MARK: - Partial Error Capture

    private func captureResult<T: Sendable>(_ work: () async throws -> T) async -> (value: T?, error: Error?) {
        do {
            return (try await work(), nil)
        } catch {
            return (nil, error)
        }
    }

    private func isUnauthorized(_ error: Error) -> Bool {
        if case HTTPError.unauthorized = error { return true }
        return false
    }

    private func isForbidden(_ error: Error) -> Bool {
        if case HTTPError.forbidden = error { return true }
        return false
    }
}
