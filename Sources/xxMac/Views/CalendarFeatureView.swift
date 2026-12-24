import AppKit
import Combine
import SwiftUI

enum CalendarMenuBarIconStyle: String, CaseIterable, Identifiable {
    case dayOnly
    case monthDay
    case weekdayDay
    case lunarMonthDay

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dayOnly:
            return L10n.t("calendar.icon_style.day_only")
        case .monthDay:
            return L10n.t("calendar.icon_style.month_day")
        case .weekdayDay:
            return L10n.t("calendar.icon_style.weekday_day")
        case .lunarMonthDay:
            return L10n.t("calendar.icon_style.lunar_month_day")
        }
    }
}

enum CalendarMenuBarDisplayMode: String, CaseIterable, Identifiable {
    case calendar
    case appIcon

    var id: String { rawValue }

    var title: String {
        switch self {
        case .calendar:
            return L10n.t("calendar.menu_bar_display.calendar")
        case .appIcon:
            return L10n.t("calendar.menu_bar_display.app_icon")
        }
    }
}

enum CalendarPreferencesKey {
    static let showLunar = "CalendarShowLunar"
    static let showWeekNumbers = "CalendarShowWeekNumbers"
    static let firstWeekday = "CalendarFirstWeekday"
    static let menuBarIconStyle = "CalendarMenuBarIconStyle"
    static let menuBarDisplayMode = "CalendarMenuBarDisplayMode"
}

@MainActor
final class CalendarPreferencesStore: ObservableObject {
    static let shared = CalendarPreferencesStore()

    @Published var showLunar: Bool {
        didSet { PreferencesStore.shared.set(showLunar, forKey: CalendarPreferencesKey.showLunar) }
    }

    @Published var showWeekNumbers: Bool {
        didSet { PreferencesStore.shared.set(showWeekNumbers, forKey: CalendarPreferencesKey.showWeekNumbers) }
    }

    @Published var firstWeekday: Int {
        didSet { PreferencesStore.shared.set(firstWeekday, forKey: CalendarPreferencesKey.firstWeekday) }
    }

    @Published var menuBarIconStyle: CalendarMenuBarIconStyle {
        didSet { PreferencesStore.shared.set(menuBarIconStyle.rawValue, forKey: CalendarPreferencesKey.menuBarIconStyle) }
    }

    @Published var menuBarDisplayMode: CalendarMenuBarDisplayMode {
        didSet { PreferencesStore.shared.set(menuBarDisplayMode.rawValue, forKey: CalendarPreferencesKey.menuBarDisplayMode) }
    }

    private init() {
        let store = PreferencesStore.shared
        showLunar = store.boolObject(forKey: CalendarPreferencesKey.showLunar)
            ?? AppDefaultSettings.Calendar.showLunar
        showWeekNumbers = store.boolObject(forKey: CalendarPreferencesKey.showWeekNumbers)
            ?? AppDefaultSettings.Calendar.showWeekNumbers
        firstWeekday = store.intObject(forKey: CalendarPreferencesKey.firstWeekday)
            ?? AppDefaultSettings.Calendar.firstWeekday
        let rawStyle = store.string(forKey: CalendarPreferencesKey.menuBarIconStyle)
        menuBarIconStyle = rawStyle.flatMap(CalendarMenuBarIconStyle.init(rawValue:))
            ?? AppDefaultSettings.Calendar.menuBarIconStyle
        let rawDisplayMode = store.string(forKey: CalendarPreferencesKey.menuBarDisplayMode)
        menuBarDisplayMode = rawDisplayMode.flatMap(CalendarMenuBarDisplayMode.init(rawValue:))
            ?? AppDefaultSettings.Calendar.menuBarDisplayMode
    }
}

struct CalendarFeatureView: View {
    let showsSettings: Bool
    let onPinChanged: ((Bool) -> Void)?
    let onOpenTodo: (() -> Void)?
    let onAlmanacVisibilityChanged: ((Bool) -> Void)?

    @State private var isPinned = false
    @StateObject private var almanacPresentation: CalendarAlmanacPresentation
    @ObservedObject private var todoStore: TodoStore
    @State private var displayedMonth = Date()
    @State private var localDate = Date()
    private let dateSelection: Binding<Date>?
    @ObservedObject private var localization = LocalizationManager.shared
    @ObservedObject private var preferences = CalendarPreferencesStore.shared
    @ObservedObject private var plugins = PluginManager.shared

    init(
        showsSettings: Bool = false,
        dateSelection: Binding<Date>? = nil,
        todoStore: TodoStore? = nil,
        onPinChanged: ((Bool) -> Void)? = nil,
        onOpenTodo: (() -> Void)? = nil,
        almanacPresentation: CalendarAlmanacPresentation? = nil,
        onAlmanacVisibilityChanged: ((Bool) -> Void)? = nil
    ) {
        self.showsSettings = showsSettings
        self.dateSelection = dateSelection
        if let dateSelection {
            _displayedMonth = State(initialValue: dateSelection.wrappedValue)
        }
        self.todoStore = todoStore ?? .shared
        self.onPinChanged = onPinChanged
        self.onOpenTodo = onOpenTodo
        _almanacPresentation = StateObject(wrappedValue: almanacPresentation ?? CalendarAlmanacPresentation())
        self.onAlmanacVisibilityChanged = onAlmanacVisibilityChanged
    }

