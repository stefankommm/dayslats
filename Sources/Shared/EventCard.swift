import RegexBuilder
import SwiftUI
import WidgetKit

// MARK: Design tokens
//
// One idea runs through every card: the event's colour is the whole surface,
// the number is set in a tall condensed face, and time is drawn as a row of
// slats. No borders, shadows or gradients.

enum Stock {
    /// The colours offered in the editor, named like paper stock.
    static let all: [(name: String, hex: String)] = [
        ("Marigold", "#F5B700"),
        ("Tangerine", "#F27B21"),
        ("Vermilion", "#E23D28"),
        ("Fuchsia", "#D43A8C"),
        ("Plum", "#6B3FA0"),
        ("Cobalt", "#2346E8"),
        ("Spruce", "#12735F"),
        ("Ink", "#17171C"),
        ("Fog", "#E3E6EA"),
    ]

    static let ink = Color(hex: "#17171C")

    /// Turns a stock colour name ("Spruce") or a 3- or 6-digit hex colour
    /// ("#12735F", "12735F", "#0a0") into a canonical "#RRGGBB" string.
    /// Returns nil for anything else.
    static func resolveHex(_ input: String) -> String? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lower = trimmed.lowercased()
        if let match = all.first(where: { $0.name.lowercased() == lower }) {
            return match.hex
        }
        let body = trimmed.hasPrefix("#") ? String(trimmed.dropFirst()) : trimmed
        guard body.count == 6 || body.count == 3 else { return nil }
        guard body.utf8.allSatisfy({
            ($0 >= UInt8(ascii: "0") && $0 <= UInt8(ascii: "9"))
                || ($0 >= UInt8(ascii: "A") && $0 <= UInt8(ascii: "F"))
                || ($0 >= UInt8(ascii: "a") && $0 <= UInt8(ascii: "f"))
        }) else { return nil }
        if body.count == 3 {
            let expanded = body.map { "\($0)\($0)" }.joined().uppercased()
            return "#\(expanded)"
        }
        return "#\(body.uppercased())"
    }
}

enum Face {
    /// Tall condensed numerals: the one loud element on a card.
    static func numeral(_ size: CGFloat) -> Font { .custom("DINCondensed-Bold", fixedSize: size).monospacedDigit() }
    static func title(_ size: CGFloat) -> Font { .custom("AvenirNext-DemiBold", fixedSize: size) }
    static func text(_ size: CGFloat) -> Font { .custom("AvenirNext-Medium", fixedSize: size) }
}

extension Color {
    init(hex: String) {
        let (r, g, b) = Color.rgb(hex)
        self.init(.sRGB, red: r, green: g, blue: b)
    }

    /// Reads the hex digits and skips anything else, such as the leading "#".
    /// Cards ask for this several times each time they are drawn, so it works
    /// on the bytes and makes no objects.
    static func rgb(_ hex: String) -> (Double, Double, Double) {
        var value: UInt32 = 0
        for byte in hex.utf8 {
            switch byte {
            case UInt8(ascii: "0")...UInt8(ascii: "9"): value = value << 4 | UInt32(byte - UInt8(ascii: "0"))
            case UInt8(ascii: "A")...UInt8(ascii: "F"): value = value << 4 | UInt32(byte - UInt8(ascii: "A") + 10)
            case UInt8(ascii: "a")...UInt8(ascii: "f"): value = value << 4 | UInt32(byte - UInt8(ascii: "a") + 10)
            default: continue
            }
        }
        return (
            Double((value >> 16) & 0xFF) / 255,
            Double((value >> 8) & 0xFF) / 255,
            Double(value & 0xFF) / 255
        )
    }
}

extension Milestone {
    /// Marks the day a count-up reaches a milestone, on its card and in lists:
    /// the diamond a plan or a timeline marks one with. Nothing festive, as
    /// not every day counted from is a happy one, such as the last outage;
    /// the words, "100 days today", say the rest.
    static let symbol = "diamond.fill"
}

