import EventKit
import SwiftUI
import UIKit

/// Lets the student connect iOS/Outlook accounts via EventKit, choose which calendars to include,
/// and optionally add published Outlook `.ics` subscription feeds.
struct CalendarSourcesSheet: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var newFeedName = ""
    @State private var newFeedURL = ""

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
                outlookFeedsSection
                extranetSection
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
            switch store.deviceCalendarAuthStatus {
            case .fullAccess:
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

            case .denied, .restricted:
                VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
                    Text(l10n.calendarAccessDenied)
                        .font(BBCTypography.caption)
                        .foregroundStyle(BBCTheme.Colors.warning)

                    Button(l10n.open) {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                    .font(BBCTypography.captionBold)
                    .foregroundStyle(BBCTheme.Colors.brandPrimary)
                }
                .padding(.vertical, 4)

            default:
                VStack(alignment: .leading, spacing: BBCTheme.Spacing.sm) {
                    Text(l10n.outlookConnectPrompt)
                        .font(BBCTypography.caption)
                        .foregroundStyle(BBCTheme.Colors.inkSecondary)

                    Button {
                        Task { await store.requestDeviceCalendarAccess() }
                    } label: {
                        Text(l10n.connectOutlookCalendars)
                    }
                    .buttonStyle(BBCPrimaryButtonStyle())
                }
                .padding(.vertical, 4)
            }
        } header: {
            Text(l10n.outlookDeviceSection)
        } footer: {
            if !outlookCalendars.isEmpty && !otherCalendars.isEmpty {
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
                HStack(spacing: BBCTheme.Spacing.sm) {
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

                    Button(role: .destructive) {
                        store.updatePreferences { prefs in
                            prefs.outlookCalendarFeeds.removeAll { $0.id == feed.id }
                        }
                        Task { await store.refreshOutlookFeeds() }
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 13))
                            .foregroundStyle(BBCTheme.Colors.critical)
                    }
                    .buttonStyle(.plain)
                }
            }

            VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
                TextField(l10n.feedNamePlaceholder, text: $newFeedName)
                    .font(BBCTypography.body)

                TextField(l10n.feedURLPlaceholder, text: $newFeedURL)
                    .font(BBCTypography.caption)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)

                Button(l10n.addOutlookFeed) {
                    let trimmedURL = newFeedURL.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmedURL.isEmpty else { return }
                    let trimmedName = newFeedName.trimmingCharacters(in: .whitespacesAndNewlines)
                    let feed = CalendarFeedConfig(
                        name: trimmedName.isEmpty ? "Outlook" : trimmedName,
                        url: trimmedURL,
                        isEnabled: true,
                        isOutlook: true
                    )
                    store.updatePreferences { $0.outlookCalendarFeeds.append(feed) }
                    newFeedName = ""
                    newFeedURL = ""
                    Task { await store.refreshOutlookFeeds() }
                }
                .font(BBCTypography.captionBold)
                .foregroundStyle(BBCTheme.Colors.brandPrimary)
                .disabled(newFeedURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.vertical, 4)

            if let error = store.outlookSync.lastError {
                Text(error)
                    .font(BBCTypography.caption)
                    .foregroundStyle(BBCTheme.Colors.critical)
            }
        } header: {
            Text(l10n.outlookFeedsSection)
        } footer: {
            Text(l10n.outlookFeedsFooter)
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
