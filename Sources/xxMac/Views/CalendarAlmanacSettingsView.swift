import SwiftUI

struct CalendarAlmanacSettingsView: View {
    @Binding var date: Date
    @ObservedObject private var localization = LocalizationManager.shared

    private var locale: Locale {
        Locale(identifier: localization.language.localeIdentifier)
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        return calendar
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                DatePicker(L10n.t("calendar.almanac.date"), selection: $date, displayedComponents: .date)
                    .labelsHidden()
                    .environment(\.locale, locale)
                    .environment(\.calendar, calendar)

                Spacer()

                dayButton(-1, icon: "chevron.left", label: "calendar.almanac.previous_day")
                Button(L10n.t("calendar.today")) { date = Date() }
                    .disabled(calendar.isDateInToday(date))
                dayButton(1, icon: "chevron.right", label: "calendar.almanac.next_day")
            }

            CalendarAlmanacContent(
                date: date,
                calendar: calendar,
                locale: locale,
                entry: CalendarAlmanacStore.shared.entry(for: date, calendar: calendar)
            )
        }
        .frame(maxWidth: 760)
        .frame(maxWidth: .infinity)
    }

    private func dayButton(_ offset: Int, icon: String, label: String) -> some View {
        Button {
            if let next = calendar.date(byAdding: .day, value: offset, to: date) {
                date = next
            }
        } label: {
            Image(systemName: icon)
        }
        .accessibilityLabel(L10n.t(label))
        .help(L10n.t(label))
    }
}
