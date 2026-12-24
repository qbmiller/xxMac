import SwiftUI

struct CalendarAlmanacSummary: View {
    let entry: CalendarAlmanacEntry?
    let isExpanded: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(L10n.t("calendar.almanac.title")).fontWeight(.medium)
                    Image(systemName: isExpanded ? "chevron.left" : "chevron.left.square")
                        .font(.caption2)
                }
                .foregroundStyle(.secondary)
                if let entry {
                    summaryLine("calendar.almanac.good", items: entry.good, color: .green)
                    summaryLine("calendar.almanac.bad", items: entry.bad, color: .red)
                } else {
                    Text(L10n.t("calendar.almanac.unavailable")).foregroundStyle(.secondary)
                }
            }
            .font(.caption)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .frame(width: 144, alignment: .leading)
            .background(Color.red.opacity(hovered || isExpanded ? 0.07 : 0),
                        in: RoundedRectangle(cornerRadius: 8))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .help(L10n.t("calendar.almanac.toggle"))
        .accessibilityLabel(L10n.t("calendar.almanac.toggle"))
    }

    private func summaryLine(_ key: String, items: [String], color: Color) -> some View {
        HStack(spacing: 5) {
            Text(L10n.t(key)).foregroundStyle(color)
            Text(items.isEmpty ? "—" : items.prefix(2).joined(separator: " ") + (items.count > 2 ? " …" : ""))
                .foregroundStyle(.primary)
        }
    }
}

struct CalendarAlmanacDetailView: View {
    let date: Date
    let calendar: Calendar
    let locale: Locale
    let entry: CalendarAlmanacEntry?
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(L10n.t("calendar.almanac.title")).font(.headline)
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 24, height: 24)
                        .background(.primary.opacity(0.06), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help(L10n.t("calendar.almanac.close"))
                .accessibilityLabel(L10n.t("calendar.almanac.close"))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)

            ScrollView {
                CalendarAlmanacContent(date: date, calendar: calendar, locale: locale, entry: entry)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 14)
            }
            .id(calendar.startOfDay(for: date))
        }
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(.primary.opacity(0.08), lineWidth: 0.5)
                .allowsHitTesting(false)
        }
    }
}

struct CalendarAlmanacContent: View {
    let date: Date
    let calendar: Calendar
    let locale: Locale
    let entry: CalendarAlmanacEntry?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            dateCard

            if let entry {
                activities("calendar.almanac.good", items: entry.good, color: .blue)
                activities("calendar.almanac.bad", items: entry.bad, color: .red)
                factsCard(entry)
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    Text(L10n.t("calendar.almanac.unavailable")).font(.subheadline.weight(.medium))
                    Text(L10n.t("calendar.almanac.range")).font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
            }

            Text(L10n.t("calendar.almanac.source"))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .padding(.leading, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var dateCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                Text(calendar.component(.day, from: date), format: .number)
                    .font(.system(size: 50, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    if let entry {
                        Text(L10n.f("calendar.lunar_format", entry.lunar))
                            .font(.title3.weight(.semibold))
                    }
                    Text(date, format: Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
                        .year().month().day().weekday(.wide))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
            }

            if let entry {
                Divider()
                HStack(spacing: 6) {
                    Text(L10n.f("calendar.almanac.zodiac_year", entry.zodiac))
                        .fontWeight(.semibold)
                    Text(entry.pillars)
                        .foregroundStyle(.secondary)
                }
                .font(.subheadline)

                HStack(spacing: 8) {
                    Label(entry.clash, systemImage: "arrow.left.and.right")
                    if entry.solarTerm != "无", !entry.solarTerm.isEmpty {
                        Label(entry.solarTerm, systemImage: "sun.max")
                    }
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.orange.opacity(0.11), in: RoundedRectangle(cornerRadius: 12))
    }

    private func activities(_ key: String, items: [String], color: Color) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(L10n.t(key))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 27, height: 27)
                .background(color.opacity(0.15), in: Circle())

            CalendarAlmanacActivityLayout {
                ForEach(Array((items.isEmpty ? ["—"] : items).enumerated()), id: \.offset) { _, item in
                    Text(item)
                        .font(.subheadline)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(color.opacity(0.07), in: RoundedRectangle(cornerRadius: 5))
                        .fixedSize()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 2)
        }
        .padding(10)
        .background(color.opacity(0.065), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }

    private func factsCard(_ entry: CalendarAlmanacEntry) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                fact("calendar.almanac.god", text: "\(entry.god) · \(entry.quality)")
                fact("calendar.almanac.officer", text: entry.officer)
                fact("calendar.almanac.nayin", text: entry.nayin)
            }
            Divider()
            fact("calendar.almanac.good_gods", text: entry.goodGods.joined(separator: " "))
            fact("calendar.almanac.bad_gods", text: entry.badGods.joined(separator: " "))
            fact("calendar.almanac.level", text: entry.level)
            fact("calendar.almanac.peng", text: entry.peng.replacingOccurrences(of: ",", with: "\n"))
        }
        .padding(14)
        .background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
    }

    private func fact(_ key: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L10n.t(key)).font(.caption).foregroundStyle(.secondary)
            Text(text.isEmpty ? "—" : text).font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Keep each traditional activity together instead of splitting a two-character word.
private struct CalendarAlmanacActivityLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(subviews, width: proposal.width ?? 240).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let layout = arrange(subviews, width: bounds.width)
        for (index, point) in layout.positions.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y),
                                 proposal: .unspecified)
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (size: CGSize, positions: [CGPoint]) {
        var positions: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                x = 0
                y += rowHeight + 4
                rowHeight = 0
            }
            positions.append(CGPoint(x: x, y: y))
            x += size.width + 4
            rowHeight = max(rowHeight, size.height)
        }
        return (CGSize(width: width, height: y + rowHeight), positions)
    }
}
