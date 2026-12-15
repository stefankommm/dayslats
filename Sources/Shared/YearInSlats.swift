import SwiftUI
import WidgetKit

// MARK: Year in slats
//
// The current calendar year as 365 (or 366) vertical slats in a dense weekly
// grid, in Dayslats' slat language. Past days are dimmed, today stands out as
// a taller high-contrast slat, future days are neutral, and days carrying an
// event take that event's colour.
//
// Shared by the Year in slats widget (medium and large) and the compact preview
// in the app's widget shelf.

enum YearInSlats {
    /// Where a tap on the Year in slats widget leads: opens Dayslats.
    static let link = URL(string: "dayslats://")!

    /// Adapts an event's colour for a slat sitting on a plain widget ground.
    /// Ink on a dark ground and Fog on a light ground would otherwise disappear
    /// or blend into the neutral slats, so Ink is lifted in dark mode, Fog is
    /// shaded in light mode (and softened slightly in dark mode so Today stays
    /// the sole pure-white slat), and very dark saturated hues get a gentle lift
    /// in dark mode.
    static func slatColor(hex: String, scheme: ColorScheme, fullColor: Bool) -> Color {
        guard fullColor else { return Color.primary.opacity(0.75) }
        let (r, g, b) = Color.rgb(hex)
        if scheme == .dark {
            if max(r, g, b) < 0.2 {
                return Color(
                    .sRGB,
                    red: r + (1 - r) * 0.58,
                    green: g + (1 - g) * 0.58,
                    blue: b + (1 - b) * 0.60)
            }
            if min(r, g, b) > 0.8 {
                return Color(.sRGB, red: r * 0.84, green: g * 0.85, blue: b * 0.87)
            }
            let lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
            if lum < 0.34, max(r, g, b) < 0.7 {
                return Color(
                    .sRGB,
                    red: r + (1 - r) * 0.18,
                    green: g + (1 - g) * 0.18,
                    blue: b + (1 - b) * 0.18)
            }
            return Color(hex: hex)
        }
        if min(r, g, b) > 0.8 {
            return Color(.sRGB, red: r * 0.54, green: g * 0.55, blue: b * 0.58)
        }
        return Color(hex: hex)
    }
}

/// Precomputed layout and event markings for one calendar year.
struct YearCalendar {
    struct MonthMark: Identifiable {
        let month: Int
        let initial: String
        let column: Int
        var id: Int { month }
    }

    struct Upcoming: Identifiable {
        let event: CountdownEvent
        let date: Date
        let dayIndex: Int
        let daysUntil: Int
        var id: UUID { event.id }
    }

    let year: Int
    let yearLabel: String
    let totalDays: Int
    /// Zero-based day index of `now` within the year (0 = 1 January).
    let todayIndex: Int
    /// Whole calendar days remaining in the year after today.
    let daysLeft: Int
    /// Row index (0..<7) of 1 January, aligned to the calendar's first weekday.
    let lead: Int
    /// Number of week columns (53, or 54 in a leap year starting on the last weekday).
    let columns: Int
    /// 1...12 month number of `now`.
    let todayMonth: Int
    let months: [MonthMark]
    /// Event hex colour for each day of the year, or nil for an unmarked day.
    let dayColorHex: [String?]
    /// Up to four upcoming countdowns falling in the remainder of this year,
    /// soonest first, for the Large widget legend.
    let upcoming: [Upcoming]

