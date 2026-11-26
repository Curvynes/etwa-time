import Foundation

// MARK: - Moodle WS Envelope DTOs

private struct AssignmentsResponseDTO: Decodable {
    struct CourseAssignmentsDTO: Decodable {
        let id: Int?
        let shortname: String?
        let fullname: String?
        let assignments: [MoodleAssignment]?
    }
    let courses: [CourseAssignmentsDTO]?
}

private struct DiscussionsResponseDTO: Decodable {
    struct DiscussionDTO: Decodable {
        let id: Int
        let discussion: Int?
        let name: String
        let message: String?
        let userfullname: String?
        let created: TimeInterval?
        let timemodified: TimeInterval?
    }
    let discussions: [DiscussionDTO]?
}

private struct CalendarViewResponseDTO: Decodable {
    struct EventDTO: Decodable {
        struct CourseSummaryDTO: Decodable {
            let id: Int?
            let fullname: String?
            let shortname: String?
        }
        let id: Int
        let name: String
        let description: String?
        let location: String?
        let timestart: TimeInterval
        let timeduration: Int?
        let eventtype: String?
        let modulename: String?
        let instance: Int?
        let url: String?
        let course: CourseSummaryDTO?
    }

    struct DayDTO: Decodable {
        let events: [EventDTO]?
    }

    struct WeekDTO: Decodable {
        let days: [DayDTO]?
    }

    let events: [EventDTO]?
    let weeks: [WeekDTO]?
}

private struct CourseGradesResponseDTO: Decodable {
    let grades: [MoodleCourseGrade]?
}

/// High-level Moodle Web Services data provider for enrolled courses, materials, assignments,
/// news forum announcements, calendar views, and optional course grades.
final class MoodleService: Sendable {
    private let apiClient: MoodleAPIClient
    private let authService: MoodleAuthService

    init(apiClient: MoodleAPIClient, authService: MoodleAuthService) {
        self.apiClient = apiClient
        self.authService = authService
    }

    func fetchSnapshot(existingContents: [Int: [MoodleCourseSection]] = [:]) async throws -> MoodleSnapshot {
        let siteInfo = try await apiClient.call(MoodleSiteInfo.self, function: "core_webservice_get_site_info")

        // Enrich Keychain session metadata with verified site info.
        if let existing = authService.currentSession() {
            let updated = MoodleSession(
                token: existing.token,
                privateToken: existing.privateToken,
                userID: siteInfo.userID,
                username: siteInfo.username,
                fullName: siteInfo.fullName,
                siteName: siteInfo.siteName
            )
            authService.saveSession(updated)
        }

        let courses = try await apiClient.call(
            [MoodleCourse].self,
            function: "core_enrol_get_users_courses",
            arguments: [("userid", String(siteInfo.userID))]
        )

        let courseNameMap = Dictionary(
            courses.map { ($0.id, $0.fullName) },
            uniquingKeysWith: { first, _ in first }
        )
        let courseIDs = courses.map(\.id)
        var warnings: [String] = []

        async let assignmentsTask = capture { try await self.fetchAssignments(courseIDs: courseIDs, courseNameMap: courseNameMap) }
        async let announcementsTask = capture { try await self.fetchAnnouncements(courseIDs: courseIDs, courseNameMap: courseNameMap) }
        async let calendarTask = capture { try await self.fetchCalendarEvents(courseNameMap: courseNameMap) }
        async let gradesTask = capture { try await self.fetchCourseGrades(userID: siteInfo.userID, courseNameMap: courseNameMap) }

        let (assignmentsRes, announcementsRes, calendarRes, gradesRes) = await (
            assignmentsTask,
            announcementsTask,
            calendarTask,
            gradesTask
        )

        let subErrors: [Error?] = [assignmentsRes.error, announcementsRes.error, calendarRes.error, gradesRes.error]
        if Task.isCancelled {
            throw HTTPError.cancelled
        }
        if let cancelError = subErrors.compactMap({ $0 }).first(where: { isCancellation($0) }) {
            throw cancelError
        }
        if subErrors.compactMap({ $0 }).contains(where: { isUnauthorized($0) }) {
            throw HTTPError.unauthorized
        }

        let assignments = assignmentsRes.value ?? []
        if let err = assignmentsRes.error, !isForbidden(err) {
            warnings.append("Assignments: \(err.localizedDescription)")
        }

        let announcements = announcementsRes.value ?? []
        if let err = announcementsRes.error, !isForbidden(err) {
            warnings.append("Announcements: \(err.localizedDescription)")
        }

        let calendarEvents = calendarRes.value ?? []
        if let err = calendarRes.error, !isForbidden(err) {
            warnings.append("Calendar: \(err.localizedDescription)")
        }

        let courseGrades = gradesRes.value ?? []
        if let err = gradesRes.error, !isForbidden(err) {
            warnings.append("Moodle grades: \(err.localizedDescription)")
        }

        return MoodleSnapshot(
            siteInfo: siteInfo,
            courses: courses.sorted { lhs, rhs in
                if (lhs.isFavourite ?? false) != (rhs.isFavourite ?? false) {
                    return lhs.isFavourite == true
                }
                return lhs.fullName.localizedCaseInsensitiveCompare(rhs.fullName) == .orderedAscending
            },
            assignments: assignments,
            announcements: announcements,
            calendarEvents: calendarEvents,
            courseGrades: courseGrades,
            courseContentsByID: existingContents,
            partialWarnings: warnings
        )
    }

