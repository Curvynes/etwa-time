import EventKit
import SwiftUI

/// Lets the student pick which synced Outlook, Exchange, iOS, Outlook ICS feed,
/// and Extranet calendars appear in the calendar.
struct CalendarSourcesSheet: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss

    private var l10n: L10n {
        L10n(store.preferences.language)
    }

    private var outlookCalendars: [DeviceCalendarSummary] {
        store.availableDeviceCalendars.filter(\.isOutlookSource)
    }

    private var otherCalendars: [DeviceCalendarSummary] {
        store.availableDeviceCalendars.filter { !$0.isOutlookSource }
    }

    var body: some View {
        NavigationStack {
            List {
                eventKitSection
                if !store.preferences.outlookCalendarFeeds.isEmpty {
                    outlookFeedsSection
                }
                extranetSection
                schoolQuarterSection
            }
            .scrollContentBackground(.hidden)
            .background(BBCTheme.Colors.canvas)
            .navigationTitle(l10n.calendarSourcesNav)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(l10n.done) { dismiss() }
                        .font(BBCTypography.controlLabel)
                }
            }
            .onAppear {
                store.refreshDeviceCalendars()
            }
        }
    }

    @ViewBuilder
    private var eventKitSection: some View {
        Section {
            if store.deviceCalendarAuthStatus == .fullAccess {
                if store.availableDeviceCalendars.isEmpty {
                    Text(l10n.noData)
                        .font(BBCTypography.body)
                        .foregroundStyle(BBCTheme.Colors.inkSecondary)
                } else {
                    if !outlookCalendars.isEmpty {
                        ForEach(outlookCalendars) { cal in
                            calendarToggleRow(cal)
                        }
                    }
                    if !otherCalendars.isEmpty {
                        ForEach(otherCalendars) { cal in
                            calendarToggleRow(cal)
                        }
                    }
                }

                Button {
                    store.refreshDeviceCalendars()
                } label: {
                    Label(l10n.refreshCalendarsLabel, systemImage: "arrow.clockwise")
                        .font(BBCTypography.bodyMedium)
                        .foregroundStyle(BBCTheme.Colors.brandPrimary)
                }
            } else {
                Text(l10n.outlookConnectInSettingsHint)
                    .font(BBCTypography.caption)
                    .foregroundStyle(BBCTheme.Colors.inkSecondary)
                    .padding(.vertical, 4)
            }
        } header: {
            Text(l10n.outlookDeviceSection)
        } footer: {
            if store.deviceCalendarAuthStatus == .fullAccess && !outlookCalendars.isEmpty && !otherCalendars.isEmpty {
                Text("\(l10n.outlookCalendarsGroup) & \(l10n.otherCalendarsGroup)")
            }
        }
    }

    private func calendarToggleRow(_ calendar: DeviceCalendarSummary) -> some View {
        let isSelected = store.preferences.selectedDeviceCalendarIDs.contains(calendar.id)
        return Button {
            store.toggleDeviceCalendar(id: calendar.id)
        } label: {
            HStack(spacing: BBCTheme.Spacing.sm) {
                Circle()
                    .fill(calendarDotColor(calendar))
                    .frame(width: 10, height: 10)

                VStack(alignment: .leading, spacing: 2) {
                    Text(calendar.title)
                        .font(BBCTypography.bodyMedium)
                        .foregroundStyle(BBCTheme.Colors.inkPrimary)

                    HStack(spacing: 6) {
                        Text(calendar.sourceTitle)
                            .font(BBCTypography.caption)
                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                        if calendar.isOutlookSource {
                            SourceBadge(label: "Outlook", color: BBCTheme.Colors.mysticBlue)
                        }
                    }
                }

                Spacer()

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18))
                    .foregroundStyle(isSelected ? BBCTheme.Colors.brandPrimary : BBCTheme.Colors.inkTertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var outlookFeedsSection: some View {
        Section {
            ForEach(store.preferences.outlookCalendarFeeds) { feed in
                Toggle(isOn: Binding(
                    get: { feed.isEnabled },
                    set: { newValue in
                        store.updatePreferences { prefs in
                            if let idx = prefs.outlookCalendarFeeds.firstIndex(where: { $0.id == feed.id }) {
                                prefs.outlookCalendarFeeds[idx].isEnabled = newValue
                            }
                        }
                        Task { await store.refreshOutlookFeeds() }
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(feed.name)
                            .font(BBCTypography.bodyMedium)
                            .foregroundStyle(BBCTheme.Colors.inkPrimary)
                        Text(feed.url)
                            .font(BBCTypography.caption)
                            .foregroundStyle(BBCTheme.Colors.inkTertiary)
                            .lineLimit(1)
                    }
                }
            }

            if let error = store.outlookSync.lastError {
                Text(error)
                    .font(BBCTypography.caption)
                    .foregroundStyle(BBCTheme.Colors.critical)
            }
        } header: {
            Text(l10n.outlookFeedsSection)
        }
    }

    private var extranetSection: some View {
        Section {
            Toggle(l10n.showSchoolDaysLabel, isOn: Binding(
                get: { store.preferences.showExtranetSchoolDays },
                set: { newValue in store.updatePreferences { $0.showExtranetSchoolDays = newValue } }
            ))
            .font(BBCTypography.bodyMedium)
        } header: {
            Text("BBCAG Extranet")
        }
    }

    private var schoolQuarterSection: some View {
        Section {
            ForEach(store.preferences.timetableQuarterStarts.indices, id: \.self) { index in
                DatePicker(store.preferences.language == .german ? "Beginn \(index + 1)" : "Start \(index + 1)", selection: Binding(
                    get: { store.preferences.timetableQuarterStarts[index] },
                    set: { date in store.updatePreferences { $0.timetableQuarterStarts[index] = date } }
                ), displayedComponents: .date)
            }
            Button(store.preferences.language == .german ? "Nächsten Quartalsbeginn hinzufügen" : "Add next quarter start") {
                store.updatePreferences { preferences in
                    let last = preferences.timetableQuarterStarts.max() ?? Date()
                    preferences.timetableQuarterStarts.append(Calendar.current.date(byAdding: .month, value: 3, to: last) ?? last)
                }
            }
        } header: {
            Text(store.preferences.language == .german ? "Schulquartale · Stundenplan" : "School quarters · timetable")
        } footer: {
            Text(store.preferences.language == .german
                 ? "Die Beginn-Daten bestimmen, wann der gemeinsame Montag-/Dienstag-Stundenplan wechselt. Passe sie an den Quartalsplan deiner Klasse an."
                 : "These start dates determine when the shared Monday/Tuesday timetable changes. Adjust them to your class quarter dates.")
        }
    }

    private func calendarDotColor(_ summary: DeviceCalendarSummary) -> Color {
        if let hex = summary.colorHex, hex.count == 7, hex.hasPrefix("#"),
           let rgb = UInt32(hex.dropFirst(), radix: 16) {
            let r = Double((rgb >> 16) & 0xFF) / 255.0
            let g = Double((rgb >> 8) & 0xFF) / 255.0
            let b = Double(rgb & 0xFF) / 255.0
            return Color(red: r, green: g, blue: b)
        }
        return summary.isOutlookSource ? BBCTheme.Colors.mysticBlue : BBCTheme.Colors.interiorGreen
    }
}