    init(events: [CountdownEvent], at now: Date, calendar cal: Calendar = .current) {
        let today = cal.startOfDay(for: now)
        let year = cal.component(.year, from: today)
        let jan1 = cal.date(from: DateComponents(year: year, month: 1, day: 1)) ?? today
        let nextJan1 = cal.date(from: DateComponents(year: year + 1, month: 1, day: 1)) ?? cal.dayAfter(today)
        let total = max(1, cal.dateComponents([.day], from: jan1, to: nextJan1).day ?? 365)
        let todayIdx = min(total - 1, max(0, cal.dateComponents([.day], from: jan1, to: today).day ?? 0))

        self.year = year
        self.yearLabel = jan1.formatted(.dateTime.year())
        self.totalDays = total
        self.todayIndex = todayIdx
        self.daysLeft = max(0, total - 1 - todayIdx)
        self.todayMonth = cal.component(.month, from: today)

        let jan1Weekday = cal.component(.weekday, from: jan1)
        let lead = (jan1Weekday - cal.firstWeekday + 7) % 7
        self.lead = lead
        self.columns = (lead + total + 6) / 7

        let symbols = cal.veryShortStandaloneMonthSymbols.count == 12
            ? cal.veryShortStandaloneMonthSymbols
            : cal.veryShortMonthSymbols
        self.months = (1...12).compactMap { month in
            guard let first = cal.date(from: DateComponents(year: year, month: month, day: 1)) else { return nil }
            let day = cal.dateComponents([.day], from: jan1, to: first).day ?? 0
            let col = (lead + day) / 7
            let initial = month - 1 < symbols.count ? symbols[month - 1] : "\(month)"
            return MonthMark(month: month, initial: initial, column: col)
        }

        // Priority for days where more than one event falls on the same date:
        // specific one-off dates take precedence over frequent repeating ones
        // so a weekly repeat does not hide a milestone or deadline.
        func priority(of event: CountdownEvent) -> Int {
            if event.isCountUp { return 3 }
            if let period = event.period {
                return (period == .year || period == .quarter) ? 2 : 1
            }
            guard let recurrence = event.recurrence else { return 4 }
            switch recurrence.unit {
            case .year: return 3
            case .month: return 2
            // Every two weeks or less often ranks with a monthly repeat:
            // 14 days, whether counted in weeks or in days.
            case .week: return recurrence.count >= 2 ? 2 : 1
            case .day: return recurrence.count >= 14 ? 2 : 1
            }
        }

        struct Candidate {
            let hex: String
            let priority: Int
            let pinOrder: Int
            let sortDate: Date
            let id: String
        }

        func outranks(_ lhs: Candidate, _ rhs: Candidate) -> Bool {
            if lhs.priority != rhs.priority { return lhs.priority > rhs.priority }
            if lhs.pinOrder != rhs.pinOrder { return lhs.pinOrder < rhs.pinOrder }
            if lhs.sortDate != rhs.sortDate { return lhs.sortDate < rhs.sortDate }
            return lhs.id < rhs.id
        }

        var winners = Array<Candidate?>(repeating: nil, count: total)
        func mark(_ date: Date, with event: CountdownEvent) {
            let day = cal.startOfDay(for: date)
            guard day >= jan1, day < nextJan1 else { return }
            let idx = cal.dateComponents([.day], from: jan1, to: day).day ?? -1
            guard idx >= 0, idx < total else { return }
            let candidate = Candidate(
                hex: event.colorHex,
                priority: priority(of: event),
                pinOrder: event.pinOrder ?? Int.max,
                sortDate: event.isCountUp ? event.start : event.end,
                id: event.id.uuidString)
            if let existing = winners[idx], !outranks(candidate, existing) { return }
            winners[idx] = candidate
        }

        var upcomingList: [Upcoming] = []

        for stored in events {
            if stored.isCountUp {
                mark(stored.start, with: stored)
                continue
            }

            if let period = stored.period {
                var cursor = jan1
                for _ in 0..<400 {
                    guard cursor < nextJan1 else { break }
                    let round = period.interval(containing: cursor)
                    let target = cal.startOfDay(for: round.end.addingTimeInterval(-1))
                    mark(target, with: stored)
                    guard round.end > cursor else { break }
                    cursor = round.end
                }
            } else if stored.recurrence != nil {
                var current = stored.resolved(at: jan1).end
                for _ in 0..<400 {
                    let day = cal.startOfDay(for: current)
                    guard day < nextJan1 else { break }
                    mark(day, with: stored)
                    let next = stored.resolved(at: cal.dayAfter(current)).end
                    guard next > current else { break }
                    current = next
                }
            } else {
                mark(stored.end, with: stored)
            }

            // Legend collects the next upcoming occurrence of each countdown
            // falling in the remainder of this calendar year.
            let resolved = stored.resolved(at: now)
            if !resolved.isFinished(at: now) {
                let target = cal.startOfDay(for: resolved.end)
                if target >= today, target < nextJan1 {
                    let idx = cal.dateComponents([.day], from: jan1, to: target).day ?? todayIdx
                    upcomingList.append(Upcoming(
                        event: resolved,
                        date: target,
                        dayIndex: idx,
                        daysUntil: max(0, idx - todayIdx)))
                }
            }
        }

        self.dayColorHex = winners.map { $0?.hex }
        self.upcoming = Array(
            upcomingList
                .sorted { a, b in
                    if a.daysUntil != b.daysUntil { return a.daysUntil < b.daysUntil }
                    if a.event.end != b.event.end { return a.event.end < b.event.end }
                    if a.event.displayTitle != b.event.displayTitle { return a.event.displayTitle < b.event.displayTitle }
                    return a.id.uuidString < b.id.uuidString
                }
                .prefix(4))
    }

