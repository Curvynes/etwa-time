import SwiftUI

struct CalendarView: View {
    @Bindable var store: AppStore
    @Environment(\.colorScheme) private var colorScheme

    @State private var mode: CalendarViewMode
    @State private var selectedDate: Date = Self.swissCalendar.startOfDay(for: Date())
    @State private var displayedMonth: Date = Self.swissCalendar.startOfDay(for: Date())
    @State private var isShowingSourcesSheet = false

    private static var swissCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2
        return cal
    }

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

                smartScheduleControlCard

                if store.preferences.icsTimetableURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    && store.preferences.tam.stundenplanICSURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    && store.tamStundenplanEvents.isEmpty {
                    StatusBanner(
                        severity: .info,
                        message: l10n.calendarICSHint,
                        actionTitle: l10n.navSettings,
                        action: { store.openSettings(tab: .connections) }
                    )
                }

                switch mode {
                case .agenda:
                    quarterlyTimetableCards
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
        .id(mode)
        .navigationTitle(l10n.navCalendar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(l10n.today) {
                    let today = Self.swissCalendar.startOfDay(for: Date())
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
        .onChange(of: store.preferences.defaultCalendarMode) { _, newMode in
            mode = newMode
        }
        .sheet(isPresented: $isShowingSourcesSheet) {
            CalendarSourcesSheet(store: store)
        }
        .refreshable {
            await store.refreshAll(manual: true)
        }
    }

    private var quarterlyTimetableCards: some View {
        ForEach(vm.quarterlyTimetables) { timetable in
            SectionContainer {
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: BBCTheme.Spacing.md) {
                        ForEach(timetable.days) { day in
                            Text(store.preferences.language == .german
                                 ? (day.weekday == 2 ? "Montag" : "Dienstag")
                                 : (day.weekday == 2 ? "Monday" : "Tuesday"))
                                .font(BBCTypography.sectionTitle)
                            ForEach(day.lessons) { lesson in
                                HStack(alignment: .top, spacing: BBCTheme.Spacing.sm) {
                                    VStack(alignment: .leading) {
                                        Text(lesson.startDate, style: .time)
                                        Text(lesson.endDate, style: .time)
                                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                    }
                                    .font(BBCTypography.caption)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(lesson.title).font(BBCTypography.bodyMedium)
                                        if let detail = lesson.subtitle, !detail.isEmpty {
                                            Text(detail).font(BBCTypography.caption)
                                                .foregroundStyle(BBCTheme.Colors.inkSecondary)
                                        }
                                    }
                                    Spacer(minLength: 0)
                                }
                            }
                        }
                    }
                    .padding(.top, BBCTheme.Spacing.sm)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(store.preferences.language == .german ? "Stundenplan · Montag & Dienstag" : "Timetable · Monday & Tuesday")
                            .font(BBCTypography.cardTitle)
                        Text(quarterLabel(timetable))
                            .font(BBCTypography.caption)
                            .foregroundStyle(BBCTheme.Colors.inkSecondary)
                    }
                }
            }
        }
    }

    private func quarterLabel(_ timetable: QuarterlyTimetable) -> String {
        let formatter = DateFormatter()
        formatter.locale = store.preferences.language.locale
        formatter.timeZone = QuarterlyTimetable.calendar.timeZone
        formatter.dateFormat = "dd.MM.yyyy"
        let lastDay = QuarterlyTimetable.calendar.date(byAdding: .day, value: -1, to: timetable.end) ?? timetable.end
        let period = "\(formatter.string(from: timetable.start)) – \(formatter.string(from: lastDay))"
        return store.preferences.language == .german
            ? "Quartal · \(period)"
            : "Quarter · \(period)"
    }

    // MARK: - Agenda View

    @ViewBuilder
    private var agendaContent: some View {
        if vm.agendaSections.isEmpty && vm.quarterlyTimetables.isEmpty {
            EmptyStateView(
                iconName: "calendar",
                title: l10n.noCalendarEventsTitle,
                message: l10n.noCalendarEventsBody
            )
        } else {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.md) {
                ForEach(vm.agendaSections) { section in
                    let cancelledEvents = section.events.filter(\.isCancelled)
                    VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
                        HStack(spacing: BBCTheme.Spacing.xs) {
                            Text(dayHeaderFormatter.string(from: section.dayStart))
                                .font(BBCTypography.sectionTitle)
                                .foregroundStyle(BBCTheme.Colors.inkPrimary)

                            if Self.swissCalendar.isDateInToday(section.dayStart) {
                                SourceBadge(label: l10n.today, color: BBCTheme.Colors.brandBlue)
                            }

                            Spacer(minLength: 4)

                            if !cancelledEvents.isEmpty {
                                Text(l10n.cancellationsCountBadge(cancelledEvents.count))
                                    .font(BBCTypography.captionBold)
                                    .foregroundStyle(BBCTheme.Colors.sbbRed)
                                    .bbcNumeric()
                            }

                            if vm.isSmartSplitEnabled {
                                weekdayFocusPill(for: section.dayStart)
                            }
                        }

                        if !cancelledEvents.isEmpty {
                            cancelledSummaryBanner(cancelledEvents)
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
                    selectedDate = Self.swissCalendar.date(byAdding: .weekOfYear, value: -1, to: selectedDate) ?? selectedDate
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
                    selectedDate = Self.swissCalendar.date(byAdding: .weekOfYear, value: 1, to: selectedDate) ?? selectedDate
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                }
                .accessibilityLabel("Next week")
            }

            SectionContainer(padding: BBCTheme.Spacing.xs) {
                HStack(spacing: 4) {
                    ForEach(days, id: \.self) { day in
                        let isSelected = Self.swissCalendar.isDate(day, inSameDayAs: selectedDate)
                        let isToday = Self.swissCalendar.isDateInToday(day)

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

                                calendarDayIndicatorDot(for: day, isSelected: isSelected)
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
                    displayedMonth = Self.swissCalendar.date(byAdding: .month, value: -1, to: displayedMonth) ?? displayedMonth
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
                    displayedMonth = Self.swissCalendar.date(byAdding: .month, value: 1, to: displayedMonth) ?? displayedMonth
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
                                let isSelected = Self.swissCalendar.isDate(date, inSameDayAs: selectedDate)
                                let isToday = Self.swissCalendar.isDateInToday(date)

                                Button {
                                    selectedDate = date
                                } label: {
                                    VStack(spacing: 3) {
                                        Text(dayNumberFormatter.string(from: date))
                                            .font(BBCTypography.bodyMedium)
                                            .bbcNumeric()
                                            .foregroundStyle(isSelected ? Color.white : (isToday ? BBCTheme.Colors.brandBlue : BBCTheme.Colors.inkPrimary))

                                        calendarDayIndicatorDot(for: date, isSelected: isSelected)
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

    @ViewBuilder
    private func calendarDayIndicatorDot(for date: Date, isSelected: Bool) -> some View {
        let dayEvents = vm.events(on: date)
        let hasItems = !dayEvents.isEmpty
        let hasCancelled = dayEvents.contains(where: \.isCancelled)
        let fillColor: Color = {
            if hasCancelled {
                return isSelected ? Color(red: 1.0, green: 0.35, blue: 0.35) : BBCTheme.Colors.sbbRed
            }
            if hasItems {
                return isSelected ? Color.white : BBCTheme.Colors.brandBlue
            }
            return Color.clear
        }()

        Circle()
            .fill(fillColor)
            .frame(width: 5, height: 5)
    }

    // MARK: - Shared Event Rendering

    private var smartScheduleControlCard: some View {
        let activeDate = mode == .agenda ? Date() : selectedDate
        return SectionContainer(padding: BBCTheme.Spacing.sm) {
            VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
                weekdayFocusPill(for: activeDate)

                HairlineDivider()

                Toggle(
                    l10n.smartScheduleSplitToggle,
                    isOn: Binding(
                        get: { store.preferences.smartWeekdayCalendarSplit },
                        set: { newValue in
                            store.updatePreferences { $0.smartWeekdayCalendarSplit = newValue }
                        }
                    )
                )
                .font(BBCTypography.bodyMedium)
                .tint(BBCTheme.Colors.brandPrimary)
            }
        }
    }

    @ViewBuilder
    private func weekdayFocusPill(for date: Date) -> some View {
        let focus = vm.weekdayFocus(for: date)
        let title = vm.focusTitle(for: date, l10n: l10n)
        SourceBadge(label: title, color: tintColor(for: focus))
    }

    private func tintColor(for focus: CalendarWeekdayFocus) -> Color {
        switch focus {
        case .stundenplan: return BBCTheme.Colors.brandPrimary
        case .workCalendar: return BBCTheme.Colors.mysticBlue
        case .all: return BBCTheme.Colors.inkSecondary
        }
    }

    private func dayEventsSection(for day: Date) -> some View {
        let dayEvents = vm.events(on: day)
        let cancelledEvents = dayEvents.filter(\.isCancelled)
        return VStack(alignment: .leading, spacing: BBCTheme.Spacing.xs) {
            SectionHeader(dayHeaderFormatter.string(from: day)) {
                HStack(spacing: BBCTheme.Spacing.xs) {
                    if !cancelledEvents.isEmpty {
                        Text(l10n.cancellationsCountBadge(cancelledEvents.count))
                            .font(BBCTypography.captionBold)
                            .foregroundStyle(BBCTheme.Colors.sbbRed)
                            .bbcNumeric()
                    }
                    if vm.isSmartSplitEnabled {
                        weekdayFocusPill(for: day)
                    }
                }
            }
            if !cancelledEvents.isEmpty {
                cancelledSummaryBanner(cancelledEvents)
            }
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

    private func cancelledSummaryBanner(_ cancelledEvents: [UnifiedCalendarEvent]) -> some View {
        let subjectNames = cancelledEvents.map(\.title).joined(separator: ", ")
        return HStack(alignment: .center, spacing: BBCTheme.Spacing.xs) {
            Text(l10n.lessonCancelledBadge)
                .font(BBCTypography.badge)
                .foregroundStyle(BBCTheme.Colors.sbbRed)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(
                    Capsule()
                        .fill(BBCTheme.Colors.sbbRed.opacity(colorScheme == .dark ? 0.20 : 0.10))
                )

            Text(subjectNames)
                .font(BBCTypography.caption)
                .foregroundStyle(BBCTheme.Colors.inkSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, BBCTheme.Spacing.sm)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            BBCTheme.Colors.sbbRed.opacity(colorScheme == .dark ? 0.11 : 0.045)
        )
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(BBCTheme.Colors.sbbRed)
                .frame(width: 2)
        }
        .clipShape(RoundedRectangle(cornerRadius: BBCTheme.Radius.control, style: .continuous))
    }

    private func eventsListContainer(_ events: [UnifiedCalendarEvent]) -> some View {
        SectionContainer(padding: 0) {
            VStack(spacing: 0) {
                ForEach(Array(events.enumerated()), id: \.element.id) { idx, event in
                    let baseRow = HStack(alignment: .top, spacing: BBCTheme.Spacing.sm) {
                        SourceAccentBar(event.source)
                            .padding(.vertical, 2)

                        VStack(alignment: .leading, spacing: 2) {
                            if event.isAllDay {
                                Text(l10n.allDay)
                                    .font(BBCTypography.bodyMedium)
                                    .strikethrough(event.isCancelled, color: BBCTheme.Colors.inkSecondary)
                                    .foregroundStyle(BBCTheme.Colors.inkPrimary)
                            } else {
                                Text(timeFormatter.string(from: event.startDate))
                                    .font(BBCTypography.bodyMedium)
                                    .strikethrough(event.isCancelled, color: BBCTheme.Colors.inkSecondary)
                                    .foregroundStyle(BBCTheme.Colors.inkPrimary)
                                    .bbcNumeric()
                                if event.endDate > event.startDate {
                                    Text(timeFormatter.string(from: event.endDate))
                                        .font(BBCTypography.caption)
                                        .strikethrough(event.isCancelled, color: BBCTheme.Colors.inkTertiary)
                                        .foregroundStyle(BBCTheme.Colors.inkTertiary)
                                        .bbcNumeric()
                                }
                            }
                        }
                        .frame(width: 56, alignment: .leading)

                        VStack(alignment: .leading, spacing: 4) {
                            if event.isCancelled {
                                Text(l10n.lessonCancelledBadge)
                                    .font(BBCTypography.badge)
                                    .foregroundStyle(BBCTheme.Colors.sbbRed)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(
                                        Capsule()
                                            .fill(BBCTheme.Colors.sbbRed.opacity(colorScheme == .dark ? 0.20 : 0.10))
                                    )
                            }

                            Text(event.title)
                                .font(BBCTypography.cardTitle)
                                .strikethrough(event.isCancelled, color: BBCTheme.Colors.inkSecondary)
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

                    let styledRow = Group {
                        if event.isCancelled {
                            baseRow
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    BBCTheme.Colors.sbbRed.opacity(colorScheme == .dark ? 0.11 : 0.045)
                                )
                                .overlay(alignment: .leading) {
                                    Rectangle()
                                        .fill(BBCTheme.Colors.sbbRed)
                                        .frame(width: 2)
                                }
                        } else {
                            baseRow
                        }
                    }

                    if let url = event.url, event.source == .moodle {
                        Button {
                            store.openMoodleWeb(urlString: url, title: event.title)
                        } label: {
                            styledRow
                        }
                        .buttonStyle(.plain)
                    } else {
                        styledRow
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