    private var locale: Locale {
        Locale(identifier: localization.language.localeIdentifier)
    }

    private var selection: Binding<Date> { dateSelection ?? $localDate }

    private var selectedDate: Date {
        get { selection.wrappedValue }
        nonmutating set { selection.wrappedValue = newValue }
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        calendar.firstWeekday = preferences.firstWeekday
        return calendar
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CalendarMonthView(
                displayedMonth: $displayedMonth,
                selectedDate: selection,
                locale: locale,
                calendar: calendar,
                monthDays: monthDays,
                showsWeekNumbers: preferences.showWeekNumbers,
                showsLunar: preferences.showLunar,
                daysWithTasks: CalendarTodoQuery.daysWithOpenTasks(todoStore.tasks, calendar: calendar),
                isPinned: isPinned,
                onTogglePin: onPinChanged == nil ? nil : togglePin,
                onToday: showToday
            )

            if showsSettings {
                Divider()
                CalendarSettingsControls()
            } else {
                Divider()

                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(selectedDate, format: selectedDateFormat)
                            .font(.headline)
                        if preferences.showLunar {
                            Text(lunarHint(for: selectedDate))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if localization.language != .english {
                        CalendarAlmanacSummary(
                            entry: CalendarAlmanacStore.shared.entry(for: selectedDate, calendar: calendar),
                            isExpanded: almanacPresentation.isPresented
                        ) {
                            almanacPresentation.isPresented.toggle()
                        }
                    }
                }

                CalendarTodoListView(
                    store: todoStore,
                    selectedDate: selectedDate,
                    calendar: calendar,
                    locale: locale,
                    onOpenTodo: {
                        if let onOpenTodo { onOpenTodo() }
                        else { TodoWindowController.shared.show() }
                    }
                )
            }
            if onPinChanged != nil {
                ForEach(plugins.entries) { entry in
                    if let view = plugins.statusPopoverView(id: entry.id) {
                        Divider()
                        view
                    }
                }
            }
        }
        .background {
            CalendarKeyboardNavigation(
                onMoveDays: { moveSelection(by: .day, value: $0) },
                onMoveMonths: { moveSelection(by: .month, value: $0) },
                onTogglePin: onPinChanged == nil ? nil : togglePin
            )
        }
        .padding()
        .frame(minWidth: 390, idealWidth: 430, maxWidth: .infinity, minHeight: showsSettings ? 560 : nil, alignment: .top)
        .background {
            if !showsSettings && localization.language != .english {
                CalendarAlmanacAttachment(date: selectedDate, locale: locale, calendar: calendar,
                    presentation: almanacPresentation,
                    onMoveDays: { moveSelection(by: .day, value: $0) },
                    onMoveMonths: { moveSelection(by: .month, value: $0) },
                    onTogglePin: onPinChanged == nil ? nil : togglePin)
            }
        }
        .onChange(of: almanacPresentation.isPresented) { onAlmanacVisibilityChanged?($0) }
        .onChange(of: localization.language) { language in
            if language == .english { almanacPresentation.isPresented = false }
        }
        .onDisappear { almanacPresentation.isPresented = false }
    }

    private func togglePin() {
        isPinned.toggle()
        onPinChanged?(isPinned)
    }

    private func moveSelection(by component: Calendar.Component, value: Int) {
        guard let next = calendar.date(byAdding: component, value: value, to: selectedDate) else { return }
        selectedDate = next
        displayedMonth = next
    }

    private var monthDays: [Date] {
        guard let monthInterval = calendar.dateInterval(of: .month, for: displayedMonth),
              let firstWeek = calendar.dateInterval(of: .weekOfMonth, for: monthInterval.start),
              let lastWeek = calendar.dateInterval(of: .weekOfMonth, for: monthInterval.end.addingTimeInterval(-1))
        else {
            return []
        }

        var days: [Date] = []
        var date = firstWeek.start
        while date < lastWeek.end {
            days.append(date)
            date = calendar.date(byAdding: .day, value: 1, to: date) ?? lastWeek.end
        }
        return days
    }

    private var selectedDateFormat: Date.FormatStyle {
        .dateTime.locale(locale).year().month(.wide).day().weekday(.wide)
    }

    private func showToday() {
        let today = Date()
        displayedMonth = today
        selectedDate = today
    }

    private func lunarHint(for date: Date) -> String {
        L10n.f("calendar.lunar_format", CalendarFestivalStore.detailText(for: date, calendar: calendar))
    }
}

private struct CalendarMonthView: View {
    @Binding var displayedMonth: Date
    @Binding var selectedDate: Date

    let locale: Locale
    let calendar: Calendar
    let monthDays: [Date]
    let showsWeekNumbers: Bool
    let showsLunar: Bool
    let daysWithTasks: Set<Date>
    let isPinned: Bool
    let onTogglePin: (() -> Void)?
    let onToday: () -> Void