    func fetchCourseContents(courseID: Int) async throws -> [MoodleCourseSection] {
        try await apiClient.call(
            [MoodleCourseSection].self,
            function: "core_course_get_contents",
            arguments: [("courseid", String(courseID))]
        )
    }

    func downloadResource(_ content: MoodleModuleContent) async throws -> URL {
        guard let fileURL = content.fileURL else {
            throw HTTPError.invalidURL
        }
        return try await apiClient.downloadFile(
            from: fileURL,
            suggestedFilename: content.fileName ?? "resource"
        )
    }

    // MARK: - Sub-fetches

    private func fetchAssignments(courseIDs: [Int], courseNameMap: [Int: String]) async throws -> [MoodleAssignment] {
        guard !courseIDs.isEmpty else { return [] }
        let args = courseIDs.enumerated().map { ("courseids[\($0.offset)]", String($0.element)) }
        let dto = try await apiClient.call(AssignmentsResponseDTO.self, function: "mod_assign_get_assignments", arguments: args)

        var list: [MoodleAssignment] = []
        for courseBlock in dto.courses ?? [] {
            for var assignment in courseBlock.assignments ?? [] {
                assignment.courseName = courseBlock.fullname ?? courseNameMap[assignment.courseID]
                list.append(assignment)
            }
        }
        return list.sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
    }

    private enum ForumBatchResult: Sendable {
        case items([MoodleAnnouncement])
        case unauthorized
        case cancelled
    }

    private func fetchAnnouncements(courseIDs: [Int], courseNameMap: [Int: String]) async throws -> [MoodleAnnouncement] {
        guard !courseIDs.isEmpty else { return [] }
        let args = courseIDs.enumerated().map { ("courseids[\($0.offset)]", String($0.element)) }
        let forums = try await apiClient.call([MoodleForum].self, function: "mod_forum_get_forums_by_courses", arguments: args)

        let newsForums = forums.filter { $0.type == "news" }
        var announcements: [MoodleAnnouncement] = []
        var sawUnauthorized = false
        var sawCancelled = false

        await withTaskGroup(of: ForumBatchResult.self) { group in
            for forum in newsForums {
                group.addTask {
                    do {
                        let dto = try await self.apiClient.call(
                            DiscussionsResponseDTO.self,
                            function: "mod_forum_get_forum_discussions",
                            arguments: [
                                ("forumid", String(forum.id)),
                                ("sortorder", "1"),
                                ("page", "0"),
                                ("perpage", "8")
                            ]
                        )

                        let mapped = (dto.discussions ?? []).map { discussion in
                            let timestamp = discussion.timemodified ?? discussion.created
                            return MoodleAnnouncement(
                                id: discussion.discussion ?? discussion.id,
                                courseID: forum.courseID,
                                courseName: courseNameMap[forum.courseID],
                                subject: discussion.name,
                                message: discussion.message ?? "",
                                authorName: discussion.userfullname,
                                createdAt: timestamp.map { Date(timeIntervalSince1970: $0) }
                            )
                        }
                        return .items(mapped)
                    } catch HTTPError.unauthorized {
                        return .unauthorized
                    } catch is CancellationError {
                        return .cancelled
                    } catch HTTPError.cancelled {
                        return .cancelled
                    } catch let urlError as URLError where urlError.code == .cancelled {
                        return .cancelled
                    } catch {
                        return .items([])
                    }
                }
            }

            for await batch in group {
                switch batch {
                case .items(let items):
                    announcements.append(contentsOf: items)
                case .unauthorized:
                    sawUnauthorized = true
                case .cancelled:
                    sawCancelled = true
                }
            }
        }

        if sawUnauthorized {
            throw HTTPError.unauthorized
        }
        if sawCancelled || Task.isCancelled {
            throw HTTPError.cancelled
        }

        return announcements.sorted { ($0.createdAt ?? .distantPast) > ($1.createdAt ?? .distantPast) }
    }