extension String {
    /// True for a headline such as "Today", whose tail hangs under the line.
    /// The cards pull the space under the number in, which numerals and "Done"
    /// leave empty.
    var hasDescender: Bool { contains { "gjpqy".contains($0) } }
}

extension CountdownEvent {
    var surface: Color { Color(hex: colorHex) }

    /// True when the surface is light enough to need dark type: the point
    /// where white type would fall under a 3:1 contrast ratio.
    var surfaceIsLight: Bool {
        func linear(_ c: Double) -> Double {
            c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        let (r, g, b) = Color.rgb(colorHex)
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b) > 0.30
    }

    /// Laid over the part of a surface that stands for time still to come.
    /// Light surfaces are washed out, dark ones dimmed, and the darkest, which
    /// cannot get visibly darker, are lifted instead. The palest, Fog, would
    /// wash out to white and vanish on a light ground, so it is shaded.
    var remainderTint: Color {
        let (r, g, b) = Color.rgb(colorHex)
        if surfaceIsLight { return min(r, g, b) > 0.8 ? Color.black.opacity(0.1) : Color.white.opacity(0.5) }
        return max(r, g, b) < 0.2 ? Color.white.opacity(0.16) : Color.black.opacity(0.34)
    }

    /// Type and mark colour that reads on the surface.
    var onSurface: Color { surfaceIsLight ? Stock.ink : .white }

    /// The progress as a percentage says it: a year-long countdown with a
    /// day to go is 99.7 % gone, and rounded that read "100 %" beside "1 day
    /// left". It stops at 99 % until the countdown is over.
    func shownProgress(at now: Date) -> Double {
        let progress = progress(at: now)
        return progress < 1 ? min(progress, 0.99) : 1
    }

    /// The event as one spoken sentence: "Rent, 18 days left, 42 percent
    /// gone, repeats monthly". "Gone" as the cards say it: "done" is the
    /// word for an event on its end day. A stretch of the calendar with no
    /// name of its own is said the way it would be in talk: "17 days left of
    /// 2026, 95 percent gone". A count-up says where it is going: "New job,
    /// 128 days since, 200 days on 24 February".
    func spoken(at now: Date) -> String {
        let h = headline(at: now)
        let count = h.unit.isEmpty ? h.value : "\(h.value) \(h.unit)"
        var parts = [displayTitle, count]
        if let period, !hasOwnTitle { parts = [String(localized: "\(count) of \(period.phrase(for: start))")] }
        if isCountUp {
            let climb = climb(at: now)
            if let best = bestRun {
                parts.append(climb.days > best
                    ? String(localized: "Best run yet")
                    : String(localized: "Best: \(Counted.days(best))"))
            }
            let next = climb.next
            let day = next.date.formatted(.dateTime.day().month(.wide))
            parts.append(String(localized: "\(next.label) on \(day)"))
        } else if !isOver(at: now) {
            parts.append(String(localized: "\(Int((shownProgress(at: now) * 100).rounded())) percent gone"))
        }
        // That the calendar starts over goes without saying.
        if let recurrence, period == nil { parts.append(String(localized: "repeats \(recurrence.phrase)")) }
        return parts.joined(separator: ", ")
    }

    /// The days the Tally style draws a square for. For a countdown the
    /// squares say what the number says: the days left, or the hours on the
    /// last day, and none once it is over. A count-up has no end to count
    /// to, so its squares are the days to its next milestone, the one the
    /// other styles fill towards; on a milestone day, the days to the one
    /// after.
    func tallyCount(at now: Date) -> Int {
        if isCountUp {
            let climb = climb(at: now)
            return climb.next.days - climb.days
        }
        return isOver(at: now) ? 0 : headline(at: now).count ?? 0
    }
}

// MARK: Card surface