    func column(for dayIndex: Int) -> Int { (lead + dayIndex) / 7 }
    func row(for dayIndex: Int) -> Int { (lead + dayIndex) % 7 }
}

// MARK: Grid shape

/// Draws a set of day indices as vertical slats in one vector path, so 365 days
/// render in a handful of shapes rather than 365 SwiftUI views.
private struct YearSlatBatch: Shape {
    let lead: Int
    let columns: Int
    let days: [Int]
    let topInset: CGFloat

    func path(in rect: CGRect) -> Path {
        let metrics = YearGridMetrics(size: rect.size, columns: columns, topInset: topInset)
        var path = Path()
        for day in days {
            let slot = lead + day
            let col = slot / 7
            let row = slot % 7
            let x = CGFloat(col) * metrics.colStep
            let y = metrics.gridTop + CGFloat(row) * metrics.rowStep
            path.addRect(CGRect(x: x, y: y, width: metrics.slatWidth, height: metrics.slatHeight))
        }
        return path
    }
}

/// Downward-pointing triangular marker above Today's week column.
private struct TodayCaret: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct YearGridMetrics {
    let slatWidth: CGFloat
    let colStep: CGFloat
    let slatHeight: CGFloat
    let rowStep: CGFloat
    let todayBump: CGFloat
    let gridTop: CGFloat

    init(size: CGSize, columns: Int, topInset: CGFloat = 0) {
        let cols = max(1, columns)
        let colGap: CGFloat = size.width / CGFloat(cols) >= 5.0 ? 1.5 : 1.0
        slatWidth = max(1.5, (size.width - colGap * CGFloat(cols - 1)) / CGFloat(cols))
        colStep = slatWidth + colGap

        let available = max(14, size.height - topInset)
        let rowGap: CGFloat = available >= 120 ? 4.25 : available >= 64 ? 3.25 : 1.5
        todayBump = available >= 64 ? 2.0 : 0.85
        let innerHeight = max(7, available - todayBump * 2)
        slatHeight = max(2, (innerHeight - rowGap * 6) / 7)
        rowStep = slatHeight + rowGap
        gridTop = topInset + todayBump
    }
}

/// The 7-row × 53-column grid of vertical slats for the year.
struct YearSlatsGrid: View {
    let calendar: YearCalendar
    var compact = false

    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        let fullColor = renderingMode == .fullColor
        let groups = groupedDays()
        let markerBand: CGFloat = compact ? 5 : 6.5