    private var columns: [GridItem] {
        let weekColumn = showsWeekNumbers ? [GridItem(.fixed(26), spacing: 6)] : []
        return weekColumn + Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            CalendarHeaderView(
                displayedMonth: $displayedMonth,
                locale: locale,
                isPinned: isPinned,
                onTogglePin: onTogglePin,
                onToday: onToday
            )

            LazyVGrid(columns: columns, spacing: 4) {
                if showsWeekNumbers {
                    Text("#")
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity)
                }

                ForEach(weekdaySymbols, id: \.self) { symbol in
                    Text(symbol)
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }

                ForEach(monthRows, id: \.weekNumber) { row in
                    if showsWeekNumbers {
                        Text(row.weekNumber)
                            .font(.caption2)
                            .fontWeight(.bold)
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }

                    ForEach(row.dates, id: \.self) { date in
                        Button {
                            selectedDate = date
                        } label: {
                            CalendarDayCell(
                                date: date,
                                displayedMonth: displayedMonth,
                                selectedDate: selectedDate,
                                calendar: calendar,
                                locale: locale,
                                showsLunar: showsLunar,
                                hasTasks: daysWithTasks.contains(calendar.startOfDay(for: date))
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var monthRows: [CalendarWeekRow] {
        stride(from: 0, to: monthDays.count, by: 7).map { index in
            let rowDates = Array(monthDays[index..<min(index + 7, monthDays.count)])
            let weekNumber = rowDates.first.map { calendar.component(.weekOfYear, from: $0) } ?? 0
            return CalendarWeekRow(weekNumber: "\(weekNumber)", dates: rowDates)
        }
    }

    private var weekdaySymbols: [String] {
        let formatter = DateFormatter()
        formatter.locale = locale
        var symbols = formatter.shortStandaloneWeekdaySymbols ?? formatter.shortWeekdaySymbols ?? []
        let shift = calendar.firstWeekday - 1
        if shift > 0 {
            symbols = Array(symbols.dropFirst(shift)) + Array(symbols.prefix(shift))
        }
        return symbols
    }
}

private struct CalendarWeekRow {
    let weekNumber: String
    let dates: [Date]
}

private enum CalendarHolidayStatus: Int {
    case ordinary = 0
    case work = 1
    case rest = 2

    var title: String {
        switch self {
        case .ordinary:
            return ""
        case .work:
            return "班"
        case .rest:
            return "休"
        }
    }

    var isOrdinary: Bool {
        self == .ordinary
    }
}

private enum CalendarHolidayStore {
    private static let statuses: [String: [String: CalendarHolidayStatus]] = loadStatuses()

    static func status(for date: Date, calendar: Calendar) -> CalendarHolidayStatus {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = components.year, let month = components.month, let day = components.day else {
            return .ordinary
        }

        return statuses["\(year)"]?[String(format: "%02d%02d", month, day)] ?? .ordinary
    }

    private static func loadStatuses() -> [String: [String: CalendarHolidayStatus]] {
        guard let url = Bundle.main.url(forResource: "calendar_holidays", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let rawStatuses = try? JSONDecoder().decode([String: [String: Int]].self, from: data)
        else {
            return [:]
        }

        return rawStatuses.mapValues { yearStatuses in
            yearStatuses.reduce(into: [String: CalendarHolidayStatus]()) { result, entry in
                result[entry.key] = CalendarHolidayStatus(rawValue: entry.value) ?? .ordinary
            }
        }
    }
}

private enum CalendarFestivalStore {
    private static let solarTermTitles = [
        "立春", "雨水", "惊蛰", "春分", "清明", "谷雨",
        "立夏", "小满", "芒种", "夏至", "小暑", "大暑",
        "立秋", "处暑", "白露", "秋分", "寒露", "霜降",
        "立冬", "小雪", "大雪", "冬至", "小寒", "大寒"
    ]
    private static let lunarFestivals = loadDictionary(resource: "calendar_lunar_festivals")
    private static let solarFestivals = loadDictionary(resource: "calendar_solar_festivals")
    private static let solarAllFestivals = loadArrayDictionary(resource: "calendar_solar_all_festivals")
    private static let weekPrimaryFestivals = loadDictionary(resource: "calendar_week_primary_festivals")
    private static let weekAllFestivals = loadArrayDictionary(resource: "calendar_week_all_festivals")
    private static let weekSpecialFestivals = loadDictionary(resource: "calendar_week_special_festivals")
    private static let chuxiDates = loadDictionary(resource: "calendar_chuxi")
    private static let solarTerms = loadSolarTerms()

    static func displayText(for date: Date, calendar: Calendar) -> String {
        lunarFestival(for: date, calendar: calendar)
            ?? solarTerm(for: date, calendar: calendar)
            ?? weekPrimaryFestival(for: date, calendar: calendar)
            ?? solarPrimaryFestival(for: date, calendar: calendar)
            ?? LunarCalendarText.day(for: date)
    }

    static func detailText(for date: Date, calendar: Calendar) -> String {
        let festivals = allFestivals(for: date, calendar: calendar)
        guard !festivals.isEmpty else {
            return LunarCalendarText.monthDay(for: date)
        }

        return ([LunarCalendarText.monthDay(for: date)] + festivals).joined(separator: " · ")
    }

    private static func allFestivals(for date: Date, calendar: Calendar) -> [String] {
        let values = [
            lunarFestival(for: date, calendar: calendar),
            solarTerm(for: date, calendar: calendar)
        ] + weekAllFestival(for: date, calendar: calendar)
            + [weekSpecialFestival(for: date, calendar: calendar)]
            + solarAllFestival(for: date, calendar: calendar)

        return unique(values.compactMap(\.self))
    }

    private static func lunarFestival(for date: Date, calendar: Calendar) -> String? {
        guard let solarYear = solarYear(for: date, calendar: calendar),
              let solarMonthDay = solarMonthDay(for: date, calendar: calendar)
        else {
            return nil
        }

        let lunarKey = chuxiDates["\(solarYear)"] == solarMonthDay ? "0100" : lunarMonthDayKey(for: date)
        return lunarKey.flatMap { lunarFestivals[$0] }
    }

    private static func solarTerm(for date: Date, calendar: Calendar) -> String? {
        guard let solarYear = solarYear(for: date, calendar: calendar),
              let solarMonthDay = solarMonthDay(for: date, calendar: calendar),
              let termDates = solarTerms["\(solarYear)"],
              let index = termDates.firstIndex(of: solarMonthDay),
              solarTermTitles.indices.contains(index)
        else {
            return nil
        }

        return solarTermTitles[index]
    }

    private static func solarPrimaryFestival(for date: Date, calendar: Calendar) -> String? {
        guard let solarMonthDay = solarMonthDay(for: date, calendar: calendar) else { return nil }
        return solarFestivals[solarMonthDay]
    }

    private static func solarAllFestival(for date: Date, calendar: Calendar) -> [String] {
        guard let solarMonthDay = solarMonthDay(for: date, calendar: calendar) else { return [] }
        return solarAllFestivals[solarMonthDay] ?? []
    }

    private static func weekPrimaryFestival(for date: Date, calendar: Calendar) -> String? {
        guard let key = solarMonthWeekdayKey(for: date, calendar: calendar) else { return nil }
        return weekPrimaryFestivals[key]
    }

    private static func weekAllFestival(for date: Date, calendar: Calendar) -> [String] {
        guard let key = solarMonthWeekdayKey(for: date, calendar: calendar) else { return [] }
        return weekAllFestivals[key] ?? []
    }

    private static func weekSpecialFestival(for date: Date, calendar: Calendar) -> String? {
        guard isInvalidNextWeekday(for: date, calendar: calendar),
              let key = solarMonthWeekdayKey(for: date, calendar: calendar)
        else {
            return nil
        }

        return weekSpecialFestivals[key]
    }

    private static func lunarMonthDayKey(for date: Date) -> String? {
        let components = Calendar(identifier: .chinese).dateComponents([.month, .day], from: date)
        guard let month = components.month, let day = components.day else { return nil }
        return String(format: "%02d%02d", month, day)
    }

    private static func solarYear(for date: Date, calendar: Calendar) -> Int? {
        calendar.dateComponents([.year], from: date).year
    }

    private static func solarMonthDay(for date: Date, calendar: Calendar) -> String? {
        let components = calendar.dateComponents([.month, .day], from: date)
        guard let month = components.month, let day = components.day else { return nil }
        return String(format: "%02d%02d", month, day)
    }

    private static func solarMonthWeekdayKey(for date: Date, calendar: Calendar) -> String? {
        let components = calendar.dateComponents([.month, .weekdayOrdinal, .weekday], from: date)
        guard let month = components.month,
              let weekdayOrdinal = components.weekdayOrdinal,
              let weekday = components.weekday
        else {
            return nil
        }

        return String(format: "%02d%d%d", month, weekdayOrdinal, weekday)
    }

    private static func isInvalidNextWeekday(for date: Date, calendar: Calendar) -> Bool {
        let components = calendar.dateComponents([.year, .month, .weekday, .weekdayOrdinal], from: date)
        guard let year = components.year,
              let month = components.month,
              let weekday = components.weekday,
              let weekdayOrdinal = components.weekdayOrdinal
        else {
            return false
        }

        let nextComponents = DateComponents(
            calendar: calendar,
            year: year,
            month: month,
            weekday: weekday,
            weekdayOrdinal: weekdayOrdinal + 1
        )
        return !nextComponents.isValidDate
    }

    private static func loadDictionary(resource: String) -> [String: String] {
        guard let url = Bundle.main.url(forResource: resource, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let dictionary = try? JSONDecoder().decode([String: String].self, from: data)
        else {
            return [:]
        }

        return dictionary
    }

    private static func loadArrayDictionary(resource: String) -> [String: [String]] {
        guard let url = Bundle.main.url(forResource: resource, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let dictionary = try? JSONDecoder().decode([String: [String]].self, from: data)
        else {
            return [:]
        }

        return dictionary
    }

    private static func loadSolarTerms() -> [String: [String]] {
        guard let url = Bundle.main.url(forResource: "calendar_solar_terms", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let terms = try? JSONDecoder().decode([String: [String]].self, from: data)
        else {
            return [:]
        }

        return terms
    }

    private static func unique(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.filter { seen.insert($0).inserted }
    }
}

private struct CalendarHeaderView: View {
    @Binding var displayedMonth: Date
    @State private var showsMonthPicker = false

    let locale: Locale
    let isPinned: Bool
    let onTogglePin: (() -> Void)?
    let onToday: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button {
                showsMonthPicker = true
            } label: {
                HStack(spacing: 4) {
                    Text(displayedMonth, format: .dateTime.locale(locale).year().month(.wide))
                        .font(.title2)
                        .fontWeight(.semibold)
                    Image(systemName: "chevron.down")
                        .font(.caption)
                }
                .foregroundStyle(.red)
            }
            .buttonStyle(CalendarMonthButtonStyle(isExpanded: showsMonthPicker))
            .focusable(false)
            .help(L10n.t("calendar.choose_month"))
            .popover(isPresented: $showsMonthPicker, arrowEdge: .bottom) {
                CalendarMonthPickerView(date: displayedMonth, locale: locale) { date in
                    displayedMonth = date
                    showsMonthPicker = false
                }
            }

            Spacer()

            if let onTogglePin {
                Button(action: onTogglePin) {
                    Image(systemName: isPinned ? "pin.fill" : "pin")
                        .foregroundStyle(isPinned ? Color.accentColor : .secondary)
                }
                .buttonStyle(.plain)
                .focusable(false)
                .help(L10n.t(isPinned ? "calendar.unpin" : "calendar.pin"))
                .accessibilityLabel(L10n.t(isPinned ? "calendar.unpin" : "calendar.pin"))
            }

            Button(action: previousMonth) {
                Label(L10n.t("calendar.previous_month"), systemImage: "chevron.left")
            }
            .labelStyle(.iconOnly)
            .help(L10n.t("calendar.previous_month"))

            Button(action: onToday) {
                Text(L10n.t("calendar.today"))
            }

            Button(action: nextMonth) {
                Label(L10n.t("calendar.next_month"), systemImage: "chevron.right")
            }
            .labelStyle(.iconOnly)
            .help(L10n.t("calendar.next_month"))
        }
    }

    private func previousMonth() {
        displayedMonth = Calendar.current.date(byAdding: .month, value: -1, to: displayedMonth) ?? displayedMonth
    }

    private func nextMonth() {
        displayedMonth = Calendar.current.date(byAdding: .month, value: 1, to: displayedMonth) ?? displayedMonth
    }
}

private struct CalendarMonthButtonStyle: ButtonStyle {
    let isExpanded: Bool
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.red.opacity(configuration.isPressed ? 0.14 : (isHovered || isExpanded ? 0.08 : 0)))
            }
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .onHover { isHovered = $0 }
            .animation(.easeOut(duration: 0.15), value: isHovered)
            .animation(.easeOut(duration: 0.15), value: isExpanded)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

private struct CalendarDayCell: View {
    let date: Date
    let displayedMonth: Date
    let selectedDate: Date
    let calendar: Calendar
    let locale: Locale
    let showsLunar: Bool
    let hasTasks: Bool

    var body: some View {
        let isCurrentMonth = calendar.isDate(date, equalTo: displayedMonth, toGranularity: .month)
        let isToday = calendar.isDateInToday(date)
        let isSelected = calendar.isDate(date, inSameDayAs: selectedDate)
        let holidayStatus = CalendarHolidayStore.status(for: date, calendar: calendar)
        let textColor = primaryTextColor(isCurrentMonth: isCurrentMonth, holidayStatus: holidayStatus)
        let secondaryColor = secondaryTextColor(isCurrentMonth: isCurrentMonth, holidayStatus: holidayStatus)

        ZStack(alignment: .topLeading) {
            holidayBackground(holidayStatus: holidayStatus, isSelected: isSelected)

            if !holidayStatus.isOrdinary {
                Text(holidayStatus.title)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(holidayStatus == .rest ? Color.red : Color.secondary)
                    .padding(.leading, 4)
                    .padding(.top, 3)
            }

            VStack(spacing: 3) {
                Text(date, format: .dateTime.locale(locale).day())
                    .font(.title3.monospacedDigit())
                    .fontWeight(isToday ? .semibold : .regular)
                    .foregroundStyle(textColor)

                if showsLunar {
                    Text(CalendarFestivalStore.displayText(for: date, calendar: calendar))
                        .font(.caption2)
                        .foregroundStyle(secondaryColor)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .overlay {
            RoundedRectangle(cornerRadius: 6)
                .stroke(isToday || isSelected ? Color.red : Color.clear, lineWidth: 1)
        }
        .overlay(alignment: .bottom) {
            Circle()
                .fill(isSelected ? Color.red : .accentColor)
                .frame(width: 3, height: 3)
                .opacity(hasTasks ? 1 : 0)
                .padding(.bottom, 2)
        }
        .contentShape(Rectangle())
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(hasTasks ? L10n.t("calendar.todo.has_tasks") : "")
    }

    private var isWeekend: Bool {
        calendar.isDateInWeekend(date)
    }

    private func holidayBackground(holidayStatus: CalendarHolidayStatus, isSelected: Bool) -> some View {
        let color: Color
        switch holidayStatus {
        case .rest:
            color = Color.red.opacity(0.12)
        case .work:
            color = Color.secondary.opacity(0.11)
        case .ordinary:
            color = isSelected ? Color.red.opacity(0.14) : Color.clear
        }

        return RoundedRectangle(cornerRadius: 6)
            .fill(isSelected ? Color.red.opacity(0.14) : color)
    }

    private func primaryTextColor(isCurrentMonth: Bool, holidayStatus: CalendarHolidayStatus) -> Color {
        if !isCurrentMonth {
            return Color.secondary.opacity(0.55)
        }

        if holidayStatus == .work {
            return .primary
        }

        if holidayStatus == .rest || isWeekend {
            return .red
        }

        return .primary
    }

    private func secondaryTextColor(isCurrentMonth: Bool, holidayStatus: CalendarHolidayStatus) -> Color {
        if !isCurrentMonth {
            return Color.secondary.opacity(0.45)
        }

        if holidayStatus == .work {
            return .secondary
        }

        if holidayStatus == .rest || isWeekend {
            return Color.red.opacity(0.85)
        }

        return .secondary
    }

    private var accessibilityLabel: String {
        DateFormatter.localizedString(from: date, dateStyle: .full, timeStyle: .none)
    }
}

private struct CalendarSettingsControls: View {
    @ObservedObject private var preferences = CalendarPreferencesStore.shared
    @ObservedObject private var localization = LocalizationManager.shared

    private var locale: Locale {
        Locale(identifier: localization.language.localeIdentifier)
    }

    private var appIconModeBinding: Binding<Bool> {
        Binding(
            get: { preferences.menuBarDisplayMode == .appIcon },
            set: { preferences.menuBarDisplayMode = $0 ? .appIcon : .calendar }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker(L10n.t("calendar.first_weekday"), selection: $preferences.firstWeekday) {
                Text(L10n.t("calendar.weekday_sunday")).tag(1)
                Text(L10n.t("calendar.weekday_monday")).tag(2)
            }
            .pickerStyle(.menu)

            Toggle(L10n.t("calendar.show_lunar"), isOn: $preferences.showLunar)
            Toggle(L10n.t("calendar.show_week_numbers"), isOn: $preferences.showWeekNumbers)
            Toggle(L10n.t("calendar.show_app_icon_in_menu_bar"), isOn: appIconModeBinding)

            HStack(alignment: .center, spacing: 16) {
                Text(L10n.t("calendar.menu_bar_style"))
                    .font(.body)

                HStack(alignment: .center, spacing: 18) {
                    ForEach(CalendarMenuBarIconStyle.allCases) { style in
                        CalendarMenuBarStyleButton(
                            style: style,
                            isSelected: preferences.menuBarIconStyle == style,
                            locale: locale
                        ) {
                            preferences.menuBarIconStyle = style
                        }
                    }
                }
            }
            .disabled(preferences.menuBarDisplayMode == .appIcon)
            .opacity(preferences.menuBarDisplayMode == .appIcon ? 0.55 : 1)
        }
    }
}

private struct CalendarMenuBarStyleButton: View {
    let style: CalendarMenuBarIconStyle
    let isSelected: Bool
    let locale: Locale
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(nsImage: CalendarMenuBarIconRenderer.image(style: style, locale: locale))
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 30, height: 28)

                RoundedRectangle(cornerRadius: 2)
                    .fill(isSelected ? Color.red : Color.clear)
                    .frame(width: 36, height: 3)
            }
            .frame(width: 48, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(style.title)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

enum LunarCalendarText {
    private static let months = ["正月", "二月", "三月", "四月", "五月", "六月", "七月", "八月", "九月", "十月", "冬月", "腊月"]
    private static let days = [
        "初一", "初二", "初三", "初四", "初五", "初六", "初七", "初八", "初九", "初十",
        "十一", "十二", "十三", "十四", "十五", "十六", "十七", "十八", "十九", "二十",
        "廿一", "廿二", "廿三", "廿四", "廿五", "廿六", "廿七", "廿八", "廿九", "三十"
    ]

    static func month(for date: Date) -> String {
        let components = Calendar(identifier: .chinese).dateComponents([.month], from: date)
        guard let month = components.month, months.indices.contains(month - 1) else { return "" }
        return months[month - 1]
    }

    static func day(for date: Date) -> String {
        let components = Calendar(identifier: .chinese).dateComponents([.day], from: date)
        guard let day = components.day, days.indices.contains(day - 1) else { return "" }
        return days[day - 1]
    }

    static func monthDay(for date: Date) -> String {
        "\(month(for: date))\(day(for: date))"
    }
}

@MainActor
final class CalendarMenuBarController: NSObject, NSPopoverDelegate {
    private let statusItem: NSStatusItem
    private let contextMenu: NSMenu
    private let popover = NSPopover()
    private let preferences = CalendarPreferencesStore.shared
    private var eventMonitor: Any?
    private var localEventMonitor: Any?
    private let almanacPresentation = CalendarAlmanacPresentation()
    private var isPinned = false
    private var cancellables = Set<AnyCancellable>()
    private var timer: Timer?

    init(statusItem: NSStatusItem, contextMenu: NSMenu) {
        self.statusItem = statusItem
        self.contextMenu = contextMenu
        super.init()
        configureStatusItem()
        configurePopover()
        observeChanges()
        refreshStatusItem()
        scheduleTimer()
    }

    deinit {
        if let eventMonitor {
            NSEvent.removeMonitor(eventMonitor)
        }
        if let localEventMonitor { NSEvent.removeMonitor(localEventMonitor) }
        timer?.invalidate()
    }

    func showCalendarWindow() {
        CalendarWindowController.shared.show()
    }

    func refreshStatusItem() {
        guard let button = statusItem.button else { return }
        statusItem.length = preferences.menuBarDisplayMode == .appIcon ? NSStatusItem.squareLength : 28
        button.title = ""
        button.image = CalendarMenuBarIconRenderer.image(
            displayMode: preferences.menuBarDisplayMode,
            style: preferences.menuBarIconStyle,
            locale: Locale(identifier: LocalizationManager.shared.language.localeIdentifier)
        )
        button.imagePosition = .imageOnly
        button.attributedTitle = NSAttributedString()
        button.isEnabled = true
        button.appearsDisabled = false
        button.alphaValue = 1
        button.toolTip = L10n.t("calendar.menu_bar_tooltip")
        button.identifier = NSUserInterfaceItemIdentifier(MenuBarStatusItemIdentity.accessibilityIdentifier)
        button.setAccessibilityLabel(MenuBarStatusItemIdentity.accessibilityLabel)
        button.setAccessibilityIdentifier(MenuBarStatusItemIdentity.accessibilityIdentifier)
    }

    func closeTransientUI() {
        closePopover()
        statusItem.menu = nil
    }

    private func configureStatusItem() {
        guard let button = statusItem.button else { return }
        statusItem.menu = nil
        button.target = self
        button.action = #selector(handleStatusItemClick)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.toolTip = L10n.t("calendar.menu_bar_tooltip")
        button.identifier = NSUserInterfaceItemIdentifier(MenuBarStatusItemIdentity.accessibilityIdentifier)
        button.setAccessibilityLabel(MenuBarStatusItemIdentity.accessibilityLabel)
        button.setAccessibilityIdentifier(MenuBarStatusItemIdentity.accessibilityIdentifier)
    }

    private func configurePopover() {
        popover.behavior = .transient
        popover.delegate = self
        installPopoverContent()
    }

    private func installPopoverContent() {
        let controller = NSHostingController(rootView: CalendarFeatureView(
            onPinChanged: { [weak self] pinned in
                guard let self else { return }
                self.isPinned = pinned
                self.updatePopoverBehavior()
            },
            onOpenTodo: { [weak self] in
                self?.closePopover()
                TodoWindowController.shared.show()
            },
            almanacPresentation: almanacPresentation,
            onAlmanacVisibilityChanged: { [weak self] _ in
                self?.updatePopoverBehavior()
            }
        ))
        // Follow intrinsic height changes when switching between empty and
        // populated dates instead of retaining the initial popover height.
        controller.sizingOptions = [.preferredContentSize]
        popover.contentViewController = controller

        // Measure the SwiftUI hierarchy at the popover's fixed width so its
        // height follows the actual content (including the optional lunar line).
        controller.view.setFrameSize(NSSize(width: 430, height: 1))
        controller.view.layoutSubtreeIfNeeded()
        let measuredHeight = max(controller.view.fittingSize.height, 1)
        popover.contentSize = NSSize(width: 430, height: measuredHeight)
    }

    private func observeChanges() {
        LocalizationManager.shared.$language
            .sink { [weak self] _ in
                self?.refreshStatusItem()
            }
            .store(in: &cancellables)

        preferences.objectWillChange
            .sink { [weak self] _ in
                Task { @MainActor in
                    self?.refreshStatusItem()
                }
            }
            .store(in: &cancellables)
    }

    private func scheduleTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshStatusItem()
            }
        }
    }

    @objc private func handleStatusItemClick(_ sender: Any?) {
        guard let event = NSApp.currentEvent else { return }
        if event.type == .rightMouseUp {
            showContextMenu(sender)
        } else {
            togglePopover(sender)
        }
    }

    private func togglePopover(_ sender: Any?) {
        popover.isShown ? closePopover() : showPopover(sender)
    }

    private func showPopover(_ sender: Any?) {
        guard let button = sender as? NSStatusBarButton else { return }
        isPinned = false
        popover.behavior = .transient
        installPopoverContent()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.becomeKey()
        startEventMonitor()
    }

    private func showContextMenu(_ sender: Any?) {
        closePopover()
        statusItem.menu = contextMenu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    private func closePopover() {
        isPinned = false
        almanacPresentation.isPresented = false
        popover.close()
        popover.behavior = .transient
        stopEventMonitor()
    }

    func popoverDidClose(_ notification: Notification) {
        almanacPresentation.isPresented = false
        stopEventMonitor()
    }

    private func updatePopoverBehavior() {
        popover.behavior = isPinned || almanacPresentation.isPresented ? .applicationDefined : .transient
    }

    private func startEventMonitor() {
        stopEventMonitor()
        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.isPinned else { return }
                self.closePopover()
            }
        }
        localEventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, !self.isPinned, self.almanacPresentation.isPresented else { return event }
            // The status button's mouseUp action owns toggling. Closing on its
            // mouseDown would let that action immediately reopen the calendar.
            if event.window === self.statusItem.button?.window { return event }
            let root = self.popover.contentViewController?.view.window
            var window = event.window
            while let current = window {
                if current === root { return event }
                window = current.parent
            }
            self.closePopover()
            return event
        }
    }

    private func stopEventMonitor() {
        if let eventMonitor { NSEvent.removeMonitor(eventMonitor) }
        self.eventMonitor = nil
        if let localEventMonitor { NSEvent.removeMonitor(localEventMonitor) }
        localEventMonitor = nil
    }
}

@MainActor
enum CalendarMenuBarIconRenderer {
    static func image(displayMode: CalendarMenuBarDisplayMode, style: CalendarMenuBarIconStyle, locale: Locale) -> NSImage {
        switch displayMode {
        case .calendar:
            return image(style: style, locale: locale)
        case .appIcon:
            return appIconImage()
        }
    }

    static func image(style: CalendarMenuBarIconStyle, locale: Locale) -> NSImage {
        let date = Date()
        let title: String
        let subtitle: String

        switch style {
        case .dayOnly:
            return drawSingleLineIcon(dayTitle(for: date))
        case .monthDay:
            title = monthTitle(for: date, locale: locale)
            subtitle = dayTitle(for: date)
        case .weekdayDay:
            title = weekdayTitle(for: date, locale: locale)
            subtitle = dayTitle(for: date)
        case .lunarMonthDay:
            title = LunarCalendarText.month(for: date)
            subtitle = LunarCalendarText.day(for: date)
        }

        return drawTwoLineIcon(title: title, subtitle: subtitle)
    }

    private static func appIconImage() -> NSImage {
        let sourceImage = NSImage(named: "AppIcon")
            ?? Bundle.main.url(forResource: "AppIcon", withExtension: "icns").flatMap(NSImage.init(contentsOf:))
            ?? statusBarFallbackIcon()
        let image = (sourceImage.copy() as? NSImage) ?? sourceImage
        image.size = NSSize(width: 18, height: 18)
        image.isTemplate = false
        return image
    }

    private static func statusBarFallbackIcon() -> NSImage {
        if let image = NSImage(systemSymbolName: "app.fill", accessibilityDescription: "xxMac") {
            image.size = NSSize(width: 18, height: 18)
            image.isTemplate = true
            return image
        }

        return drawStatusBarGlyphIcon()
    }

    private static func drawStatusBarGlyphIcon() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.labelColor.setFill()
            NSBezierPath(roundedRect: rect.insetBy(dx: 2, dy: 2), xRadius: 4, yRadius: 4).fill()
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func weekdayTitle(for date: Date, locale: Locale) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.setLocalizedDateFormatFromTemplate("EEE")
        return formatter.string(from: date)
    }

    private static func monthTitle(for date: Date, locale: Locale) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.setLocalizedDateFormatFromTemplate("MMM")
        return formatter.string(from: date)
    }

    private static func dayTitle(for date: Date) -> String {
        String(Calendar.current.component(.day, from: date))
    }

    private static func drawTwoLineIcon(title: String, subtitle: String) -> NSImage {
        let size = NSSize(width: 24, height: 22)
        return rasterizedIcon(size: size) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: 2.5, yRadius: 2.5).fill()

            // Titles can contain Chinese weekdays and lunar dates; use the
            // regular system font cascade rather than a Latin monospaced font.
            let titleFont = NSFont.systemFont(ofSize: 9, weight: .bold)
            let subtitleFont = NSFont.systemFont(ofSize: 10, weight: .bold)
            let titleAttributes: [NSAttributedString.Key: Any] = [.font: titleFont, .foregroundColor: NSColor.black]
            let subtitleAttributes: [NSAttributedString.Key: Any] = [.font: subtitleFont, .foregroundColor: NSColor.black]
            let titleString = NSAttributedString(string: title, attributes: titleAttributes)
            let subtitleString = NSAttributedString(string: subtitle, attributes: subtitleAttributes)
            let titleSize = titleString.size()
            let subtitleSize = subtitleString.size()

            NSGraphicsContext.current?.compositingOperation = .destinationOut
            titleString.draw(at: CGPoint(x: (rect.width - titleSize.width) / 2, y: 10.5))
            subtitleString.draw(at: CGPoint(x: (rect.width - subtitleSize.width) / 2, y: 1.3))
            NSGraphicsContext.current?.compositingOperation = .sourceOver
        }
    }

