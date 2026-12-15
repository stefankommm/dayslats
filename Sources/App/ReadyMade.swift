import SwiftUI

// Countdowns that are ready to add, so nobody has to think of one first: time
// itself, which never runs out, the dates everyone has, and starters that
// need only a date, some of them counting up from it. Everything here is
// worked out from today's date and the reader's region. Nothing is looked up.

struct ReadyMade: Identifiable {
    enum Group: CaseIterable {
        case time, since, dates, yours

        var label: String {
            switch self {
            case .time: return String(localized: "Time itself")
            case .since: return String(localized: "Counting up")
            case .dates: return String(localized: "Dates everyone has")
            case .yours: return String(localized: "Yours, with a date")
            }
        }

        /// The groups as the gallery lays them out, a column to each list.
        /// Counting up shares a column with time itself: both are about time
        /// passing, and the two short groups together are about as tall as
        /// each of the others.
        static let columns: [[Group]] = [[.time, .since], [.dates], [.yours]]
    }

    enum When {
        /// A stretch of the calendar, which starts over by itself.
        case period(Period)
        /// The next weekend, as the reader's region counts weekends.
        case weekend
        /// The same day every year.
        case yearly(month: Int, day: Int)
        /// Only its owner knows: the form asks.
        case ask(Recurrence?)
        /// A day behind, which only its owner knows, to count up from: the
        /// form asks.
        case since
    }

    let id: String
    let title: String
    let symbol: String
    let colorHex: String
    let style: CardStyle
    let group: Group
    let when: When

    /// True for a starter such as Birthday, which is not an event until it
    /// has been given its date.
    var asksForDate: Bool {
        switch when {
        case .ask, .since: return true
        default: return false
        }
    }

    /// The event this makes on the day of `now`. `base` gives the id and the
    /// slot, and the dates of a starter that has to ask for its own.
    func event(at now: Date, from base: CountdownEvent = CountdownEvent()) -> CountdownEvent {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        var event = base
        event.title = title
        event.symbol = symbol
        event.colorHex = colorHex
        event.style = style
        event.period = nil
        event.countsUp = nil
        switch when {
        case .period(let period):
            // No name of its own: it is called after the stretch it is on.
            event.title = ""
            event.period = period
            event.recurrence = period.recurrence
            return event.resolved(at: now)
        case .weekend:
            // On a Saturday it reads "Today"; on the Sunday it has started
            // over: the weekend it is in began yesterday, and the round on
            // now is the one to next Saturday.
            let end = cal.dateIntervalOfWeekend(containing: now)?.start
                ?? cal.nextWeekend(startingAfter: now)?.start
                ?? cal.date(byAdding: .day, value: 7, to: today) ?? today
            event.end = end
            event.start = cal.date(byAdding: .day, value: -7, to: end) ?? today
            event.recurrence = .weekly
            return event.resolved(at: now)
        case .yearly(let month, let day):
            // The next one, today's included, counted from the one before:
            // the card shows how far through the wait the year already is.
            let end = cal.nextDate(
                after: today.addingTimeInterval(-1), matching: DateComponents(month: month, day: day),
                matchingPolicy: .nextTime) ?? today
            event.end = end
            event.start = cal.date(byAdding: .year, value: -1, to: end) ?? today
            event.recurrence = .yearly
        case .ask(let recurrence):
            event.recurrence = recurrence
        case .since:
            // From today until the form is given the day it started.
            event = event.counting(up: true, at: now)
        }
        return event
    }

    /// True for an event this could have made. A stretch of the calendar is
    /// known by its period; anything else by its name and the way it counts,
    /// whatever was done to its dates and colour since. A count-up called
    /// Christmas is not the Christmas countdown.
    func matches(_ event: CountdownEvent) -> Bool {
        if case .period(let period) = when { return event.period == period && !event.isCountUp }
        return event.period == nil
            && event.isCountUp == countsUp
            && event.title.trimmingCharacters(in: .whitespacesAndNewlines)
                .caseInsensitiveCompare(title) == .orderedSame
    }

    /// True for a starter that counts up from its date.
    var countsUp: Bool {
        if case .since = when { return true }
        return false
    }

    /// The event in the list that this would make a second time. Never one
    /// for a starter: a second birthday is somebody else's.
    func existing(in events: [CountdownEvent]) -> CountdownEvent? {
        asksForDate ? nil : events.first(where: matches)
    }

    // MARK: The table

    static let newYear = ReadyMade(
        id: "new-year", title: String(localized: "New Year"), symbol: "sparkles",
        colorHex: "#2346E8", style: .bar, group: .dates, when: .yearly(month: 1, day: 1))