        GeometryReader { geo in
            let metrics = YearGridMetrics(size: geo.size, columns: calendar.columns, topInset: markerBand)
            let todayCol = calendar.column(for: calendar.todayIndex)
            let todayRow = calendar.row(for: calendar.todayIndex)
            let todayX = CGFloat(todayCol) * metrics.colStep
            let todayCenterX = todayX + metrics.slatWidth / 2
            let todayY = metrics.gridTop + CGFloat(todayRow) * metrics.rowStep - metrics.todayBump
            let todayH = metrics.slatHeight + metrics.todayBump * 2
            let todayW = metrics.slatWidth + (compact ? 1.0 : 1.4)
            let todayOffsetX = todayCenterX - todayW / 2
            let strokeWidth: CGFloat = compact ? 1.1 : 1.5
            let caretW: CGFloat = compact ? 4.0 : 5.0
            let caretH: CGFloat = compact ? 2.5 : 3.2

            ZStack(alignment: .topLeading) {
                // Past neutral days: clearly dimmed so spent time recedes.
                if !groups.pastNeutral.isEmpty {
                    YearSlatBatch(lead: calendar.lead, columns: calendar.columns, days: groups.pastNeutral, topInset: markerBand)
                        .fill(Color.primary.opacity(scheme == .dark ? 0.065 : 0.085))
                }
                // Future neutral days: crisp calm neutral slats for days left.
                if !groups.futureNeutral.isEmpty {
                    YearSlatBatch(lead: calendar.lead, columns: calendar.columns, days: groups.futureNeutral, topInset: markerBand)
                        .fill(Color.primary.opacity(scheme == .dark ? 0.32 : 0.25))
                }
                // Past event days: retain event colour, gently calmed.
                ForEach(groups.pastEvents, id: \.hex) { group in
                    YearSlatBatch(lead: calendar.lead, columns: calendar.columns, days: group.days, topInset: markerBand)
                        .fill(YearInSlats.slatColor(hex: group.hex, scheme: scheme, fullColor: fullColor))
                        .opacity(fullColor ? (scheme == .dark ? 0.52 : 0.58) : 0.42)
                        .widgetAccentable()
                }
                // Upcoming event days: full event colour.
                ForEach(groups.futureEvents, id: \.hex) { group in
                    YearSlatBatch(lead: calendar.lead, columns: calendar.columns, days: group.days, topInset: markerBand)
                        .fill(YearInSlats.slatColor(hex: group.hex, scheme: scheme, fullColor: fullColor))
                        .widgetAccentable()
                }

                // Small caret above Today's week column so Today reads at a glance.
                TodayCaret()
                    .fill(Color.primary)
                    .frame(width: caretW, height: caretH)
                    .offset(x: todayCenterX - caretW / 2, y: 0.5)
                    .widgetAccentable()

                // Today: the only hollow-outlined, taller slat on the grid —
                // impossible to mistake for an Ink, Fog or grey event slat.
                // If an event also falls on Today, its colour fills the inside.
                ZStack {
                    if let todayHex = calendar.dayColorHex[calendar.todayIndex] {
                        Rectangle()
                            .fill(YearInSlats.slatColor(hex: todayHex, scheme: scheme, fullColor: fullColor))
                            .padding(strokeWidth)
                    }
                    Rectangle()
                        .strokeBorder(Color.primary, lineWidth: strokeWidth)
                }
                .frame(width: todayW, height: todayH)
                .offset(x: todayOffsetX, y: todayY)
                .widgetAccentable()
            }
        }
        // Time runs left to right in every language, as on the cards' slats.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private struct ColorGroup {
        let hex: String
        let days: [Int]
    }

    private struct Batches {
        var pastNeutral: [Int] = []
        var futureNeutral: [Int] = []
        var pastEvents: [ColorGroup] = []
        var futureEvents: [ColorGroup] = []
    }

    private func groupedDays() -> Batches {
        var result = Batches()
        var pastByHex: [String: [Int]] = [:]
        var futureByHex: [String: [Int]] = [:]

        for day in 0..<calendar.totalDays where day != calendar.todayIndex {
            let isPast = day < calendar.todayIndex
            if let hex = calendar.dayColorHex[day] {
                if isPast { pastByHex[hex, default: []].append(day) }
                else { futureByHex[hex, default: []].append(day) }
            } else {
                if isPast { result.pastNeutral.append(day) }
                else { result.futureNeutral.append(day) }
            }
        }

        result.pastEvents = pastByHex.keys.sorted().map { ColorGroup(hex: $0, days: pastByHex[$0]!) }
        result.futureEvents = futureByHex.keys.sorted().map { ColorGroup(hex: $0, days: futureByHex[$0]!) }
        return result
    }
}

