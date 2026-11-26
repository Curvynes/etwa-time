import Foundation

/// Combines verified Moodle calendar events, Moodle assignment deadlines, Extranet recurring school days,
/// and optional `.ics` timetable lessons into a unified, source-tagged calendar list.
enum CalendarAggregator {
    static func buildUnifiedEvents(
        extranet: ExtranetDashboardSnapshot?,
        moodle: MoodleSnapshot?,
        icsEvents: [ICSEvent],
        includeExtranetSchoolDays: Bool,
        deviceEvents: [DeviceCalendarEvent] = [],
        outlookFeedEvents: [(feedName: String, isOutlook: Bool, events: [ICSEvent])] = [],
        manualExams: [ManualExamEntry] = [],
        tamEvents: [ICSEvent] = [],
        now: Date = Date()
    ) -> [UnifiedCalendarEvent] {
        var events: [UnifiedCalendarEvent] = []
        let calendar = Calendar(identifier: .gregorian)

        // Track Moodle calendar assignment instances & title+day pairs to avoid duplicating deadlines.
        var moodleCoveredAssignmentIDs: Set<Int> = []
        var moodleCoveredTitleDayKeys: Set<String> = []

        if let moodle {
            for item in moodle.calendarEvents {
                if item.moduleName == "assign", let instanceID = item.instanceID {
                    moodleCoveredAssignmentIDs.insert(instanceID)
                }
                let dayKey = titleDayKey(title: item.name, date: item.startDate, calendar: calendar)
                moodleCoveredTitleDayKeys.insert(dayKey)

                let category: CalendarEventCategory
                let normalizedTitle = item.name.lowercased()
                if item.moduleName == "assign" || item.eventType == "due" {
                    category = .deadline
                } else if item.moduleName == "quiz" || normalizedTitle.contains("prüfung") || normalizedTitle.contains("exam") || normalizedTitle.contains("test") {
                    category = .exam
                } else {
                    category = .event
                }

                events.append(
                    UnifiedCalendarEvent(
                        id: "moodle-cal-\(item.id)",
                        title: item.name,
                        subtitle: item.courseName,
                        location: item.location?.isEmpty == false ? item.location : nil,
                        startDate: item.startDate,
                        endDate: item.endDate,
                        isAllDay: false,
                        source: .moodle,
                        category: category,
                        courseID: item.courseID,
                        url: item.url
                    )
                )
            }

            for assignment in moodle.assignments {
                guard let dueDate = assignment.dueDate else { continue }
                let dayKey = titleDayKey(title: assignment.name, date: dueDate, calendar: calendar)
                if moodleCoveredAssignmentIDs.contains(assignment.id) || moodleCoveredTitleDayKeys.contains(dayKey) {
                    continue
                }

                events.append(
                    UnifiedCalendarEvent(
                        id: "moodle-assign-\(assignment.id)",
                        title: assignment.name,
                        subtitle: assignment.courseName,
                        location: nil,
                        startDate: dueDate,
                        endDate: dueDate,
                        isAllDay: false,
                        source: .moodle,
                        category: .deadline,
                        courseID: assignment.courseID,
                        url: assignment.webURL
                    )
                )
            }
        }

        for item in icsEvents {
            events.append(
                unifiedTimetableEvent(
                    from: item,
                    idPrefix: "ics",
                    source: .icsTimetable
                )
            )
        }

        for item in tamEvents {
            events.append(
                unifiedTimetableEvent(
                    from: item,
                    idPrefix: "tam",
                    source: .tamIntranet
                )
            )
        }

        if includeExtranetSchoolDays,
           let schoolDay = extranet?.profile?.schoolDay,
           !schoolDay.weekdays.isEmpty {
            let startAnchor = calendar.startOfDay(for: calendar.date(byAdding: .day, value: -14, to: now) ?? now)
            for offset in 0..<75 {
                guard let day = calendar.date(byAdding: .day, value: offset, to: startAnchor) else { continue }
                let weekday = calendar.component(.weekday, from: day)
                guard schoolDay.weekdays.contains(weekday) else { continue }
                if (tamEvents + icsEvents).contains(where: { calendar.isDate($0.startDate, inSameDayAs: day) }) { continue }

                let dayEnd = calendar.date(byAdding: .day, value: 1, to: day) ?? day
                let dayStamp = Int(day.timeIntervalSince1970)
                events.append(
                    UnifiedCalendarEvent(
                        id: "extranet-schoolday-\(dayStamp)",
                        title: schoolDay.displayLabel,
                        subtitle: "Recurring weekday from Extranet profile",
                        location: extranet?.profile?.bbcLocation,
                        startDate: day,
                        endDate: dayEnd,
                        isAllDay: true,
                        source: .extranet,
                        category: .schoolDay,
                        courseID: nil,
                        url: nil
                    )
                )
            }
        }

        for item in deviceEvents {
            let lowered = item.title.lowercased()
            let category: CalendarEventCategory = isExamTitle(lowered) ? .exam : .event
            let subtitle = [item.calendarTitle, item.notes]
                .compactMap { $0 }
                .filter { !$0.isEmpty }
                .joined(separator: " · ")

            events.append(
                UnifiedCalendarEvent(
                    id: "ek-\(item.calendarID)-\(item.id)-\(Int(item.startDate.timeIntervalSince1970))",
                    title: item.title,
                    subtitle: subtitle.isEmpty ? nil : subtitle,
                    location: item.location,
                    startDate: item.startDate,
                    endDate: max(item.startDate, item.endDate),
                    isAllDay: item.isAllDay,
                    source: item.isOutlookSource ? .outlook : .deviceCalendar,
                    category: category,
                    courseID: nil,
                    url: item.url
                )
            )
        }

        for feed in outlookFeedEvents {
            for item in feed.events {
                let lowered = item.title.lowercased()
                let category: CalendarEventCategory = isExamTitle(lowered) ? .exam : .event
                let subtitle = [feed.feedName, item.notes]
                    .compactMap { $0 }
                    .filter { !$0.isEmpty }
                    .joined(separator: " · ")

                events.append(
                    UnifiedCalendarEvent(
                        id: "feed-\(feed.feedName)-\(item.id)",
                        title: item.title,
                        subtitle: subtitle.isEmpty ? nil : subtitle,
                        location: item.location,
                        startDate: item.startDate,
                        endDate: item.endDate,
                        isAllDay: item.isAllDay,
                        source: feed.isOutlook ? .outlook : .icsTimetable,
                        category: category,
                        courseID: nil,
                        url: nil,
                        isCancelled: item.isCancelled
                    )
                )
            }
        }

        for exam in manualExams {
            let end = Calendar.current.date(byAdding: .hour, value: 1, to: exam.date) ?? exam.date
            events.append(
                UnifiedCalendarEvent(
                    id: "manual-exam-\(exam.id)",
                    title: exam.title,
                    subtitle: exam.subject,
                    location: exam.location,
                    startDate: exam.date,
                    endDate: end,
                    isAllDay: false,
                    source: .extranet,
                    category: .exam,
                    courseID: nil,
                    url: nil
                )
            )
        }

        let sorted = events.sorted { lhs, rhs in
            if lhs.startDate != rhs.startDate {
                return lhs.startDate < rhs.startDate
            }
            return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
        }

        // Legacy TAM imports may contain the same lesson twice with different IDs.
        var seenContent = Set<String>()
        let unique = sorted.filter { event in
            let title = event.title.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ").lowercased()
            let key = "\(event.source)|\(title)|\(event.startDate.timeIntervalSince1970)|\(event.endDate.timeIntervalSince1970)|\(event.location ?? "")|\(event.isCancelled)"
            return seenContent.insert(key).inserted
        }
        // Ensure unique IDs for SwiftUI ForEach while preserving original IDs for first occurrences.
        var seenIDCounts: [String: Int] = [:]
        return unique.map { event in
            let count = seenIDCounts[event.id, default: 0]
            seenIDCounts[event.id] = count + 1
            guard count > 0 else { return event }
            return UnifiedCalendarEvent(
                id: "\(event.id)#\(count)",
                title: event.title,
                subtitle: event.subtitle,
                location: event.location,
                startDate: event.startDate,
                endDate: event.endDate,
                isAllDay: event.isAllDay,
                source: event.source,
                category: event.category,
                courseID: event.courseID,
                url: event.url,
                isCancelled: event.isCancelled
            )
        }
    }

