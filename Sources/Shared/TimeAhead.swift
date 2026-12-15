import AppKit
import SwiftUI
import WidgetKit

// MARK: The time ahead
//
// Every countdown on one time axis, from today to a horizon. Each event has a
// lane, and its wait is drawn the way the cards draw time: as slats, a day
// each where a day has room and a week each where it has not. The event's
// name rides on the bar as a solid plate of its colour, and the end day is a
// taller slat with the days left beside it.
//
// Drawn by the app's window and by the Time ahead widget, at different sizes.

enum TimeAhead {
    /// Where a click on the Time ahead widget leads, off its lanes: the app,
    /// on the same timeline.
    static let link = URL(string: "dayslats://ahead")!
}

/// How far ahead the timeline looks.
enum Horizon: String, CaseIterable, Identifiable {
    case weeks, months, year

    var id: String { rawValue }

    var label: String {
        switch self {
        case .weeks: return String(localized: "4 weeks")
        case .months: return String(localized: "3 months")
        case .year: return String(localized: "A year")
        }
    }

    /// Whole days from `today` to the far edge.
    func days(from today: Date) -> Int {
        let cal = Calendar.current
        let step: DateComponents
        switch self {
        case .weeks: return 28
        case .months: step = DateComponents(month: 3)
        case .year: step = DateComponents(year: 1)
        }
        let edge = cal.date(byAdding: step, to: today) ?? today
        return max(28, cal.dateComponents([.day], from: today, to: edge).day ?? 28)
    }
}

/// The sizes the timeline is drawn at: one set for the window, one for a widget.
struct AheadMetrics {
    /// The height of a lane. In a widget, the least it can be.
    var lane: CGFloat
    var slat: CGFloat
    /// The end day's slat, which stands taller than the rest.
    var post: CGFloat
    var name: CGFloat
    var icon: CGFloat
    var numeral: CGFloat
    var unit: CGFloat
    var ruler: CGFloat
    var rulerType: CGFloat
    /// The room past the far edge, for the dates of events that end beyond it.
    var gutter: CGFloat
    var platePad: CGFloat
    /// A plate narrower than this cannot carry a name.
    var leastPlate: CGFloat
    /// Says what the room past the far edge is for.
    var namesGutter: Bool

    /// Left of the today line, so the line does not sit on the edge.
    let lead: CGFloat = 3

    static let window = AheadMetrics(
        lane: 42, slat: 24, post: 32, name: 12, icon: 11, numeral: 22, unit: 11,
        ruler: 28, rulerType: 11, gutter: 70, platePad: 7, leastPlate: 76, namesGutter: true)
    static let widget = AheadMetrics(
        lane: 25, slat: 14, post: 20, name: 10.5, icon: 8.5, numeral: 17, unit: 9.5,
        ruler: 17, rulerType: 9.5, gutter: 42, platePad: 5, leastPlate: 50, namesGutter: false)
}

/// Days to points. A slat is one day where a day is wide enough to draw, and
/// one week where it is not: a year of days would be a blur.
struct AheadScale {
    /// Midnight this morning: the left edge.
    let today: Date
    let unitDays: Int
    let units: Int
    /// From one slat to the next.
    let pitch: CGFloat
    let gap: CGFloat

    init(now: Date, horizon: Horizon, width: CGFloat) {
        today = Calendar.current.startOfDay(for: now)
        let span = horizon.days(from: today)
        unitDays = width / CGFloat(span) >= 4.2 ? 1 : 7
        units = (span + unitDays - 1) / unitDays
        pitch = max(1, width) / CGFloat(units)
        gap = pitch > 10 ? 2 : pitch > 5 ? 1.5 : 1
    }

    /// The days on the axis: the horizon, rounded up to whole slats.
    var days: Int { units * unitDays }
    var width: CGFloat { CGFloat(units) * pitch }

    /// Whole days from today to the day of `date`. Negative for the past.
    func day(of date: Date) -> Int {
        let cal = Calendar.current
        return cal.dateComponents([.day], from: today, to: cal.startOfDay(for: date)).day ?? 0
    }

    func x(day: Int) -> CGFloat { CGFloat(day) * pitch / CGFloat(unitDays) }
}

/// One event's place on the axis.
struct AheadLane: Identifiable {
    /// On the round it is on now.
    let event: CountdownEvent
    /// Days from today to its start: zero for one that has begun.
    let startDay: Int
    let endDay: Int
    /// The end days of a repeating event's coming rounds, as far as the axis goes.
    let laterEnds: [Int]

