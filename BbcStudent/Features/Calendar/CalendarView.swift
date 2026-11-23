import SwiftUI

struct CalendarView: View {
    @Bindable var store: AppStore

    @State private var mode: CalendarViewMode
    @State private var selectedDate: Date = Calendar.current.startOfDay(for: Date())
    @State private var displayedMonth: Date = Calendar.current.startOfDay(for: Date())
    @State private var isShowingSourcesSheet = false

    init(store: AppStore) {
        self.store = store
        self._mode = State(initialValue: store.preferences.defaultCalendarMode)
    }

    private var vm: CalendarViewModel {
        CalendarViewModel(store: store)
    }

    private var l10n: L10n {
        L10n(store.preferences.language)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.md) {
                Picker("", selection: $mode) {
                    ForEach(CalendarViewMode.allCases) { item in
                        Text(item.displayLabel(language: store.preferences.language)).tag(item)
                    }
                }
                .pickerStyle(.segmented)

                if store.preferences.icsTimetableURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    StatusBanner(
                        severity: .info,
                        message: l10n.calendarICSHint,
                        actionTitle: l10n.navSettings,
                        action: { store.isShowingSettingsSheet = true }
                    )
                }

                switch mode {
                case .agenda:
                    agendaContent
                case .week:
                    weekContent
                case .month:
                    monthContent
                }
            }
            .padding(BBCTheme.Spacing.md)
        }
        .background(BBCTheme.Colors.canvas)
        .navigationTitle(l10n.navCalendar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(l10n.today) {
                    let today = Calendar.current.startOfDay(for: Date())
                    selectedDate = today
                    displayedMonth = today
                }
                .font(BBCTypography.captionBold)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isShowingSourcesSheet = true
                } label: {
                    Label(l10n.calendarsButtonLabel, systemImage: "calendar.badge.plus")
                        .font(BBCTypography.captionBold)
                }
            }
        }
        .sheet(isPresented: $isShowingSourcesSheet) {
            CalendarSourcesSheet(store: store)
        }
        .refreshable {
            await store.refreshAll(manual: true)
        }
    }

    // MARK: - Agenda View

    @ViewBuilder
    private var agendaContent: some View {
        if vm.agendaSections.isEmpty {
            EmptyStateView(
                iconName: "calendar",
                title: l10n.noCalendarEventsTitle,
                message: l10n.noCalendarEventsBody
            )
        } else {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.md) {
                ForEach(vm.agendaSections) { section in
                    VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
                        HStack(spacing: BBCTheme.Spacing.xs) {
                            Text(dayHeaderFormatter.string(from: section.dayStart))
                                .font(BBCTypography.sectionTitle)
                                .foregroundStyle(BBCTheme.Colors.inkPrimary)

                            if Calendar.current.isDateInToday(section.dayStart) {
                                SourceBadge(label: l10n.today, color: BBCTheme.Colors.brandBlue)
                            }
                        }

                        eventsListContainer(section.events)
                    }
                }
            }
        }
    }

    // MARK: - Week View

    private var weekContent: some View {
        let days = vm.weekDays(containing: selectedDate)
        return VStack(alignment: .leading, spacing: BBCTheme.Spacing.md) {
            HStack {
                Button {
                    selectedDate = Calendar.current.date(byAdding: .weekOfYear, value: -1, to: selectedDate) ?? selectedDate
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 14, weight: .semibold))
                }
                .accessibilityLabel("Previous week")

                Spacer()

                Text(monthYearFormatter.string(from: selectedDate))
                    .font(BBCTypography.cardTitle)
                    .foregroundStyle(BBCTheme.Colors.inkPrimary)

                Spacer()

                Button {
                    selectedDate = Calendar.current.date(byAdding: .weekOfYear, value: 1, to: selectedDate) ?? selectedDate
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                }
                .accessibilityLabel("Next week")
            }

            SectionContainer(padding: BBCTheme.Spacing.xs) {
                HStack(spacing: 4) {
                    ForEach(days, id: \.self) { day in
                        let isSelected = Calendar.current.isDate(day, inSameDayAs: selectedDate)
                        let isToday = Calendar.current.isDateInToday(day)
                        let hasItems = vm.hasEvents(on: day)

                        Button {
                            selectedDate = day
                        } label: {
                            VStack(spacing: 4) {
                                Text(shortWeekdayFormatter.string(from: day).uppercased())
                                    .font(BBCTypography.badge)
                                    .foregroundStyle(isSelected ? Color.white : BBCTheme.Colors.inkTertiary)

                                Text(dayNumberFormatter.string(from: day))
                                    .font(BBCTypography.cardTitle)
                                    .bbcNumeric()
                                    .foregroundStyle(isSelected ? Color.white : (isToday ? BBCTheme.Colors.brandBlue : BBCTheme.Colors.inkPrimary))

                                Circle()
                                    .fill(hasItems ? (isSelected ? Color.white : BBCTheme.Colors.brandBlue) : Color.clear)
                                    .frame(width: 4, height: 4)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(isSelected ? BBCTheme.Colors.brandBlue : Color.clear)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            dayEventsSection(for: selectedDate)
        }
    }

    // MARK: - Month View

    private var monthContent: some View {
        let cells = vm.monthGridDays(containing: displayedMonth)
        let weekdayHeaders = store.preferences.language == .german
            ? ["MO", "DI", "MI", "DO", "FR", "SA", "SO"]
            : ["MO", "TU", "WE", "TH", "FR", "SA", "SU"]

        return VStack(alignment: .leading, spacing: BBCTheme.Spacing.md) {
            HStack {
                Button {
                    displayedMonth = Calendar.current.date(byAdding: .month, value: -1, to: displayedMonth) ?? displayedMonth
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 14, weight: .semibold))
                }
                .accessibilityLabel("Previous month")

                Spacer()

                Text(monthYearFormatter.string(from: displayedMonth))
                    .font(BBCTypography.sectionTitle)
                    .foregroundStyle(BBCTheme.Colors.inkPrimary)

                Spacer()

                Button {
                    displayedMonth = Calendar.current.date(byAdding: .month, value: 1, to: displayedMonth) ?? displayedMonth
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                }
                .accessibilityLabel("Next month")
            }

            SectionContainer(padding: BBCTheme.Spacing.sm) {
                VStack(spacing: BBCTheme.Spacing.xs) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 6) {
                        ForEach(weekdayHeaders, id: \.self) { label in
                            Text(label)
                                .font(BBCTypography.badge)
                                .foregroundStyle(BBCTheme.Colors.inkTertiary)
                                .frame(maxWidth: .infinity)
                        }

                        ForEach(Array(cells.enumerated()), id: \.offset) { _, date in
                            if let date {
                                let isSelected = Calendar.current.isDate(date, inSameDayAs: selectedDate)
                                let isToday = Calendar.current.isDateInToday(date)
                                let hasItems = vm.hasEvents(on: date)

                                Button {
                                    selectedDate = date
                                } label: {
                                    VStack(spacing: 3) {
                                        Text(dayNumberFormatter.string(from: date))
                                            .font(BBCTypography.bodyMedium)
                                            .bbcNumeric()
                                            .foregroundStyle(isSelected ? Color.white : (isToday ? BBCTheme.Colors.brandBlue : BBCTheme.Colors.inkPrimary))

                                        Circle()
                                            .fill(hasItems ? (isSelected ? Color.white : BBCTheme.Colors.brandBlue) : Color.clear)
                                            .frame(width: 4, height: 4)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                    .background(
                                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                                            .fill(isSelected ? BBCTheme.Colors.brandBlue : Color.clear)
                                    )
                                }
                                .buttonStyle(.plain)
                            } else {
                                Color.clear
                                    .frame(height: 32)
                            }
                        }
                    }
                }
            }

            dayEventsSection(for: selectedDate)
        }
    }

    // MARK: - Shared Event Rendering

    private func dayEventsSection(for day: Date) -> some View {
        let dayEvents = vm.events(on: day)
        return VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
            SectionHeader(dayHeaderFormatter.string(from: day))
            if dayEvents.isEmpty {
                SectionContainer {
                    Text(l10n.noEventsDay)
                        .font(BBCTypography.body)
                        .foregroundStyle(BBCTheme.Colors.inkSecondary)
                }
            } else {
                eventsListContainer(dayEvents)
            }
        }
    }

    private func eventsListContainer(_ events: [UnifiedCalendarEvent]) -> some View {
        SectionContainer(padding: 0) {
            VStack(spacing: 0) {
                ForEach(Array(events.enumerated()), id: \.element.id) { idx, event in
                    let row = HStack(alignment: .top, spacing: BBCTheme.Spacing.sm) {
                        SourceAccentBar(event.source)
                            .padding(.vertical, 2)

                        VStack(alignment: .leading, spacing: 2) {
                            if event.isAllDay {
                                Text(l10n.allDay)
                                    .font(BBCTypography.bodyMedium)
                                    .foregroundStyle(BBCTheme.Colors.inkPrimary)
                            } else {
                                Text(timeFormatter.string(from: event.startDate))
                                    .font(BBCTypography.bodyMedium)
                                    .foregroundStyle(BBCTheme.Colors.inkPrimary)
                                    .bbcNumeric()
                                if event.endDate > event.startDate {
                                    Text(timeFormatter.string(from: event.endDate))
                                        .font(BBCTypography.caption)
                                        .foregroundStyle(BBCTheme.Colors.inkTertiary)
                                        .bbcNumeric()
                                }
                            }
                        }
                        .frame(width: 56, alignment: .leading)

                        VStack(alignment: .leading, spacing: 3) {
                            Text(event.title)
                                .font(BBCTypography.cardTitle)
                                .foregroundStyle(BBCTheme.Colors.inkPrimary)
                                .multilineTextAlignment(.leading)

                            let details = [event.subtitle, event.location]
                                .compactMap { $0 }
                                .filter { !$0.isEmpty }
                                .joined(separator: " · ")

                            if !details.isEmpty {
                                Text(details)
                                    .font(BBCTypography.caption)
                                    .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                    .lineLimit(2)
                            }
                        }

                        Spacer(minLength: BBCTheme.Spacing.xs)

                        VStack(alignment: .trailing, spacing: 4) {
                            SourceBadge(event.source)
                            Text(localizedCategoryLabel(event.category))
                                .font(BBCTypography.caption)
                                .foregroundStyle(BBCTheme.Colors.inkTertiary)
                        }
                    }
                    .padding(.horizontal, BBCTheme.Spacing.md)
                    .padding(.vertical, BBCTheme.Spacing.sm)

                    if let url = event.url, event.source == .moodle {
                        Button {
                            store.openMoodleWeb(urlString: url, title: event.title)
                        } label: {
                            row
                        }
                        .buttonStyle(.plain)
                    } else {
                        row
                    }

                    if idx < events.count - 1 {
                        HairlineDivider()
                    }
                }
            }
        }
    }

    private func localizedCategoryLabel(_ category: CalendarEventCategory) -> String {
        let isDe = store.preferences.language == .german
        switch category {
        case .lesson: return isDe ? "Lektion" : "Lesson"
        case .schoolDay: return isDe ? "Schultag" : "School Day"
        case .deadline: return isDe ? "Abgabe" : "Deadline"
        case .exam: return isDe ? "Prüfung" : "Exam"
        case .event: return isDe ? "Termin" : "Event"
        }
    }

    private var timeFormatter: DateFormatter {
        let f = DateFormatter()
        f.locale = store.preferences.language.locale
        f.dateFormat = "H:mm"
        return f
    }

    private var dayHeaderFormatter: DateFormatter {
        let f = DateFormatter()
        f.locale = store.preferences.language.locale
        f.dateFormat = "EEEE, d.M.yyyy"
        return f
    }

    private var monthYearFormatter: DateFormatter {
        let f = DateFormatter()
        f.locale = store.preferences.language.locale
        f.dateFormat = "MMMM yyyy"
        return f
    }

    private var shortWeekdayFormatter: DateFormatter {
        let f = DateFormatter()
        f.locale = store.preferences.language.locale
        f.dateFormat = "EEE"
        return f
    }

    private var dayNumberFormatter: DateFormatter {
        let f = DateFormatter()
        f.locale = store.preferences.language.locale
        f.dateFormat = "d"
        return f
    }
}