    func fetchCalendarEvents(courseNameMap: [Int: String] = [:], now: Date = Date()) async throws -> [MoodleCalendarEvent] {
        var collectedByID: [Int: MoodleCalendarEvent] = [:]

        // 1. Upcoming view (captures imminent deadlines & course events across months).
        do {
            let upcoming = try await apiClient.call(
                CalendarViewResponseDTO.self,
                function: "core_calendar_get_calendar_upcoming_view"
            )
            for dto in upcoming.events ?? [] {
                let mapped = mapCalendarEvent(dto, courseNameMap: courseNameMap)
                collectedByID[mapped.id] = mapped
            }
        } catch HTTPError.unauthorized {
            throw HTTPError.unauthorized
        } catch let error where isCancellation(error) {
            throw error
        } catch {
            // Preserve partial resilience for non-auth errors on optional calendar views.
        }

        // 2. Monthly view covering previous, current, and next month.
        let calendar = Calendar(identifier: .gregorian)
        let offsets = [-1, 0, 1]
        for offset in offsets {
            if Task.isCancelled { throw HTTPError.cancelled }
            guard let targetDate = calendar.date(byAdding: .month, value: offset, to: now) else { continue }
            let year = calendar.component(.year, from: targetDate)
            let month = calendar.component(.month, from: targetDate)

            do {
                let monthly = try await apiClient.call(
                    CalendarViewResponseDTO.self,
                    function: "core_calendar_get_calendar_monthly_view",
                    arguments: [("year", String(year)), ("month", String(month))]
                )
                for week in monthly.weeks ?? [] {
                    for day in week.days ?? [] {
                        for dto in day.events ?? [] {
                            let mapped = mapCalendarEvent(dto, courseNameMap: courseNameMap)
                            collectedByID[mapped.id] = mapped
                        }
                    }
                }
            } catch HTTPError.unauthorized {
                throw HTTPError.unauthorized
            } catch let error where isCancellation(error) {
                throw error
            } catch {
                // Preserve partial resilience for non-auth errors on individual monthly requests.
            }
        }

        return collectedByID.values.sorted { $0.startDate < $1.startDate }
    }

    private func fetchCourseGrades(userID: Int, courseNameMap: [Int: String]) async throws -> [MoodleCourseGrade] {
        let dto = try await apiClient.call(
            CourseGradesResponseDTO.self,
            function: "gradereport_overview_get_course_grades",
            arguments: [("userid", String(userID))]
        )

        return (dto.grades ?? []).map { grade in
            MoodleCourseGrade(
                courseID: grade.courseID,
                courseName: grade.courseName ?? courseNameMap[grade.courseID],
                grade: grade.grade,
                rawGrade: grade.rawGrade,
                rank: grade.rank
            )
        }
    }

    private func mapCalendarEvent(_ dto: CalendarViewResponseDTO.EventDTO, courseNameMap: [Int: String]) -> MoodleCalendarEvent {
        let courseID = dto.course?.id
        let resolvedCourseName = dto.course?.fullname ?? courseID.flatMap { courseNameMap[$0] }
        return MoodleCalendarEvent(
            id: dto.id,
            name: dto.name,
            description: dto.description,
            location: dto.location,
            startDate: Date(timeIntervalSince1970: dto.timestart),
            durationSeconds: dto.timeduration ?? 0,
            eventType: dto.eventtype,
            moduleName: dto.modulename,
            instanceID: dto.instance,
            courseID: courseID,
            courseName: resolvedCourseName,
            url: dto.url
        )
    }

    private func capture<T: Sendable>(_ work: () async throws -> T) async -> (value: T?, error: Error?) {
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

    private func isCancellation(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        if case HTTPError.cancelled = error { return true }
        if let urlError = error as? URLError, urlError.code == .cancelled { return true }
        return false
    }
}