/// The coloured field behind a card. For the Fill style the field itself is
/// the progress bar: the part of the span still ahead is dimmed.
struct EventSurface: View {
    let event: CountdownEvent
    let now: Date
    /// See `EventCard.reveal`.
    var reveal = 1.0

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .trailing) {
                event.surface
                if event.style == .gradient {
                    event.remainderTint
                        .frame(width: geo.size.width * (1 - event.progress(at: now) * reveal))
                }
            }
        }
    }
}

// MARK: Marks

/// A row of slats, lit up to `progress`. Animatable, so a change of progress
/// runs along the row a slat at a time instead of fading them all at once.
struct SlatRow: View, Animatable {
    let count: Int
    var progress: Double
    var spacing: CGFloat = 2

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let filled = Int((progress * Double(count)).rounded(.down))
        HStack(spacing: spacing) {
            ForEach(0..<count, id: \.self) { index in
                Rectangle().opacity(index < filled ? 1 : 0.28)
            }
        }
        // Each slat switches on outright; the sweep is the animation.
        .transaction(value: filled) { $0.animation = nil }
    }
}

/// Rows of squares, lit in reading order up to `progress`. Animatable, like `SlatRow`.
struct DotGrid: View, Animatable {
    let columns: Int
    let rows: Int
    var progress: Double
    /// The side of a square, or nil to share out the width.
    var side: CGFloat? = nil

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let filled = Int((progress * Double(columns * rows)).rounded())
        VStack(spacing: 2) {
            ForEach(0..<rows, id: \.self) { row in
                HStack(spacing: 2) {
                    ForEach(0..<columns, id: \.self) { column in
                        Rectangle()
                            .opacity(row * columns + column < filled ? 1 : 0.28)
                            .aspectRatio(1, contentMode: .fit)
                            .frame(width: side, height: side)
                    }
                }
            }
        }
        .transaction(value: filled) { $0.animation = nil }
    }
}

/// One square for each day still to come: ten days left is ten squares. The
/// squares are as large as the room allows and shrink as the count grows.
/// Past what fits at the smallest size, a square stands for several days,
/// and a line under them says how many: the squares never quietly disagree
/// with the number.
struct DayBoxes: View, Animatable {
    let count: Int
    /// The share of the squares on show, from 0 to 1. They come on in
    /// reading order.
    var shown = 1.0
    var alignment = Alignment.bottomLeading
    /// What the squares count towards, said under them: "Next: 200 days"
    /// for a count-up, whose number is the days since, not the days to go.
    var target: String? = nil
    /// False where there is no room for a line under the squares: the
    /// little drawing in the style picker.
    var explains = true

    var animatableData: Double {
        get { shown }
        set { shown = newValue }
    }

    struct Plan: Equatable {
        var boxes = 0
        var columns = 1
        var side: CGFloat = 0
        var gap: CGFloat = 2
        /// The days one square stands for.
        var days = 1
    }

    /// The height of the line under the squares, with the gap above it.
    private static let captionHeight: CGFloat = 15

    /// The smallest square that still reads as one.
    static let smallest: CGFloat = 3

    /// The largest squares that fit `boxes` of them in `size`, `gap` apart.
    private static func fit(_ boxes: Int, in size: CGSize, gap: CGFloat) -> Plan {
        var best = Plan(boxes: boxes, gap: gap)
        for rows in 1...max(1, boxes) {
            let tall = (size.height - gap * CGFloat(rows - 1)) / CGFloat(rows)
            if tall < smallest { break }
            let columns = (boxes + rows - 1) / rows
            let broad = (size.width - gap * CGFloat(columns - 1)) / CGFloat(columns)
            // On whole and half points, so the edges stay sharp.
            let side = (min(tall, broad) * 2).rounded(.down) / 2
            if side > best.side { best = Plan(boxes: boxes, columns: columns, side: side, gap: gap) }
        }
        return best
    }