    static let all: [ReadyMade] = {
        var list = [
            ReadyMade(
                id: "year", title: String(localized: "This year"), symbol: "hourglass",
                colorHex: "#17171C", style: .dots, group: .time, when: .period(.year)),
            ReadyMade(
                id: "quarter", title: String(localized: "This quarter"), symbol: "briefcase.fill",
                colorHex: "#6B3FA0", style: .ring, group: .time, when: .period(.quarter)),
            ReadyMade(
                id: "month", title: String(localized: "This month"), symbol: "calendar",
                colorHex: "#2346E8", style: .bar, group: .time, when: .period(.month)),
            ReadyMade(
                id: "week", title: String(localized: "This week"), symbol: "figure.run",
                colorHex: "#12735F", style: .bar, group: .time, when: .period(.week)),
            ReadyMade(
                id: "weekend", title: String(localized: "The weekend"), symbol: "sun.max.fill",
                colorHex: "#F5B700", style: .gradient, group: .time, when: .weekend),
            ReadyMade(
                id: "new-job", title: String(localized: "New job"), symbol: "briefcase.fill",
                colorHex: "#F27B21", style: .dots, group: .since, when: .since),
            ReadyMade(
                id: "smoke-free", title: String(localized: "Smoke-free"), symbol: "leaf.fill",
                colorHex: "#E3E6EA", style: .bar, group: .since, when: .since),
            newYear,
            ReadyMade(
                id: "christmas", title: String(localized: "Christmas"), symbol: "gift.fill",
                colorHex: "#E23D28", style: .dots, group: .dates, when: .yearly(month: 12, day: 25)),
            ReadyMade(
                id: "halloween", title: String(localized: "Halloween"), symbol: "star.fill",
                colorHex: "#F27B21", style: .number, group: .dates, when: .yearly(month: 10, day: 31)),
            ReadyMade(
                id: "valentine", title: String(localized: "Valentine’s Day"), symbol: "heart.fill",
                colorHex: "#D43A8C", style: .ring, group: .dates, when: .yearly(month: 2, day: 14)),
            ReadyMade(
                id: "spring", title: String(localized: "Spring"), symbol: "leaf.fill",
                colorHex: "#12735F", style: .gradient, group: .dates,
                when: isSouthern ? .yearly(month: 9, day: 23) : .yearly(month: 3, day: 20)),
            ReadyMade(
                id: "summer", title: String(localized: "Summer"), symbol: "sun.max.fill",
                colorHex: "#F5B700", style: .ring, group: .dates,
                when: isSouthern ? .yearly(month: 12, day: 21) : .yearly(month: 6, day: 21)),
        ]
        if let last = region.flatMap({ taxYearEnds[$0] }) {
            list.append(ReadyMade(
                id: "tax-year", title: String(localized: "Tax year end"), symbol: "banknote.fill",
                colorHex: "#17171C", style: .bar, group: .dates, when: .yearly(month: last.month, day: last.day)))
        }
        return list + [
            ReadyMade(
                id: "birthday", title: String(localized: "Birthday"), symbol: "birthday.cake.fill",
                colorHex: "#D43A8C", style: .number, group: .yours, when: .ask(.yearly)),
            ReadyMade(
                id: "anniversary", title: String(localized: "Anniversary"), symbol: "heart.fill",
                colorHex: "#E23D28", style: .ring, group: .yours, when: .ask(.yearly)),
            ReadyMade(
                id: "payday", title: String(localized: "Payday"), symbol: "banknote.fill",
                colorHex: "#12735F", style: .gradient, group: .yours, when: .ask(.monthly)),
            ReadyMade(
                id: "rent", title: String(localized: "Rent"), symbol: "house.fill",
                colorHex: "#6B3FA0", style: .gradient, group: .yours, when: .ask(.monthly)),
            ReadyMade(
                id: "trip", title: String(localized: "Holiday"), symbol: "airplane",
                colorHex: "#2346E8", style: .gradient, group: .yours, when: .ask(nil)),
            ReadyMade(
                id: "deadline", title: String(localized: "Deadline"), symbol: "flag.checkered",
                colorHex: "#F27B21", style: .bar, group: .yours, when: .ask(nil)),
        ]
    }()

    /// The region the Mac is set to, "GB" or "AU", which is all that is
    /// known of where its owner lives.
    private static let region = Locale.current.region?.identifier

    /// The last day of the tax year for people, where it is not the last day
    /// of the calendar year and falls on the same date every year.
    private static let taxYearEnds: [String: (month: Int, day: Int)] = [
        "GB": (4, 5), "AU": (6, 30), "NZ": (3, 31), "IN": (3, 31), "HK": (3, 31),
        "PK": (6, 30), "BD": (6, 30),
    ]

    /// Where spring begins in September. The seasons begin on the equinox or
    /// solstice, which moves by a day from year to year: the dates above are
    /// the usual ones, and can be a day out.
    private static let isSouthern = region.map {
        [
            "AR", "AU", "BO", "BR", "BW", "CL", "FJ", "LS", "MG", "MU", "MZ", "NA", "NZ", "PE", "PY",
            "SZ", "UY", "ZA", "ZM", "ZW",
        ].contains($0)
    } ?? false
}

