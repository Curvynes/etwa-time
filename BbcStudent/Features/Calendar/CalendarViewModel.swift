import Foundation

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

    var allEvents: [UnifiedCalendarEvent] {
        store.unifiedCalendarEvents
    }

    var agendaSections: [CalendarDaySection] {
        let cal = Self.swissCalendar
        let startCutoff = cal.startOfDay(for: cal.date(byAdding: .day, value: -1, to: Date()) ?? Date())
        let upcoming = allEvents.filter { $0.endDate >= startCutoff }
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
        return allEvents.filter { cal.isDate($0.startDate, inSameDayAs: day) }
    }

    func hasEvents(on day: Date) -> Bool {
        let cal = Self.swissCalendar
        return allEvents.contains { cal.isDate($0.startDate, inSameDayAs: day) }
    }
}