    static func plan(_ count: Int, in size: CGSize) -> Plan {
        guard count > 0, size.width > 0, size.height > 0 else { return Plan() }
        // How many of the smallest squares fit, a point apart as small ones
        // sit: as many days as that to a square is what is needed, worked
        // out at once rather than tried one day at a time.
        func across(_ length: CGFloat) -> Int { max(0, Int(((length + 1) / (smallest + 1)) + 1e-9)) }
        let room = across(size.width) * across(size.height)
        var days = room > 0 ? max(1, (count + room - 1) / room) : count
        while true {
            let boxes = (count + days - 1) / days
            var plan = fit(boxes, in: size, gap: 2)
            // Small squares sit closer, or the gaps would outweigh them.
            if plan.side < 6 { plan = fit(boxes, in: size, gap: 1) }
            plan.days = days
            if plan.side >= smallest || boxes == 1 { return plan }
            days += 1
        }
    }

    var body: some View {
        GeometryReader { geo in
            let full = Self.plan(count, in: geo.size)
            // The line under the squares takes room from them, so the plan
            // is made again for the room that is left.
            let noted = explains && (target != nil || full.days > 1)
            let room = CGSize(
                width: geo.size.width, height: max(0, geo.size.height - (noted ? Self.captionHeight : 0)))
            let plan = noted ? Self.plan(count, in: room) : full
            VStack(alignment: .leading, spacing: 0) {
                squares(plan)
                    .frame(width: room.width, height: room.height, alignment: alignment)
                if noted { caption(plan).frame(height: Self.captionHeight, alignment: .bottomLeading) }
            }
        }
    }

    private func squares(_ plan: Plan) -> some View {
        let lit = Int((Double(plan.boxes) * shown).rounded())
        let columns = min(plan.columns, plan.boxes)
        let rows = plan.columns > 0 ? (plan.boxes + plan.columns - 1) / plan.columns : 0
        // One shape for all the squares, not a view for each: hundreds of
        // days would otherwise be hundreds of views to lay out.
        return Squares(plan: plan, lit: lit)
            .frame(
                width: max(0, CGFloat(columns) * (plan.side + plan.gap) - plan.gap),
                height: max(0, CGFloat(rows) * (plan.side + plan.gap) - plan.gap))
            .transaction(value: lit) { $0.animation = nil }
    }

    /// The first `lit` squares of the plan, in reading order.
    private struct Squares: Shape {
        let plan: Plan
        let lit: Int

        func path(in rect: CGRect) -> Path {
            var path = Path()
            let step = plan.side + plan.gap
            for index in 0..<max(0, min(lit, plan.boxes)) {
                path.addRect(CGRect(
                    x: rect.minX + CGFloat(index % plan.columns) * step,
                    y: rect.minY + CGFloat(index / plan.columns) * step,
                    width: plan.side, height: plan.side))
            }
            return path
        }
    }

    /// "Next: 200 days", and where a square is more than a day, "■ = 2 days".
    private func caption(_ plan: Plan) -> some View {
        HStack(spacing: 4) {
            if let target { Text(digits: target, size: 10.5) }
            if target != nil, plan.days > 1 { Text(verbatim: "·") }
            if plan.days > 1 {
                Rectangle().frame(width: 6, height: 6)
                Text(digits: Counted.text("tally.scale", plan.days, one: "= %lld day", other: "= %lld days"), size: 10.5)
            }
        }
        .font(Face.text(10.5))
        .lineLimit(1)
        .opacity(0.85)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(plan.days > 1
            ? Counted.text("tally.scale.spoken", plan.days, one: "Each square is %lld day", other: "Each square is %lld days")
            : target ?? "")
    }
}

// MARK: Card

/// One event drawn as a card. Used by the app's preview and by the widgets.
/// Draws no background of its own; pair it with `EventSurface`.
struct EventCard: View {
    let event: CountdownEvent
    let now: Date
    /// True for the medium (wide) widget size.
    var wide = false
    /// False in a widget whose surface macOS has taken away, as it does when
    /// it fades the desktop's widgets behind a window or tints them.
    var hasSurface = true
    /// How much of the progress is drawn, from 0 to 1. The app raises it from
    /// 0 as a card comes on show, so the marks fill up to today. The number
    /// and the percentage always tell the truth.
    var reveal = 1.0