// MARK: Widget view

/// The Year in slats widget content for systemMedium and systemLarge.
struct YearInSlatsView: View {
    /// Stored (unresolved) events so repeating occurrences across the whole
    /// year are computed from their original anchor dates.
    let events: [CountdownEvent]
    let now: Date
    var large = false

    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        let yearCal = YearCalendar(events: events, at: now)
        VStack(alignment: .leading, spacing: 0) {
            header(yearCal)
            if large {
                monthAxis(yearCal)
                    .padding(.top, 8)
                    .padding(.bottom, 2)
                YearSlatsGrid(calendar: yearCal)
                    .frame(height: 148)
                Rectangle()
                    .fill(Color.primary.opacity(0.09))
                    .frame(height: 1)
                    .padding(.top, 11)
                    .padding(.bottom, 10)
                legend(yearCal)
                Spacer(minLength: 0)
            } else {
                YearSlatsGrid(calendar: yearCal)
                    .padding(.top, 5)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenSummary(yearCal))
    }

    private func header(_ yearCal: YearCalendar) -> some View {
        let yearSize: CGFloat = large ? 28 : 24
        let countSize: CGFloat = large ? 22 : 20
        let daysText = yearCal.daysLeft.formatted(.number.grouping(.never))
        let unitText = Counted.text("headline.daysLeft", yearCal.daysLeft, one: "day left", other: "days left")

        return HStack(alignment: .lastTextBaseline, spacing: 6) {
            Text(yearCal.yearLabel)
                .font(Face.numeral(yearSize))
                .monospacedDigit()
            Spacer(minLength: 8)
            HStack(alignment: .lastTextBaseline, spacing: 4) {
                Text(daysText)
                    .font(Face.numeral(countSize))
                    .monospacedDigit()
                    .widgetAccentable()
                Text(unitText)
                    .font(Face.text(large ? 11.5 : 11))
                    .foregroundStyle(Color.primary.opacity(0.62))
            }
        }
        // DIN Condensed carries deep descender space below its numerals;
        // trimming on the shared row keeps every baseline aligned.
        .padding(.bottom, -yearSize * 0.2)
        .lineLimit(1)
    }