    private static func drawSingleLineIcon(_ title: String) -> NSImage {
        let size = NSSize(width: 24, height: 22)
        return rasterizedIcon(size: size) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect.insetBy(dx: 2.5, dy: 2.5), xRadius: 2.5, yRadius: 2.5).fill()

            let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .bold)
            let string = NSAttributedString(string: title, attributes: [.font: font, .foregroundColor: NSColor.black])
            let textSize = string.size()

            NSGraphicsContext.current?.compositingOperation = .destinationOut
            string.draw(at: CGPoint(x: (rect.width - textSize.width) / 2, y: (rect.height - textSize.height) / 2 - 0.5))
            NSGraphicsContext.current?.compositingOperation = .sourceOver
        }
    }

    /// Status-bar snapshots may redraw an NSCustomImageRep long after creation.
    /// Keep font resolution and text layout on the main actor, outside that redraw
    /// path (which raised an uncaught CoreText exception on macOS 26).
    private static func rasterizedIcon(size: NSSize, draw: (CGRect) -> Void) -> NSImage {
        let image = NSImage(size: size)
        image.isTemplate = true
        let scale = 2
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(size.width) * scale,
            pixelsHigh: Int(size.height) * scale,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ), let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
            return image
        }
        bitmap.size = size
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = context
        context.cgContext.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
        context.cgContext.clear(CGRect(origin: .zero, size: size))
        draw(CGRect(origin: .zero, size: size))
        image.addRepresentation(bitmap)
        return image
    }
}

@MainActor
final class CalendarWindowController {
    static let shared = CalendarWindowController()

    private var window: NSWindow?

    func show() {
        if window == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 460, height: 740),
                styleMask: [.titled, .closable, .resizable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            window.title = L10n.t("calendar.title")
            window.contentView = NSHostingView(rootView: CalendarFeatureView())
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }

        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