    private var progress: Double { event.progress(at: now) }
    private var drawn: Double { progress * reveal }
    /// The type colour. Without the surface, type picked to read on it could
    /// be dark on a dark ground, so the system's own colour takes over.
    private var ink: AnyShapeStyle {
        hasSurface ? AnyShapeStyle(event.onSurface) : AnyShapeStyle(.primary)
    }
    private var headlineText: Headline { event.headline(at: now) }
    /// Asked for only where the event counts up.
    private var climb: Climb { event.climb(at: now) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Spacer(minLength: 2)
            switch event.style {
            case .bar: slatsBody
            case .dots: gridBody
            case .tally: tallyBody
            case .gradient: fillBody
            case .ring: dialBody
            case .number: numeralBody
            }
        }
        .foregroundStyle(ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // One sentence for VoiceOver in place of the title, the number, its
        // unit and every slat read out one by one.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(event.spoken(at: now))
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(event.displayTitle)
                .font(Face.title(13))
                .lineLimit(wide ? 1 : 2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            if let recurrence = event.recurrence {
                Image(systemName: "repeat")
                    .font(.system(size: 10, weight: .bold))
                    .opacity(0.8)
                    .accessibilityLabel("Repeats \(recurrence.phrase)")
            }
            // The day a count-up reaches a milestone.
            if event.isCountUp, climb.reached != nil {
                Image(systemName: Milestone.symbol)
                    .font(.system(size: 8, weight: .bold))
                    .opacity(0.8)
                    .accessibilityLabel("Milestone")
            }
            Image(systemName: event.symbol)
                .font(.system(size: 12, weight: .bold))
                .opacity(0.9)
                .contentTransition(.symbolEffect(.replace))
        }
    }

    /// Written the way the reader's region writes it: "42%", or "42 %".
    private var percentText: String { event.shownProgress(at: now).formatted(.percent.precision(.fractionLength(0))) }

    /// What the wide card has room for and the small one does not: the day
    /// the event ends and how far along it is. A count-up has no end, so it
    /// names its next milestone and either its date or the best run.
    private var facts: some View {
        VStack(alignment: .trailing, spacing: 1) {
            if event.isCountUp {
                let facts = countUpFacts
                Text(digits: facts.title, size: 13).font(Face.title(13))
                Text(digits: facts.detail, size: 12).font(Face.text(12))
            } else {
                Text(digits: event.endLabel(at: now), size: 13)
                    .font(Face.title(13))
                Text(digits: String(localized: "\(percentText) gone"), size: 12)
                    .font(Face.text(12))
                    .contentTransition(.numericText(value: progress))
            }
        }
        .lineLimit(1)
        .fixedSize()
    }

    /// The dial has room for only the first line beside its number.
    private var countUpFacts: (title: String, detail: String) {
        let climb = climb
        let next = String(localized: "Next: \(climb.next.label)")
        if let best = event.bestRun {
            if climb.days > best { return (String(localized: "Best run yet"), next) }
            return (next, String(localized: "Best: \(Counted.days(best))"))
        }
        return (next, String(localized: "on \(CountdownEvent.shortDay(climb.next.date, at: now))"))
    }

    /// The big number. A word with a tail, "Today", is set a size down and
    /// keeps the room under the line that the tail needs.
    private func numeral(_ size: CGFloat) -> some View {
        let tailed = headlineText.value.hasDescender
        return Text(headlineText.value)
            .font(Face.numeral(tailed ? size * 0.8 : size))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            // Where a change is animated, the digits roll to the new count.
            .contentTransition(.numericText(value: Double(headlineText.value) ?? 0))
            // DIN Condensed carries deep descender space below its numerals.
            .padding(.bottom, tailed ? 0 : -size * 0.2)
            // The part a tinted widget shows in the user's tint.
            .widgetAccentable()
    }