    private func monthAxis(_ yearCal: YearCalendar) -> some View {
        GeometryReader { geo in
            let metrics = YearGridMetrics(size: CGSize(width: geo.size.width, height: 144), columns: yearCal.columns)
            ZStack(alignment: .leading) {
                ForEach(yearCal.months) { mark in
                    let isCurrent = mark.month == yearCal.todayMonth
                    Text(mark.initial)
                        .font(isCurrent ? Face.title(9.5) : Face.text(9.5))
                        .foregroundStyle(Color.primary.opacity(isCurrent ? 0.95 : 0.48))
                        .fixedSize()
                        .offset(x: CGFloat(mark.column) * metrics.colStep)
                }
            }
        }
        .frame(height: 12)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func legend(_ yearCal: YearCalendar) -> some View {
        if yearCal.upcoming.isEmpty {
            Text(events.isEmpty ? "Add an event in Dayslats." : "No upcoming events left this year.")
                .font(Face.text(11.5))
                .foregroundStyle(Color.primary.opacity(0.55))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        } else {
            let fullColor = renderingMode == .fullColor
            VStack(alignment: .leading, spacing: 8) {
                ForEach(yearCal.upcoming) { item in
                    legendRow(item, fullColor: fullColor)
                }
            }
        }
    }

    private func legendRow(_ item: YearCalendar.Upcoming, fullColor: Bool) -> some View {
        let swatch = YearInSlats.slatColor(hex: item.event.colorHex, scheme: scheme, fullColor: fullColor)
        let dateText = CountdownEvent.shortDay(item.date, at: now, weekday: false)

        return HStack(alignment: .center, spacing: 8) {
            Rectangle()
                .fill(swatch)
                .frame(width: 4, height: 14)
                .widgetAccentable()
            HStack(spacing: 4) {
                Text(item.event.displayTitle)
                    .font(Face.title(12))
                    .lineLimit(1)
                if item.event.recurrence != nil {
                    Image(systemName: "repeat")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(Color.primary.opacity(0.48))
                }
            }
            Spacer(minLength: 8)
            Text(dateText)
                .font(Face.text(11))
                .foregroundStyle(Color.primary.opacity(0.55))
                .lineLimit(1)
                .fixedSize()
            legendCount(for: item)
                .frame(minWidth: 34, alignment: .trailing)
        }
        .frame(height: 20)
    }

    @ViewBuilder
    private func legendCount(for item: YearCalendar.Upcoming) -> some View {
        // As the cards and the time ahead say it: hours on the last day,
        // and "Done" or "Today" only once the end has come.
        let h = item.event.headline(at: now)
        if h.isWord {
            Text(h.value)
                .font(Face.title(11))
                .lineLimit(1)
        } else {
            HStack(alignment: .lastTextBaseline, spacing: 1.5) {
                Text(h.value)
                    .font(Face.numeral(17))
                    .monospacedDigit()
                Text(h.isHours ? "h" : "d")
                    .font(Face.text(10))
                    .foregroundStyle(Color.primary.opacity(0.55))
            }
            .padding(.bottom, -3.5)
            .lineLimit(1)
            .fixedSize()
        }
    }

    private func spokenSummary(_ yearCal: YearCalendar) -> String {
        let unit = Counted.text("headline.daysLeft", yearCal.daysLeft, one: "day left", other: "days left")
        var parts = ["\(yearCal.yearLabel), \(yearCal.daysLeft) \(unit)"]
        if let first = yearCal.upcoming.first {
            let date = first.date.formatted(date: .abbreviated, time: .omitted)
            parts.append("next up \(first.event.displayTitle) on \(date)")
        }
        return parts.joined(separator: ", ")
    }
}

// MARK: Compact shelf preview

/// Compact preview of the Year in slats widget for the app's sidebar widget shelf.
struct YearInSlatsShelfPreview: View {
    let events: [CountdownEvent]
    let now: Date

    var body: some View {
        let yearCal = YearCalendar(events: events, at: now)
        let daysText = yearCal.daysLeft.formatted(.number.grouping(.never))
        let unitText = Counted.text("headline.daysLeft", yearCal.daysLeft, one: "day left", other: "days left")

        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .lastTextBaseline, spacing: 4) {
                Text("Year in slats")
                    .font(Face.title(11))
                Spacer(minLength: 4)
                HStack(alignment: .lastTextBaseline, spacing: 3) {
                    Text(yearCal.yearLabel)
                        .font(Face.numeral(14))
                        .monospacedDigit()
                    Text(verbatim: "·")
                        .font(Face.text(10))
                        .foregroundStyle(Color.primary.opacity(0.45))
                    HStack(alignment: .lastTextBaseline, spacing: 1) {
                        Text(daysText)
                            .font(Face.numeral(14))
                            .monospacedDigit()
                        Text("d")
                            .font(Face.text(9.5))
                            .foregroundStyle(Color.primary.opacity(0.6))
                    }
                }
            }
            .padding(.bottom, -2.5)
            .lineLimit(1)

            YearSlatsGrid(calendar: yearCal, compact: true)
                .frame(height: 40)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.primary.opacity(0.045)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Year in slats widget preview, \(yearCal.yearLabel), \(yearCal.daysLeft) \(unitText)")
    }
}
