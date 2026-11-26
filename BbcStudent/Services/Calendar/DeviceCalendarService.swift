import EventKit
import Foundation

/// Reads native iOS calendars (including Outlook / Exchange accounts synced via iOS Settings)
/// using EventKit's iOS 17 full-access permission model and returns pure `Sendable` value types.
final class DeviceCalendarService: @unchecked Sendable {
    private let eventStore = EKEventStore()

    func authorizationStatus() -> EKAuthorizationStatus {
        EKEventStore.authorizationStatus(for: .event)
    }

    func requestFullAccess() async throws -> Bool {
        try await eventStore.requestFullAccessToEvents()
    }

    func availableCalendars() -> [DeviceCalendarSummary] {
        guard hasReadAccess(authorizationStatus()) else { return [] }

        return eventStore.calendars(for: .event)
            .map { cal in
                let source: EKSource? = cal.source
                let sourceTitle = source?.title ?? "iOS Calendar"
                let isOutlook = (source?.sourceType == .exchange)
                    || sourceTitle.localizedCaseInsensitiveContains("outlook")
                    || sourceTitle.localizedCaseInsensitiveContains("microsoft")
                    || sourceTitle.localizedCaseInsensitiveContains("office")
                    || sourceTitle.localizedCaseInsensitiveContains("exchange")
                return DeviceCalendarSummary(
                    id: cal.calendarIdentifier,
                    title: cal.title,
                    sourceTitle: sourceTitle,
                    colorHex: hexColor(from: cal.cgColor),
                    isOutlookSource: isOutlook
                )
            }
            .sorted { lhs, rhs in
                if lhs.isOutlookSource != rhs.isOutlookSource {
                    return lhs.isOutlookSource && !rhs.isOutlookSource
                }
                let srcCmp = lhs.sourceTitle.localizedCaseInsensitiveCompare(rhs.sourceTitle)
                if srcCmp != .orderedSame {
                    return srcCmp == .orderedAscending
                }
                return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
            }
    }

    func fetchEvents(
        calendarIDs: Set<String>,
        windowStart: Date = Calendar.current.date(byAdding: .day, value: -14, to: Date()) ?? Date(),
        windowEnd: Date = Calendar.current.date(byAdding: .day, value: 90, to: Date()) ?? Date()
    ) -> [DeviceCalendarEvent] {
        guard hasReadAccess(authorizationStatus()), !calendarIDs.isEmpty else { return [] }

        let allCalendars = eventStore.calendars(for: .event)
        let selectedCalendars = allCalendars.filter { calendarIDs.contains($0.calendarIdentifier) }
        guard !selectedCalendars.isEmpty else { return [] }

        let resolvedEnd = max(windowStart, windowEnd)
        let predicate = eventStore.predicateForEvents(
            withStart: windowStart,
            end: resolvedEnd,
            calendars: selectedCalendars
        )

        return eventStore.events(matching: predicate).map { event in
            let source: EKSource? = event.calendar.source
            let sourceTitle = source?.title ?? ""
            let isOutlook = (source?.sourceType == .exchange)
                || sourceTitle.localizedCaseInsensitiveContains("outlook")
                || sourceTitle.localizedCaseInsensitiveContains("microsoft")
                || sourceTitle.localizedCaseInsensitiveContains("office")
                || sourceTitle.localizedCaseInsensitiveContains("exchange")
            let rawTitle: String? = event.title
            let resolvedTitle = (rawTitle?.isEmpty == false ? rawTitle : nil) ?? "Event"
            let rawLocation: String? = event.location
            let resolvedLocation = rawLocation?.isEmpty == false ? rawLocation : nil
            let rawNotes: String? = event.notes
            let resolvedNotes = rawNotes?.isEmpty == false ? rawNotes : nil
            let rawEventID: String? = event.eventIdentifier
            let stableID = rawEventID ?? "\(event.calendar.calendarIdentifier)-\(Int(event.startDate.timeIntervalSince1970))-\(resolvedTitle)"

            return DeviceCalendarEvent(
                id: stableID,
                calendarID: event.calendar.calendarIdentifier,
                calendarTitle: event.calendar.title,
                title: resolvedTitle,
                location: resolvedLocation,
                notes: resolvedNotes,
                startDate: event.startDate,
                endDate: event.endDate,
                isAllDay: event.isAllDay,
                isOutlookSource: isOutlook,
                url: event.url?.absoluteString
            )
        }
    }

    private func hasReadAccess(_ status: EKAuthorizationStatus) -> Bool {
        status == .fullAccess
    }

    private func hexColor(from cgColor: CGColor?) -> String? {
        guard let cgColor, let components = cgColor.components else { return nil }
        let r: CGFloat
        let g: CGFloat
        let b: CGFloat
        if components.count >= 3 {
            r = components[0]
            g = components[1]
            b = components[2]
        } else if components.count >= 1 {
            r = components[0]
            g = components[0]
            b = components[0]
        } else {
            return nil
        }
        guard r.isFinite, g.isFinite, b.isFinite else { return nil }
        return String(
            format: "#%02X%02X%02X",
            Int((max(0, min(1, r)) * 255).rounded()),
            Int((max(0, min(1, g)) * 255).rounded()),
            Int((max(0, min(1, b)) * 255).rounded())
        )
    }
}
