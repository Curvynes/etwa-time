import Foundation

enum CalendarWeekdayFocus: Equatable {
    case stundenplan
    case workCalendar
    case all
}

struct CalendarDaySection: Identifiable, Equatable {
    let dayStart: Date
    let events: [UnifiedCalendarEvent]

    var id: TimeInterval { dayStart.timeIntervalSince1970 }
}

@MainActor
struct CalendarViewModel {
    let store: AppStore

    private static var swissCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2 // Monday
        return cal
    }

    var isSmartSplitEnabled: Bool {
        store.preferences.smartWeekdayCalendarSplit
    }

    var schoolWeekdaysSet: Set<Int> {
        let configured = store.preferences.schoolWeekdays
        return configured.isEmpty ? [2, 3] : Set(configured)
    }

    var allEvents: [UnifiedCalendarEvent] {
        store.unifiedCalendarEvents
    }

    var quarterlyTimetables: [QuarterlyTimetable] {
        QuarterlyTimetable.build(from: allEvents, quarterStarts: store.preferences.timetableQuarterStarts).filter { $0.end > Date() }
    }

    var displayedEvents: [UnifiedCalendarEvent] {
        allEvents.filter { event in
            (!isSmartSplitEnabled || shouldIncludeEvent(event, on: event.startDate))
                && !Self.isWeekendTimetableEvent(event)
        }
    }

    static func isWeekendTimetableEvent(_ event: UnifiedCalendarEvent) -> Bool {
        let weekend = QuarterlyTimetable.calendar.isDateInWeekend(event.startDate)
        return weekend && [.tamIntranet, .icsTimetable].contains(event.source)
    }

    func weekdayFocus(for date: Date) -> CalendarWeekdayFocus {
        guard isSmartSplitEnabled else { return .all }
        let weekday = Self.swissCalendar.component(.weekday, from: date)
        if schoolWeekdaysSet.contains(weekday) {
            return .stundenplan
        }
        if [2, 3, 4, 5, 6].contains(weekday) {
            return .workCalendar
        }
        return .all
    }

    func focusTitle(for date: Date, l10n: L10n) -> String {
        switch weekdayFocus(for: date) {
        case .stundenplan:
            return l10n.stundenplanModeTitle
        case .workCalendar:
            return l10n.workCalendarModeTitle
        case .all:
            return l10n.allEventsModeTitle
        }
    }

    func shouldIncludeEvent(_ event: UnifiedCalendarEvent, on date: Date) -> Bool {
        switch weekdayFocus(for: date) {
        case .all:
            return true
        case .stundenplan:
            if event.category == .deadline || event.category == .exam {
                return true
            }
            switch event.source {
            case .tamIntranet, .icsTimetable, .extranet, .moodle, .webView:
                return true
            case .outlook, .deviceCalendar:
                return false
            }
        case .workCalendar:
            if event.category == .deadline || event.category == .exam {
                return true
            }
            switch event.source {
            case .outlook, .deviceCalendar, .moodle, .webView:
                return true
            case .tamIntranet, .icsTimetable, .extranet:
                return false
            }
        }
    }

    var agendaSections: [CalendarDaySection] {
        let cal = Self.swissCalendar
        let startCutoff = cal.startOfDay(for: cal.date(byAdding: .day, value: -1, to: Date()) ?? Date())
        let upcoming = displayedEvents.filter { event in
            event.endDate >= startCutoff && !(QuarterlyTimetable.isRegularSchoolLesson(event)
                && SchoolQuarterCalendar.interval(containing: event.startDate, starts: store.preferences.timetableQuarterStarts) != nil)
        }
        let grouped = Dictionary(grouping: upcoming) { cal.startOfDay(for: $0.startDate) }
        return grouped.keys.sorted().map { day in
            CalendarDaySection(dayStart: day, events: grouped[day] ?? [])
        }
    }

    func weekDays(containing anchorDate: Date) -> [Date] {
        let cal = Self.swissCalendar
        guard let weekInterval = cal.dateInterval(of: .weekOfYear, for: anchorDate) else { return [] }
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: weekInterval.start) }
    }

    func monthGridDays(containing monthAnchor: Date) -> [Date?] {
        let cal = Self.swissCalendar
        guard let monthInterval = cal.dateInterval(of: .month, for: monthAnchor),
              let daysRange = cal.range(of: .day, in: .month, for: monthAnchor) else {
            return []
        }

        let firstDay = monthInterval.start
        // Map Gregorian weekday (1=Sun..7=Sat) to Monday-first offset (0=Mon..6=Sun).
        let weekday = cal.component(.weekday, from: firstDay)
        let leadingEmpty = (weekday + 5) % 7

        var cells: [Date?] = Array(repeating: nil, count: leadingEmpty)
        for dayNumber in daysRange {
            if let date = cal.date(byAdding: .day, value: dayNumber - 1, to: firstDay) {
                cells.append(date)
            }
        }
        while cells.count % 7 != 0 {
            cells.append(nil)
        }
        return cells
    }

    func events(on day: Date) -> [UnifiedCalendarEvent] {
        let cal = Self.swissCalendar
        return displayedEvents.filter { cal.isDate($0.startDate, inSameDayAs: day) }
    }

    func hasEvents(on day: Date) -> Bool {
        let cal = Self.swissCalendar
        return displayedEvents.contains { cal.isDate($0.startDate, inSameDayAs: day) }
    }
}

