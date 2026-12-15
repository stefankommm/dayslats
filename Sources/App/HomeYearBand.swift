import SwiftUI

/// The year on Home as one row of slats, a slat for each day. The days and
/// their colours come from `YearCalendar`, as in the Year in slats widget:
/// the day each countdown ends, every round of one that repeats and the day
/// a count-up began. Days gone are filled in, as on a card. Today is drawn as
/// in the widget, the one hollow, taller slat with a caret above it, so that
/// no event's colour, Ink least of all, can pass for it.
struct HomeYearBand: View {
    /// The events as saved: `YearCalendar` finds the rounds of repeating ones.
    let events: [CountdownEvent]
    let now: Date

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let year = YearCalendar(events: events, at: now)
        let marked = year.dayColorHex.compactMap { $0 }.count

        VStack(spacing: 5) {
            HStack {
                Text(year.yearLabel)
                Spacer()
                Text(digits: "\(year.daysLeft) " + Counted.text(
                    "headline.daysLeft", year.daysLeft, one: "day left", other: "days left"), size: 12)
                    .font(Face.title(12))
            }
            .font(Face.numeral(17))
            .contentTransition(.numericText())
            Canvas { context, size in draw(year, in: &context, size: size) }
                .frame(height: 30)
                // Time runs left to right in every language, as on the cards.
                .environment(\.layoutDirection, .leftToRight)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(year, marked: marked))
    }

    /// "2027, day 41 of 365, 324 days left, 12 days with events", each
    /// count in its own plural.
    private func spoken(_ year: YearCalendar, marked: Int) -> String {
        [
            year.yearLabel,
            "day \(year.todayIndex + 1) of \(year.totalDays)",
            "\(year.daysLeft) " + Counted.text(
                "headline.daysLeft", year.daysLeft, one: "day left", other: "days left"),
            Counted.text("year.eventDays", marked, one: "%lld day with events", other: "%lld days with events"),
        ].joined(separator: ", ")
    }

    private func draw(_ year: YearCalendar, in context: inout GraphicsContext, size: CGSize) {
        let pitch = size.width / CGFloat(year.totalDays)
        func centre(_ day: Int) -> CGFloat { (CGFloat(day) + 0.5) * pitch }

        // Today: wider than a day, so that it can be hollow.
        let stroke: CGFloat = 1.5
        let today = CGRect(x: centre(year.todayIndex) - 3.5, y: 7, width: 7, height: 23)
        // The days under today's slat are left out, so that it stays hollow.
        let hidden = today.insetBy(dx: -1, dy: 0)

        for day in 0..<year.totalDays where day != year.todayIndex {
            let slat = CGRect(x: CGFloat(day) * pitch, y: 11, width: max(0.8, pitch * 0.7), height: 15)
            guard slat.maxX <= hidden.minX || slat.minX >= hidden.maxX else { continue }
            let past = day < year.todayIndex
            context.fill(Path(slat), with: .color(.primary.opacity(past ? 0.65 : 0.18)))
        }
        // Event days over them: a little wider and taller, in their colour.
        // One that falls within a few days of today is set just beside its
        // slat, so that it is neither hidden nor drawn inside it.
        let clear = today.width / 2 + 2
        for day in 0..<year.totalDays where day != year.todayIndex {
            guard let hex = year.dayColorHex[day] else { continue }
            var x = centre(day)
            if abs(x - today.midX) < clear { x = today.midX + (day > year.todayIndex ? clear : -clear) }
            let mark = CGRect(x: x - 1.5, y: 9, width: 3, height: 19)
            context.fill(
                Path(mark),
                with: .color(YearInSlats.slatColor(hex: hex, scheme: scheme, fullColor: true)))
        }

        if let hex = year.dayColorHex[year.todayIndex] {
            context.fill(
                Path(today.insetBy(dx: stroke, dy: stroke)),
                with: .color(YearInSlats.slatColor(hex: hex, scheme: scheme, fullColor: true)))
        }
        context.stroke(
            Path(today.insetBy(dx: stroke / 2, dy: stroke / 2)),
            with: .color(.primary), lineWidth: stroke)

        var caret = Path()
        let x = centre(year.todayIndex)
        caret.move(to: CGPoint(x: x - 3.5, y: 0))
        caret.addLine(to: CGPoint(x: x + 3.5, y: 0))
        caret.addLine(to: CGPoint(x: x, y: 4.5))
        caret.closeSubpath()
        context.fill(caret, with: .color(.primary))
    }
}
