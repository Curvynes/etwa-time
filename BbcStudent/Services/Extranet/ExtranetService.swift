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
        async let gradesTask = captureResult { try await self.fetchGradesWithModules(personID: personID, knownGradeBooks: []) }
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

        let allErrors: [Error?] = [
            profileResult.error,
            gradeBooksResult.error,
            gradesResult.error,
            todayRecordsResult.error,
            periodRecordsResult.error,
            completionsResult.error,
            calcBasesResult.error,
            notificationsResult.error
        ]
        if Task.isCancelled {
            throw HTTPError.cancelled
        }
        if let cancelError = firstCancellationError(in: allErrors) {
            throw cancelError
        }
        // If any endpoint failed with expired/missing auth, propagate session expiration immediately.
        if let authError = firstAuthError(in: allErrors) {
            throw authError
        }

        let profile = profileResult.value
        if let err = profileResult.error { warnings.append("Profile: \(err.localizedDescription)") }

        let gradeBooks = gradeBooksResult.value ?? []
        if let err = gradeBooksResult.error, !isForbidden(err) {
            warnings.append("GradeBooks: \(err.localizedDescription)")
        }

        let grades = Self.enrichGrades(gradesResult.value ?? [], with: gradeBooks)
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

    /// Fetches only grade and/or approval alert endpoints for background refresh, merging into any cached snapshot.
    func fetchBackgroundAlertSnapshot(
        includeGrades: Bool,
        includeApprovals: Bool,
        mergingWith existing: ExtranetDashboardSnapshot?
    ) async throws -> ExtranetDashboardSnapshot {
        guard includeGrades || includeApprovals else {
            return existing ?? ExtranetDashboardSnapshot(
                profile: nil,
                grades: [],
                gradeBooks: [],
                todayRecords: [],
                periodRecords: [],
                monthlyCompletions: [],
                calculationBases: [],
                notifications: [],
                partialWarnings: []
            )
        }

        _ = try await authService.validAccessToken()
        guard let personID = await authService.currentToken()?.personID, !personID.isEmpty else {
            throw HTTPError.decodingFailed("Missing 'extra_person' claim in Extranet access token.")
        }

        async let gradeBooksTask = captureOptionalResult(enabled: includeGrades) {
            try await self.fetchGradeBooks(personID: personID)
        }
        async let gradesTask = captureOptionalResult(enabled: includeGrades) {
            try await self.fetchGradesWithModules(personID: personID, knownGradeBooks: [])
        }
        async let completionsTask = captureOptionalResult(enabled: includeApprovals) {
            try await self.fetchMonthlyCompletions(personID: personID)
        }
        async let notificationsTask = captureOptionalResult(enabled: includeApprovals) {
            try await self.fetchNotifications()
        }

        let (
            gradeBooksResult,
            gradesResult,
            completionsResult,
            notificationsResult
        ) = await (
            gradeBooksTask,
            gradesTask,
            completionsTask,
            notificationsTask
        )

        let attemptedErrors: [Error?] = [
            gradeBooksResult?.error,
            gradesResult?.error,
            completionsResult?.error,
            notificationsResult?.error
        ]
        if Task.isCancelled {
            throw HTTPError.cancelled
        }
        if let cancelError = firstCancellationError(in: attemptedErrors) {
            throw cancelError
        }
        if let authError = firstAuthError(in: attemptedErrors) {
            throw authError
        }

        let noAttemptSucceeded = gradeBooksResult?.value == nil
            && gradesResult?.value == nil
            && completionsResult?.value == nil
            && notificationsResult?.value == nil
        if noAttemptSucceeded,
           let firstFailure = [
               gradesResult?.error,
               completionsResult?.error,
               notificationsResult?.error,
               gradeBooksResult?.error
           ].compactMap({ $0 }).first(where: { !isForbidden($0) }) {
            throw firstFailure
        }

        var warnings: [String] = []

        let gradeBooks: [ExtranetGradeBook]
        let grades: [ExtranetGrade]
        if includeGrades {
            gradeBooks = resolveSection(
                result: gradeBooksResult,
                fallback: existing?.gradeBooks ?? [],
                label: "GradeBooks",
                warnings: &warnings
            )
            let fetchedGrades: [ExtranetGrade]? = resolveSection(
                result: gradesResult,
                fallback: nil,
                label: "Grades",
                warnings: &warnings
            )
            grades = fetchedGrades.map { Self.enrichGrades($0, with: gradeBooks) }
                ?? (existing?.grades ?? [])
        } else {
            gradeBooks = existing?.gradeBooks ?? []
            grades = existing?.grades ?? []
        }

        let completions: [MonthlyCompletion]
        let notifications: [ExtranetNotification]
        if includeApprovals {
            completions = resolveSection(
                result: completionsResult,
                fallback: existing?.monthlyCompletions ?? [],
                label: "Monthly completions",
                warnings: &warnings
            )
            notifications = resolveSection(
                result: notificationsResult,
                fallback: existing?.notifications ?? [],
                label: "Notifications",
                warnings: &warnings
            )
        } else {
            completions = existing?.monthlyCompletions ?? []
            notifications = existing?.notifications ?? []
        }

        return ExtranetDashboardSnapshot(
            profile: existing?.profile,
            grades: grades,
            gradeBooks: gradeBooks,
            todayRecords: existing?.todayRecords ?? [],
            periodRecords: existing?.periodRecords ?? [],
            monthlyCompletions: completions,
            calculationBases: existing?.calculationBases ?? [],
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
        try await fetchGradesWithModules(personID: personID, knownGradeBooks: nil)
    }

    private func fetchGradesWithModules(
        personID: String,
        knownGradeBooks: [ExtranetGradeBook]?
    ) async throws -> [ExtranetGrade] {
        let grades = try await apiClient.get(
            [ExtranetGrade].self,
            path: "/api/gradebook/v1/grade",
            queryItems: [
                URLQueryItem(name: "personId", value: personID),
                URLQueryItem(name: "per_page", value: "200")
            ]
        )

        let moduleIDs = Array(Set(grades.map(\.moduleID).filter { !$0.isEmpty }))
        var moduleNamesByID: [String: String] = [:]

        // Fetch module names in chunks of 50 to respect URL length limits.
        let chunkSize = 50
        for start in stride(from: 0, to: moduleIDs.count, by: chunkSize) {
            try Task.checkCancellation()
            let chunk = Array(moduleIDs[start..<min(start + chunkSize, moduleIDs.count)])
            if let modules = try? await apiClient.get(
                [ExtranetModule].self,
                path: "/api/gradebook/v1/module",
                queryItems: [URLQueryItem(name: "pids", value: chunk.joined(separator: ","))]
            ) {
                for module in modules {
                    let code = module.code?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    moduleNamesByID[module.id] = code.isEmpty || module.name.contains(code) ? module.name : "Modul \(code): \(module.name)"
                }
            }
        }

        var resolvedGradeBooks = knownGradeBooks
        let needsInstitutionLookup = grades.contains { grade in
            let existingInst = grade.institutionName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return existingInst.isEmpty && !(grade.gradeBookID ?? "").isEmpty
        }
        if resolvedGradeBooks == nil && needsInstitutionLookup {
            resolvedGradeBooks = try? await fetchGradeBooks(personID: personID)
        }

        let moduleEnriched = grades.map { grade in
            var enriched = grade
            if enriched.moduleName == nil || enriched.moduleName?.isEmpty == true {
                enriched.moduleName = moduleNamesByID[grade.moduleID] ?? "Module \(grade.moduleID)"
            }
            return enriched
        }

        return Self.enrichGrades(moduleEnriched, with: resolvedGradeBooks ?? [])
            .sorted { ($0.createdAt ?? .distantPast) > ($1.createdAt ?? .distantPast) }
    }

    static func enrichGrades(_ grades: [ExtranetGrade], with gradeBooks: [ExtranetGradeBook]) -> [ExtranetGrade] {
        let bookNamesByID = Dictionary(
            gradeBooks.compactMap { book -> (String, String)? in
                guard let name = book.name?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !name.isEmpty else {
                    return nil
                }
                return (book.id, name)
            },
            uniquingKeysWith: { first, _ in first }
        )

        return grades.map { grade in
            var enriched = grade
            if let book = gradeBooks.first(where: { $0.id == grade.gradeBookID }), let number = book.semester {
                enriched.semester = ExtranetGrade.semesterLabel(String(number)) ?? enriched.semester
            }
            enriched.semester = ExtranetGrade.semesterLabel(enriched.semester)
            let existingInst = enriched.institutionName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if existingInst.isEmpty,
               let gradeBookID = enriched.gradeBookID,
               let bookName = bookNamesByID[gradeBookID] {
                enriched.institutionName = bookName
            }
            return enriched
        }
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

        var records: [TimesheetRecord] = []
        var seen = Set<String>()
        var page = 1
        while true {
            try Task.checkCancellation()
            let batch = try await apiClient.get(
                [TimesheetRecord].self,
                path: "/api/timesheet/v1/records",
                queryItems: [
                    URLQueryItem(name: "personId", value: personID),
                    URLQueryItem(name: "startTime", value: isoFormatter.string(from: windowStart)),
                    URLQueryItem(name: "endTime", value: isoFormatter.string(from: windowEnd)),
                    URLQueryItem(name: "per_page", value: "200"),
                    URLQueryItem(name: "page", value: String(page))
                ]
            )
            let unique = batch.filter { seen.insert($0.id).inserted }
            // Also stop if a server ignores the page parameter and repeats a page.
            guard !unique.isEmpty else { break }
            records += unique
            page += 1
        }
        return records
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
        calendar.timeZone = TimeZone(identifier: "Europe/Zurich")!

        func recordedMinutes(_ record: TimesheetRecord) -> Int? {
            let base = snapshot.calculationBases.first { $0.isActive(on: record.date ?? now) }
            return record.durationMinutes(referenceNow: now,
                dailyTargetMinutes: base?.dailyTargetMinutes ?? WorkingHoursSummary.defaultDailyTargetMinutes)
        }
        // The /today endpoint contains punches, while day-based school credits can appear only in /records.
        var todayIDs = Set(snapshot.todayRecords.map(\.id))
        let todayRecords = snapshot.todayRecords + snapshot.periodRecords.filter { record in
            guard let date = record.date, calendar.isDate(date, inSameDayAs: now) else { return false }
            return todayIDs.insert(record.id).inserted
        }
        let todayMinutes = todayRecords
            .compactMap(recordedMinutes)
            .reduce(0, +)
        let hasOpenToday = todayRecords.contains(where: \.isOpenInterval)

        let weekInterval = calendar.dateInterval(of: .weekOfYear, for: now)
        let monthInterval = calendar.dateInterval(of: .month, for: now)

        // Avoid double-counting today if periodRecords also includes today.
        let nonTodayPeriodRecords = snapshot.periodRecords.filter { record in
            guard let date = record.date else { return true }
            return date <= now && !calendar.isDate(date, inSameDayAs: now)
        }

        let weekMinutesFromPeriod = nonTodayPeriodRecords
            .filter { record in
                guard let date = record.date, let weekInterval else { return false }
                return weekInterval.contains(date)
            }
            .compactMap(recordedMinutes)
            .reduce(0, +)

        let monthMinutesFromPeriod = nonTodayPeriodRecords
            .filter { record in
                guard let date = record.date, let monthInterval else { return false }
                return monthInterval.contains(date)
            }
            .compactMap(recordedMinutes)
            .reduce(0, +)

        let activeBase = snapshot.calculationBases.first(where: { $0.isActive(on: now) })
            ?? snapshot.calculationBases.first

        let latestCompletion = visibleMonthlyCompletions(snapshot.monthlyCompletions, now: now)
            .sorted { ($0.affectingDate ?? .distantPast) > ($1.affectingDate ?? .distantPast) }
            .first

        var throughTodayBalance: Double?
        if let monthInterval, let latestCompletion,
           latestCompletion.state == .open,
           let completionDate = latestCompletion.affectingDate,
           monthInterval.contains(completionDate) {
            let previous = visibleMonthlyCompletions(snapshot.monthlyCompletions, now: now)
                .first { ($0.affectingDate ?? .distantFuture) < monthInterval.start }
            let openingBalance = previous?.workTimeAccount?.computedSeconds ?? 0
            var targetMinutes = 0
            var day = monthInterval.start
            let today = calendar.startOfDay(for: now)
            while day <= today {
                if (2...6).contains(calendar.component(.weekday, from: day)) {
                    let base = snapshot.calculationBases.first { $0.isActive(on: day) }
                    targetMinutes += base?.dailyTargetMinutes ?? WorkingHoursSummary.defaultDailyTargetMinutes
                }
                guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                day = next
            }
            throughTodayBalance = openingBalance + Double(monthMinutesFromPeriod + todayMinutes - targetMinutes) * 60
        }

        return WorkingHoursSummary(
            todayMinutes: todayMinutes,
            hasOpenIntervalToday: hasOpenToday,
            weekMinutes: weekMinutesFromPeriod + todayMinutes,
            monthMinutes: monthMinutesFromPeriod + todayMinutes,
            activeCalculationBase: activeBase,
            latestCompletion: latestCompletion,
            currentMonthFlextimeSeconds: throughTodayBalance
        )
    }

    static func visibleMonthlyCompletions(_ completions: [MonthlyCompletion], now: Date = Date()) -> [MonthlyCompletion] {
        let calendar = Calendar(identifier: .gregorian)
        guard let end = calendar.dateInterval(of: .month, for: now)?.end else { return [] }
        return completions.filter { $0.affectingDate.map { $0 < end } ?? false }
            .sorted { ($0.affectingDate ?? .distantPast) > ($1.affectingDate ?? .distantPast) }
    }

    // MARK: - Partial Error Capture

    private func resolveSection<T>(
        result: (value: T?, error: Error?)?,
        fallback: T,
        label: String,
        warnings: inout [String]
    ) -> T {
        if let err = result?.error, !isForbidden(err) {
            warnings.append("\(label): \(err.localizedDescription)")
        }
        return result?.value ?? fallback
    }

    private func captureOptionalResult<T: Sendable>(
        enabled: Bool,
        _ work: () async throws -> T
    ) async -> (value: T?, error: Error?)? {
        guard enabled else { return nil }
        return await captureResult(work)
    }

    private func captureResult<T: Sendable>(_ work: () async throws -> T) async -> (value: T?, error: Error?) {
        do {
            return (try await work(), nil)
        } catch {
            return (nil, error)
        }
    }

    private func firstAuthError(in errors: [Error?]) -> Error? {
        for error in errors.compactMap({ $0 }) {
            if case HTTPError.unauthorized = error { return error }
            if case ExtranetAuthError.missingRefreshToken = error { return error }
        }
        return nil
    }

    private func firstCancellationError(in errors: [Error?]) -> Error? {
        for error in errors.compactMap({ $0 }) {
            if error is CancellationError { return error }
            if case HTTPError.cancelled = error { return error }
            if let urlError = error as? URLError, urlError.code == .cancelled { return urlError }
        }
        return nil
    }

    private func isForbidden(_ error: Error) -> Bool {
        if case HTTPError.forbidden = error { return true }
        return false
    }
}