// MARK: Gallery

/// The ready-made countdowns as small cards, a column to each group. Used
/// beside the form in the New Event sheet and in the main pane while no event
/// is open.
struct ReadyGallery: View {
    @EnvironmentObject private var model: AppModel
    /// How wide a card is: narrow beside the form, wider in the main pane.
    let cardWidth: CGFloat
    /// The one the form is filled from, in the sheet.
    var chosen: ReadyMade.ID? = nil
    let pick: (ReadyMade) -> Void

    /// The width the three columns and the gaps between them come to.
    static func width(cardWidth: CGFloat) -> CGFloat {
        let columns = CGFloat(ReadyMade.Group.columns.count)
        return columns * cardWidth + (columns - 1) * gap
    }

    private static let gap: CGFloat = 10

    var body: some View {
        HStack(alignment: .top, spacing: Self.gap) {
            ForEach(ReadyMade.Group.columns, id: \.self) { column in
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(column, id: \.self) { group in
                        Text(group.label)
                            .font(Face.text(11))
                            .foregroundStyle(Color.quiet)
                            .lineLimit(1)
                            // A second group in a column stands a little apart.
                            .padding(.top, group == column.first ? 0 : 8)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(ReadyMade.all.filter { $0.group == group }) { ready in
                            let added = ready.existing(in: model.events) != nil
                            Button {
                                pick(ready)
                            } label: {
                                ReadyCard(
                                    ready: ready, now: model.now, width: cardWidth,
                                    added: added, chosen: chosen == ready.id)
                            }
                            .buttonStyle(Springy(scale: 0.95))
                            .help(added ? String(localized: "Already in your list") : "")
                        }
                    }
                }
                .frame(width: cardWidth, alignment: .leading)
            }
        }
    }
}

/// One ready-made countdown in its own colour, with today's count on it. The
/// card is its own progress bar, as a row in the All events widget is. A
/// starter that has no date yet says how often it would come round.
struct ReadyCard: View {
    let ready: ReadyMade
    let now: Date
    let width: CGFloat
    /// True when the list has this one already: it wears a tick.
    var added = false
    var chosen = false

    static let height: CGFloat = 56

    var body: some View {
        let event = ready.event(at: now).resolved(at: now)
        let h = event.headline(at: now)
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        let ring = RoundedRectangle(cornerRadius: 14, style: .continuous)
        Hovering { hovered in
            VStack(alignment: .leading, spacing: 0) {
                Text(ready.title)
                    .font(Face.title(11.5))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
                HStack(alignment: .lastTextBaseline, spacing: 3) {
                    if ready.asksForDate {
                        Text(rhythm(event))
                            .font(Face.text(10.5))
                            .opacity(0.85)
                    } else {
                        Text(h.value)
                            .font(Face.numeral(h.value.hasDescender ? 21 : 25))
                            .padding(.bottom, h.value.hasDescender ? -1 : -6)
                        Text(h.unit)
                            .font(Face.text(10))
                            .lineLimit(1)
                            .fixedSize()
                    }
                    Spacer(minLength: 2)
                    Image(systemName: added ? "checkmark.circle.fill" : ready.symbol)
                        .font(.system(size: 11, weight: .bold))
                        .opacity(0.9)
                }
            }
            .foregroundStyle(event.onSurface)
            .padding(.horizontal, 9)
            .padding(.top, 7)
            .padding(.bottom, 8)
            .frame(width: width, height: Self.height)
            .background {
                GeometryReader { geo in
                    ZStack(alignment: .trailing) {
                        event.surface
                        if !ready.asksForDate {
                            event.remainderTint.frame(width: geo.size.width * (1 - event.progress(at: now)))
                        }
                    }
                }
            }
            .clipShape(shape)
            .hairline(shape)
            // The frame round the chosen one, as round the chosen style.
            .padding(3)
            .overlay(
                ring.strokeBorder(Color.primary.opacity(chosen ? 1 : hovered ? 0.22 : 0), lineWidth: 2)
                    .animation(Motion.hover, value: hovered)
                    .animation(Motion.quick, value: chosen))
            .padding(-3)
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(event))
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    /// "Yearly", "Monthly", or "One-off" for a trip or a deadline. A
    /// count-up has no rhythm: it says which way it counts.
    private func rhythm(_ event: CountdownEvent) -> String {
        if event.isCountUp { return String(localized: "Counts up") }
        guard let recurrence = event.recurrence else { return String(localized: "One-off") }
        return recurrence.phrase.prefix(1).uppercased() + recurrence.phrase.dropFirst()
    }

    private func spoken(_ event: CountdownEvent) -> String {
        if ready.asksForDate { return String(localized: "\(ready.title), \(rhythm(event)), needs a date") }
        let text = ready.title == event.displayTitle
            ? event.spoken(at: now) : "\(ready.title), \(event.spoken(at: now))"
        return added ? String(localized: "\(text), already in your list") : text
    }
}