    var id: UUID { event.id }

    /// True for an event that has a lane: a countdown that has not finished.
    /// A count-up has no end to put on the axis.
    static func isAhead(_ event: CountdownEvent, at now: Date) -> Bool {
        !event.isCountUp && !event.isFinished(at: now)
    }

    /// A lane for each countdown still to come, in the sidebar's order.
    /// `events` are as saved: a repeating event's coming rounds are counted
    /// from the dates it was given, as its current one is, and those of an
    /// event that follows the calendar are the calendar's own, a month
    /// ending on its own last day.
    static func lanes(for events: [CountdownEvent], at now: Date, scale: AheadScale) -> [AheadLane] {
        let cal = Calendar.current
        let saved = Dictionary(events.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return EventStore.sorted(events, at: now).filter { isAhead($0, at: now) }.map { event in
            let endDay = max(0, scale.day(of: event.end))
            var later: [Int] = []
            if event.recurrence != nil || event.period != nil, let stored = saved[event.id] {
                var end = event.end
                var unit = endDay / scale.unitDays
                // One mark a slat at the most, and never more than the axis has slats.
                for _ in 0..<400 {
                    // The round after this one: the next stretch of the
                    // calendar, or the next repeat counted from the saved dates.
                    let next = stored.resolved(at: cal.dayAfter(end)).end
                    let day = scale.day(of: next)
                    guard next > end, day < scale.days else { break }
                    if day / scale.unitDays != unit {
                        later.append(day)
                        unit = day / scale.unitDays
                    }
                    end = next
                }
            }
            return AheadLane(
                event: event, startDay: max(0, scale.day(of: event.start)), endDay: endDay, laterEnds: later)
        }
    }

    /// How many lanes there would be, without working any of them out.
    static func count(of events: [CountdownEvent], at now: Date) -> Int {
        events.filter { isAhead($0.resolved(at: now), at: now) }.count
    }
}

private struct Span {
    let x: CGFloat
    let width: CGFloat
    var end: CGFloat { x + width }
}

/// Where the parts of one lane go. The name goes on the bar when the bar is
/// long enough to carry it whole, and beside the bar when it is not: after the
/// days left where there is room, before the bar otherwise.
private struct AheadLayout {
    var slats: [Span] = []
    var plate: Span?
    var post: Span?
    var laterPosts: [Span] = []
    var countX: CGFloat
    /// The name, when it stands beside the bar.
    var beside: Span?
    /// Set against the bar's start, so it reads up to it.
    var besideTrailing = false

    init(lane: AheadLane, scale: AheadScale, metrics m: AheadMetrics, labelWidth: CGFloat, countWidth: CGFloat) {
        let slat = max(1, scale.pitch - scale.gap)
        let beyond = lane.endDay >= scale.days
        let first = min(scale.units, lane.startDay / scale.unitDays)
        // The slat the end falls in. Past the far edge the bar runs out to it.
        let last = beyond ? scale.units : lane.endDay / scale.unitDays
        let start = CGFloat(first) * scale.pitch
        let barEnd = CGFloat(last) * scale.pitch
        let total = scale.width + m.gutter

        if !beyond { post = Span(x: barEnd, width: max(slat, 3)) }
        countX = beyond ? scale.width + 8 : barEnd + max(slat, 3) + 5
        let after = countX + countWidth

        let room = max(0, barEnd - start - scale.gap)
        let whole = labelWidth + 2 * m.platePad
        let right = total - after - 8
        let left = start - 8
        var plateWidth: CGFloat?
        if room >= whole {
            plateWidth = whole
        } else if right >= labelWidth {
            beside = Span(x: after + 8, width: labelWidth)
        } else if left >= labelWidth {
            beside = Span(x: left - labelWidth, width: labelWidth)
            besideTrailing = true
        } else if room >= m.leastPlate {
            // Cut short on the bar rather than cut short beside it.
            plateWidth = room
        } else if right >= left {
            beside = Span(x: after + 8, width: max(0, right))
        } else {
            beside = Span(x: 0, width: max(0, left))
            besideTrailing = true
        }

        var from = first
        if let width = plateWidth {
            // The plate ends where a slat would, so the row keeps its rhythm.
            let covered = Int(((width + scale.gap) / scale.pitch).rounded(.up))
            plate = Span(x: start, width: min(CGFloat(covered) * scale.pitch - scale.gap, room))
            from = first + covered
        }
        if from < last {
            slats = (from..<last).map { Span(x: CGFloat($0) * scale.pitch, width: slat) }
        }
        // A coming round's mark gives way to the type beside the bar.
        let taken = (beside.flatMap { besideTrailing ? nil : $0.end } ?? after) + 4
        laterPosts = lane.laterEnds
            .map { Span(x: CGFloat($0 / scale.unitDays) * scale.pitch, width: max(slat, 3)) }
            .filter { $0.x >= taken }
    }
}

private func typeWidth(_ text: String, face: String, size: CGFloat) -> CGFloat {
    let font = NSFont(name: face, size: size) ?? .systemFont(ofSize: size)
    return ceil((text as NSString).size(withAttributes: [.font: font]).width)
}

/// A run of slats as one shape: a year of them is one path, not 53 views.
private struct SlatRun: Shape {
    let spans: [Span]
    let height: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for span in spans {
            path.addRect(CGRect(x: span.x, y: rect.midY - height / 2, width: span.width, height: height))
        }
        return path
    }
}