    private static func unifiedTimetableEvent(
        from item: ICSEvent,
        idPrefix: String,
        source: DataSourceKind
    ) -> UnifiedCalendarEvent {
        let lowered = item.title.lowercased()
        let category: CalendarEventCategory = (isExamTitle(lowered) || lowered.contains("lb")) ? .exam : .lesson
        return UnifiedCalendarEvent(
            id: "\(idPrefix)-\(item.id)",
            title: item.title,
            subtitle: item.notes,
            location: item.location,
            startDate: item.startDate,
            endDate: item.endDate,
            isAllDay: item.isAllDay,
            source: source,
            category: category,
            courseID: nil,
            url: nil,
            isCancelled: item.isCancelled
        )
    }

    private static func isExamTitle(_ loweredTitle: String) -> Bool {
        loweredTitle.contains("prüfung")
            || loweredTitle.contains("exam")
            || loweredTitle.contains("test")
            || loweredTitle.contains("klausur")
            || loweredTitle.contains("lb ")
            || loweredTitle.hasPrefix("lb")
    }

    private static func titleDayKey(title: String, date: Date, calendar: Calendar) -> String {
        let day = calendar.startOfDay(for: date)
        let normalizedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "\(Int(day.timeIntervalSince1970))::\(normalizedTitle)"
    }
}