struct QuarterlyTimetableDay: Identifiable, Equatable {
    let weekday: Int
    let lessons: [UnifiedCalendarEvent]
    var id: Int { weekday }
}

struct QuarterlyTimetable: Identifiable, Equatable {
    let start: Date
    let end: Date
    let days: [QuarterlyTimetableDay]
    var id: Date { start }

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Zurich")!
        calendar.firstWeekday = 2
        return calendar
    }

    static func isRegularSchoolLesson(_ event: UnifiedCalendarEvent) -> Bool {
        [.tamIntranet, .icsTimetable].contains(event.source)
            && event.category == .lesson && !event.isCancelled && !event.isAllDay
            && [2, 3].contains(calendar.component(.weekday, from: event.startDate))
    }

    static func build(from events: [UnifiedCalendarEvent], quarterStarts: [Date] = SchoolQuarterCalendar.defaultStarts) -> [QuarterlyTimetable] {
        let calendar = Self.calendar
        let regular = events.filter { isRegularSchoolLesson($0)
            && SchoolQuarterCalendar.interval(containing: $0.startDate, starts: quarterStarts) != nil }
        let grouped = Dictionary(grouping: regular) {
            SchoolQuarterCalendar.interval(containing: $0.startDate, starts: quarterStarts)!.start
        }
        return grouped.keys.sorted().compactMap { start in
            guard let interval = SchoolQuarterCalendar.interval(containing: start, starts: quarterStarts) else { return nil }
            let days = [2, 3].compactMap { weekday -> QuarterlyTimetableDay? in
                let lessons = (grouped[start] ?? []).filter { calendar.component(.weekday, from: $0.startDate) == weekday }
                guard !lessons.isEmpty else { return nil }
                // Pick the most common complete daily pattern, so holidays or a short week cannot truncate the timetable.
                let byDate = Dictionary(grouping: lessons) { calendar.startOfDay(for: $0.startDate) }
                let candidates = byDate.values.map { rows -> [UnifiedCalendarEvent] in
                    var seen = Set<String>()
                    return rows.sorted { $0.startDate < $1.startDate }.filter { seen.insert(lessonKey($0)).inserted }
                }
                let patterns = Dictionary(grouping: candidates) { $0.map(lessonKey).joined(separator: "|") }
                let best = patterns.values.sorted { lhs, rhs in
                    if lhs.count != rhs.count { return lhs.count > rhs.count }
                    if lhs[0].count != rhs[0].count { return lhs[0].count > rhs[0].count }
                    return (lhs[0].first?.startDate ?? .distantFuture) < (rhs[0].first?.startDate ?? .distantFuture)
                }.first?.sorted { ($0.first?.startDate ?? .distantFuture) < ($1.first?.startDate ?? .distantFuture) }.first ?? []
                return QuarterlyTimetableDay(weekday: weekday, lessons: best)
            }
            return QuarterlyTimetable(start: start, end: interval.end, days: days)
        }
    }

    private static func lessonKey(_ event: UnifiedCalendarEvent) -> String {
        let calendar = Self.calendar
        let start = calendar.dateComponents([.hour, .minute], from: event.startDate)
        let end = calendar.dateComponents([.hour, .minute], from: event.endDate)
        return "\(start.hour ?? 0):\(start.minute ?? 0)-\(end.hour ?? 0):\(end.minute ?? 0)|\(event.source)|\(event.title)|\(event.location ?? "")|\(event.subtitle ?? "")"
    }
}