    /// "days left". Nothing at all when there is no unit to show.
    @ViewBuilder private var unit: some View {
        if !headlineText.unit.isEmpty {
            Text(headlineText.unit)
                .font(Face.text(12))
                .lineLimit(1)
        }
    }

    /// The number with its unit sitting on the same baseline.
    private func numeralRow(size: CGFloat) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: 6) {
            numeral(size)
            unit
            Spacer(minLength: 0)
            if wide { facts }
        }
    }

    // MARK: Styles

    /// One slat per day when the span is short enough, otherwise a fixed count.
    /// For a count-up the span is the stretch to its next milestone.
    private var slatsBody: some View {
        let cap = wide ? 80 : 36
        let count = max(1, min(cap, event.isCountUp ? climb.length : event.spanDays))
        return VStack(alignment: .leading, spacing: 9) {
            numeralRow(size: 68)
            SlatRow(count: count, progress: drawn, spacing: count > 50 ? 1.5 : 2)
                .frame(height: 24)
        }
    }

    private var gridBody: some View {
        VStack(alignment: .leading, spacing: 9) {
            numeralRow(size: 56)
            DotGrid(columns: wide ? 24 : 12, rows: 3, progress: drawn)
        }
    }

    /// One square for each day still to come, as `tallyCount(at:)` counts
    /// them. A count-up's number is the days since, so the small card says
    /// what its squares are counting to; the wide one has it in its facts.
    private var tallyBody: some View {
        VStack(alignment: .leading, spacing: 9) {
            numeralRow(size: 56)
            DayBoxes(
                count: event.tallyCount(at: now), shown: reveal,
                target: event.isCountUp && !wide ? String(localized: "Next: \(climb.next.label)") : nil)
                .frame(height: 34)
        }
    }

    /// The surface is this style's progress bar. Without a surface, the card
    /// draws a bar of its own, so the progress is not lost.
    @ViewBuilder private var fillBody: some View {
        if hasSurface {
            numeralRow(size: 92)
        } else {
            VStack(alignment: .leading, spacing: 9) {
                numeralRow(size: 68)
                Rectangle()
                    .opacity(0.28)
                    .overlay(alignment: .leading) {
                        GeometryReader { geo in
                            Rectangle().frame(width: geo.size.width * drawn)
                        }
                    }
                    .frame(height: 24)
            }
        }
    }

    /// The wide dial has the ring where the other wide cards have their
    /// facts. So the end date goes on the line under the number, after the
    /// unit, where a three-digit count and a date with its year do not have
    /// to share the width, and the ring says what its percentage is of. A
    /// count-up names its next milestone there, and its ring counts the days
    /// to it.
    private var dialBody: some View {
        HStack(alignment: .bottom, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Spacer(minLength: 0)
                numeral(wide ? 80 : 60)
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    unit
                    if wide {
                        if !headlineText.unit.isEmpty { Text(verbatim: "·").font(Face.text(12)) }
                        Text(digits: event.isCountUp ? countUpFacts.title : event.endLabel(at: now), size: 12)
                            .font(Face.title(12))
                            .lineLimit(1)
                    }
                }
                .padding(.top, 4)
            }
            Spacer(minLength: 6)
            ZStack {
                Circle().stroke(lineWidth: 11).opacity(0.28)
                Circle()
                    .trim(from: 0, to: max(0.001, drawn))
                    .stroke(style: StrokeStyle(lineWidth: 11, lineCap: .butt))
                    .rotationEffect(.degrees(-90))
                if wide, event.isCountUp {
                    let climb = climb
                    if climb.reached != nil {
                        // The ring is full: this is the day it was filling to.
                        Image(systemName: Milestone.symbol)
                            .font(.system(size: 14, weight: .bold))
                            .opacity(0.8)
                            .accessibilityLabel("Milestone")
                    } else if let best = event.bestRun, climb.days > best {
                        // "Best run yet" took the place of what is to go
                        // beside the count: the ring says what comes next.
                        VStack(spacing: -1) {
                            Text("Next").font(Face.text(10.5))
                            Text(digits: climb.next.label, size: 13).font(Face.title(13))
                        }
                        .lineLimit(1)
                    } else {
                        VStack(spacing: -1) {
                            Text((climb.next.days - climb.days).formatted(.number.grouping(.never)))
                                .font(Face.numeral(18))
                                .contentTransition(.numericText(value: Double(climb.days)))
                            Text("to go")
                                .font(Face.text(10.5))
                        }
                        .lineLimit(1)
                    }
                } else if wide {
                    VStack(spacing: -1) {
                        Text(digits: percentText, size: 15)
                            .font(Face.title(15))
                            .contentTransition(.numericText(value: progress))
                        Text("gone")
                            .font(Face.text(10.5))
                    }
                    .lineLimit(1)
                }
            }
            .padding(5.5)
            .frame(width: wide ? 96 : 62, height: wide ? 96 : 62)
        }
    }

    private var numeralBody: some View {
        let size: CGFloat = wide ? 112 : 96
        return HStack(alignment: .bottom, spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                numeral(size)
                unit.padding(.top, 2)
            }
            Spacer(minLength: 0)
            if wide { facts }
        }
    }
}