// MARK: Lane

/// One event's lane: its bar, its name and the days left. Draws no ground of
/// its own; the window makes it a button and the widget a link.
struct AheadLaneView: View {
    let lane: AheadLane
    let scale: AheadScale
    let metrics: AheadMetrics
    let now: Date

    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetRenderingMode) private var renderingMode

    private var event: CountdownEvent { lane.event }
    private var beyond: Bool { lane.endDay >= scale.days }

    /// One sentence for VoiceOver: the event as its card says it, and the day it ends.
    var spoken: String {
        let day = event.end.formatted(date: .long, time: .omitted)
        return String(localized: "\(event.spoken(at: now)), ends \(day)")
    }

    /// What stands at the end of the bar: the days left, or the date for an
    /// event that ends past the far edge.
    private var count: (value: String, unit: String, isWord: Bool) {
        if beyond {
            // With the year once the month alone could be taken for this one.
            let far = lane.endDay > 300
            let format = far
                ? Date.FormatStyle.dateTime.month(.abbreviated).year()
                : Date.FormatStyle.dateTime.day().month(.abbreviated)
            return (event.end.formatted(format), "", true)
        }
        let h = event.headline(at: now)
        if h.isWord { return (h.value, "", true) }
        return (h.value, h.isHours ? "h" : "d", false)
    }

    private var countWidth: CGFloat {
        let c = count
        if c.isWord { return typeWidth(c.value, face: "AvenirNext-DemiBold", size: metrics.name - 0.5) }
        return typeWidth(c.value, face: "DINCondensed-Bold", size: metrics.numeral) + 2
            + typeWidth(c.unit, face: "AvenirNext-Medium", size: metrics.unit)
    }

    private var labelWidth: CGFloat {
        let name = typeWidth(event.displayTitle, face: "AvenirNext-DemiBold", size: metrics.name) + 1
        let mark = event.recurrence == nil ? 0 : metrics.icon + 6
        return metrics.icon + 4 + 5 + name + mark
    }

    /// The event's colour, or the system's where a widget is drawn without
    /// colour. Ink on a dark ground and Fog on a light one would be lost
    /// without an edge to hold them, and slats have none, so the darkest are
    /// lifted and the palest shaded.
    private var tone: (fill: Color, ink: Color) {
        guard renderingMode == .fullColor else { return (Color.primary.opacity(0.55), Color.primary) }
        let (r, g, b) = Color.rgb(event.colorHex)
        if scheme == .dark, max(r, g, b) < 0.2 {
            return (Color(.sRGB, red: r + (1 - r) * 0.34, green: g + (1 - g) * 0.34, blue: b + (1 - b) * 0.34), .white)
        }
        if scheme != .dark, min(r, g, b) > 0.8 {
            return (Color(.sRGB, red: r * 0.8, green: g * 0.8, blue: b * 0.8), Stock.ink)
        }
        return (event.surface, event.onSurface)
    }

    var body: some View {
        let layout = AheadLayout(
            lane: lane, scale: scale, metrics: metrics, labelWidth: labelWidth, countWidth: countWidth)
        let tone = tone
        let flat = renderingMode != .fullColor
        ZStack(alignment: .leading) {
            if !layout.laterPosts.isEmpty {
                SlatRun(spans: layout.laterPosts, height: metrics.post)
                    .fill(tone.fill)
                    .opacity(0.45)
            }
            SlatRun(spans: layout.slats, height: metrics.slat)
                .fill(tone.fill)
            if let plate = layout.plate {
                label
                    .foregroundStyle(tone.ink)
                    .padding(.horizontal, metrics.platePad)
                    .frame(width: plate.width, height: metrics.slat, alignment: .leading)
                    .background(flat ? Color.primary.opacity(0.2) : tone.fill)
                    .placed(at: plate.x)
            }
            if let post = layout.post {
                Rectangle()
                    .fill(flat ? Color.primary : tone.fill)
                    .frame(width: post.width, height: metrics.post)
                    .placed(at: post.x)
                    .widgetAccentable()
            }
            countText
                .fixedSize()
                .placed(at: layout.countX)
            if let beside = layout.beside {
                label
                    .frame(width: beside.width, alignment: layout.besideTrailing ? .trailing : .leading)
                    .placed(at: beside.x)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var label: some View {
        HStack(spacing: 5) {
            Image(systemName: event.symbol)
                .font(.system(size: metrics.icon, weight: .bold))
                .frame(width: metrics.icon + 4)
            Text(event.displayTitle)
                .font(Face.title(metrics.name))
                .lineLimit(1)
            if event.recurrence != nil {
                Image(systemName: "repeat")
                    .font(.system(size: metrics.icon - 2.5, weight: .bold))
                    .opacity(0.7)
            }
        }
    }

    @ViewBuilder private var countText: some View {
        let c = count
        if c.isWord {
            Text(c.value)
                .font(Face.title(metrics.name - 0.5))
        } else {
            HStack(alignment: .center, spacing: 2) {
                Text(c.value)
                    .font(Face.numeral(metrics.numeral))
                    .contentTransition(.numericText())
                    // DIN Condensed carries deep descender space below its numerals.
                    .padding(.bottom, -metrics.numeral * 0.24)
                Text(c.unit)
                    .font(Face.text(metrics.unit))
                    .foregroundStyle(Color.primary.opacity(0.6))
                    .padding(.top, metrics.numeral * 0.2)
            }
        }
    }
}

extension View {
    /// Set at a point along the axis.
    fileprivate func placed(at x: CGFloat) -> some View {
        offset(x: x).frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: Ruler and rules

/// What stands behind the lanes: the today line, a rule at each month and
/// each week, the weekends where a day is wide enough to shade, and along the
/// top the words for them.
private struct AheadGrid: View {
    let scale: AheadScale
    let metrics: AheadMetrics
    /// The height of the lanes under the ruler.
    let height: CGFloat

    @Environment(\.colorScheme) private var scheme

    private struct Mark: Identifiable {
        let x: CGFloat
        let text: String
        let month: Bool
        var id: CGFloat { x }
    }

    var body: some View {
        let m = metrics
        let today = String(localized: "Today")
        let todayWidth = typeWidth(today, face: "AvenirNext-DemiBold", size: m.rulerType) + 10
        let drawn = marks(clearOf: todayWidth - m.lead)
        ZStack(alignment: .topLeading) {
            drawn.weekends.fill(Color.primary.opacity(0.04))
            drawn.weeks.fill(Color.primary.opacity(0.08))
            drawn.months.fill(Color.primary.opacity(0.18))
            ForEach(drawn.marks) { mark in
                Text(digits: mark.text, size: m.rulerType)
                    .font(mark.month ? Face.title(m.rulerType) : Face.text(m.rulerType))
                    .foregroundStyle(Color.primary.opacity(mark.month ? 1 : 0.6))
                    .fixedSize()
                    .frame(height: m.ruler - 4)
                    .offset(x: mark.x + 4)
            }
            if m.namesGutter {
                Text("Later")
                    .font(Face.text(m.rulerType))
                    .foregroundStyle(Color.primary.opacity(0.6))
                    .fixedSize()
                    .frame(height: m.ruler - 4)
                    .offset(x: scale.width + 8)
            }
            // The today line, and its name on a plate of the same ink.
            Rectangle()
                .fill(Color.primary)
                .frame(width: 2, height: m.ruler + height)
                .offset(x: -m.lead)
            Text(today)
                .font(Face.title(m.rulerType))
                .foregroundStyle(scheme == .dark ? Color.black : Color.white)
                .fixedSize()
                .frame(width: todayWidth, height: m.ruler - 4)
                .background(Color.primary)
                .offset(x: -m.lead)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityHidden(true)
    }

    /// The rules, and the words that have room: months first, then the day
    /// each week starts on where it stands clear of them.
    private func marks(clearOf todayEnd: CGFloat) -> (weekends: Path, weeks: Path, months: Path, marks: [Mark]) {
        let cal = Calendar.current
        let m = metrics
        var weekends = Path(), weeks = Path(), months = Path()
        var monthMarks: [Mark] = [], weekMarks: [Mark] = []
        // Weekends only where a slat is a day, and a wide one: four weeks.
        let shades = scale.unitDays == 1 && scale.pitch >= 8
        for day in 0..<scale.days {
            guard let date = cal.date(byAdding: .day, value: day, to: scale.today) else { continue }
            let edge = scale.x(day: day) - scale.gap / 2
            if shades, cal.isDateInWeekend(date) {
                weekends.addRect(CGRect(x: edge, y: m.ruler, width: scale.pitch, height: height))
            }
            guard day > 0 else { continue }
            if cal.component(.day, from: date) == 1 {
                months.addRect(CGRect(x: edge - 0.5, y: 0, width: 1, height: m.ruler + height))
                // January is named by its year: the one place the year turns.
                let text = cal.component(.month, from: date) == 1
                    ? date.formatted(.dateTime.year())
                    : date.formatted(.dateTime.month(.abbreviated))
                monthMarks.append(Mark(x: edge, text: text, month: true))
            } else if scale.unitDays == 1, cal.component(.weekday, from: date) == cal.firstWeekday {
                weeks.addRect(CGRect(x: edge - 0.5, y: m.ruler - 6, width: 1, height: height + 6))
                weekMarks.append(Mark(x: edge, text: date.formatted(.dateTime.day()), month: false))
            }
        }
        var taken: [ClosedRange<CGFloat>] = [-m.lead...todayEnd]
        var kept: [Mark] = []
        for mark in monthMarks + weekMarks {
            let face = mark.month ? "AvenirNext-DemiBold" : "AvenirNext-Medium"
            let span = (mark.x + 4)...(mark.x + 4 + typeWidth(mark.text, face: face, size: m.rulerType))
            guard span.upperBound <= scale.width - 2,
                  !taken.contains(where: { $0.overlaps((span.lowerBound - 5)...(span.upperBound + 5)) })
            else { continue }
            taken.append(span)
            kept.append(mark)
        }
        return (weekends, weeks, months, kept)
    }
}

// MARK: Chart

/// The timeline: a ruler, and under it a lane for each event still to come.
/// `row` wraps each lane in whatever makes it clickable where it is drawn.
struct TimeAheadChart<Row: View>: View {
    /// The events as saved, not moved on to their current rounds.
    let events: [CountdownEvent]
    let now: Date
    let horizon: Horizon
    var metrics = AheadMetrics.window
    /// True in a widget: the lanes share out the height there is, and what
    /// does not fit is counted in a line at the foot. False in the window,
    /// where the chart is as tall as its lanes.
    var fits = false
    @ViewBuilder let row: (CountdownEvent, AheadLaneView) -> Row

    var body: some View {
        GeometryReader { geo in
            chart(in: geo.size)
        }
        .frame(height: fits ? nil : metrics.ruler + CGFloat(AheadLane.count(of: events, at: now)) * metrics.lane)
        // Time runs left to right here in every language, as on the cards' slats.
        .environment(\.layoutDirection, .leftToRight)
    }

    private func chart(in size: CGSize) -> some View {
        let m = metrics
        let scale = AheadScale(now: now, horizon: horizon, width: size.width - m.gutter - m.lead)
        let all = AheadLane.lanes(for: events, at: now, scale: scale)
        let room = fits ? max(1, Int((size.height - m.ruler) / m.lane)) : all.count
        // One lane makes way for the line that counts the rest.
        let shown = all.count > room ? Array(all.prefix(max(1, room - 1))) : all
        let rows = all.count > room ? shown.count + 1 : shown.count
        let lane = fits ? (size.height - m.ruler) / CGFloat(max(1, rows)) : m.lane
        return ZStack(alignment: .topLeading) {
            AheadGrid(scale: scale, metrics: m, height: lane * CGFloat(shown.count))
            VStack(alignment: .leading, spacing: 0) {
                ForEach(shown) { item in
                    row(item.event, AheadLaneView(lane: item, scale: scale, metrics: m, now: now))
                        .frame(height: lane)
                }
                if all.count > shown.count {
                    Text(digits: Counted.text(
                        "list.more", all.count - shown.count,
                        one: "+%lld more in Dayslats", other: "+%lld more in Dayslats"), size: 10)
                        .font(Face.text(10))
                        .foregroundStyle(.secondary)
                        .frame(height: lane)
                }
            }
            .padding(.top, m.ruler)
        }
        .padding(.leading, m.lead)
    }
}