// MARK: Rows

/// A strip for lists. The strip is the progress bar, as in the Fill card.
struct EventStrip: View {
    let event: CountdownEvent
    let now: Date

    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        let h = event.headline(at: now)
        // A faded or tinted widget is drawn in one colour, where a solid strip
        // and the type on it would run together. The strip is thinned out to
        // a tint of the system's colour, and the type takes that colour whole.
        let flat = renderingMode != .fullColor
        HStack(alignment: .center, spacing: 8) {
            Image(systemName: event.symbol)
                .font(.system(size: 11, weight: .bold))
                .frame(width: 16)
            HStack(spacing: 4) {
                Text(event.displayTitle)
                    .font(Face.title(12))
                    .lineLimit(1)
                if let recurrence = event.recurrence {
                    Image(systemName: "repeat")
                        .font(.system(size: 8.5, weight: .bold))
                        .opacity(0.7)
                        .accessibilityLabel("Repeats \(recurrence.phrase)")
                }
                if event.isCountUp, event.climb(at: now).reached != nil {
                    Image(systemName: Milestone.symbol)
                        .font(.system(size: 7, weight: .bold))
                        .opacity(0.8)
                        .accessibilityLabel("Milestone")
                }
            }
            Spacer(minLength: 6)
            Text(h.value)
                .font(Face.numeral(h.value.hasDescender ? 19 : 22))
                .contentTransition(.numericText())
                .padding(.bottom, h.value.hasDescender ? -1 : -5)
            if !h.unit.isEmpty {
                Text(h.unit)
                    .font(Face.text(10))
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .foregroundStyle(flat ? AnyShapeStyle(.primary) : AnyShapeStyle(event.onSurface))
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, minHeight: 30, maxHeight: 34)
        .background {
            GeometryReader { geo in
                let progress = event.progress(at: now)
                ZStack(alignment: .trailing) {
                    if flat {
                        Color.primary.opacity(0.12)
                        Color.primary.opacity(0.18)
                            .frame(width: geo.size.width * progress)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        event.surface
                        event.remainderTint
                            .frame(width: geo.size.width * (1 - progress))
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 7))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(event.spoken(at: now))
    }
}

extension Text {
    /// Keep the surrounding words in their inherited face. DIN's capitals
    /// sit lower than Avenir's at the same point size.
    init(digits string: String, size: CGFloat) {
        var label = AttributedString(string)
        for range in string.ranges(of: OneOrMore(.digit)) {
            guard let run = Range(range, in: label) else { continue }
            label[run].font = Face.numeral(size * 1.18)
        }
        self.init(label)
    }
}
