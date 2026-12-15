import Foundation

enum CardStyle: String, Codable, CaseIterable, Identifiable {
    case bar, dots, tally, gradient, ring, number

    var id: String { rawValue }

    /// A style this version does not know, saved by a newer one, is drawn as
    /// Slats. Otherwise that one event would make the whole file unreadable.
    init(from decoder: Decoder) throws {
        self = CardStyle(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .bar
    }

    var label: String {
        switch self {
        case .bar: return "Slats"
        case .dots: return "Grid"
        case .tally: return "Tally"
        case .gradient: return "Fill"
        case .ring: return "Dial"
        case .number: return "Numeral"
        }
    }
}

/// Words that change with a count: "1 day left", "2 days left". English has
/// two forms and other languages have more, so each is looked up by key in
/// Localizable.stringsdict, where a translation gives its own. The English
/// given at the call is the fallback, for a build without that file.
enum Counted {
    static func days(_ count: Int) -> String {
        text("milestone.days", count, one: "%lld day", other: "%lld days")
    }

    static func text(_ key: String, _ count: Int, one: String, other: String) -> String {
        let format = Bundle.main.localizedString(forKey: key, value: count == 1 ? one : other, table: nil)
        return String.localizedStringWithFormat(format, count)
    }
}

/// How often an event comes round again once it has ended: every so many
/// days, weeks, months or years.
struct Recurrence: Codable, Hashable {
    enum Unit: String, Codable, CaseIterable, Identifiable {
        case day, week, month, year

        var id: String { rawValue }

        /// "week" or "weeks", to follow a count.
        func name(for count: Int) -> String {
            switch self {
            case .day: return Counted.text("unit.day", count, one: "day", other: "days")
            case .week: return Counted.text("unit.week", count, one: "week", other: "weeks")
            case .month: return Counted.text("unit.month", count, one: "month", other: "months")
            case .year: return Counted.text("unit.year", count, one: "year", other: "years")
            }
        }
    }

    var every = 1
    var unit: Unit

    static let weekly = Recurrence(unit: .week)
    static let monthly = Recurrence(unit: .month)
    static let yearly = Recurrence(unit: .year)
    /// The choices offered by name. Anything else is a custom repeat.
    static let presets = [weekly, monthly, yearly]

    /// The most a custom repeat can be set to.
    static let longest = 999

    /// The least a repeat can be set to. Every day would not count down: the
    /// event would read "Today" on each of its days.
    var least: Int { unit == .day ? 2 : 1 }

    /// `every`, kept to a count that can be stepped by: a file edited by hand
    /// could hold zero.
    var count: Int { min(Self.longest, max(least, every)) }

    /// "monthly", or "every 10 days": reads on after "Repeats".
    var phrase: String {
        guard count > 1 else {
            switch unit {
            case .day: return String(localized: "daily")
            case .week: return String(localized: "weekly")
            case .month: return String(localized: "monthly")
            case .year: return String(localized: "yearly")
            }
        }
        switch unit {
        case .day: return Counted.text("every.day", count, one: "every %lld day", other: "every %lld days")
        case .week: return Counted.text("every.week", count, one: "every %lld week", other: "every %lld weeks")
        case .month: return Counted.text("every.month", count, one: "every %lld month", other: "every %lld months")
        case .year: return Counted.text("every.year", count, one: "every %lld year", other: "every %lld years")
        }
    }

    /// One round, as a calendar step.
    fileprivate var step: (component: Calendar.Component, count: Int) {
        switch unit {
        case .day: return (.day, count)
        case .week: return (.day, 7 * count)
        case .month: return (.month, count)
        case .year: return (.year, count)
        }
    }
}

/// A stretch of the calendar that an event can follow in place of dates of
/// its own: this year, this month. Such an event never runs out. Its round is
/// read off the calendar each time, not counted on from saved dates, so a
/// month ends on its own last day whatever the month before it did.
enum Period: String, Codable, CaseIterable, Identifiable {
    case year, quarter, month, week

    var id: String { rawValue }

    /// The stretch `now` falls in, from its first midnight to the first
    /// midnight of the one after. A week begins on the day the reader's
    /// calendar begins it.
    func interval(containing now: Date) -> DateInterval {
        let cal = Calendar.current
        let unit: Calendar.Component
        switch self {
        case .year: unit = .year
        case .month: unit = .month
        case .week: unit = .weekOfYear
        case .quarter:
            // Counted in months by hand: three from January, April, July or October.
            let parts = cal.dateComponents([.year, .month], from: now)
            let first = ((parts.month ?? 1) - 1) / 3 * 3 + 1
            let start = cal.date(from: DateComponents(year: parts.year, month: first)) ?? cal.startOfDay(for: now)
            return DateInterval(start: start, end: cal.date(byAdding: .month, value: 3, to: start) ?? start)
        }
        return cal.dateInterval(of: unit, for: now)
            ?? DateInterval(start: cal.startOfDay(for: now), end: cal.dayAfter(now))
    }

    /// What the stretch holding `date` is called: "2026", "Q4 2026",
    /// "December", "This week". The name of an event that has none of its own.
    func name(for date: Date) -> String {
        let year = date.formatted(.dateTime.year())
        switch self {
        case .year: return year
        case .quarter:
            let quarter = (Calendar.current.component(.month, from: date) - 1) / 3 + 1
            return String(localized: "Q\(quarter) \(year)")
        case .month: return date.formatted(.dateTime.month(.wide))
        case .week: return String(localized: "This week")
        }
    }

    /// The name as it reads on after "days left of".
    func phrase(for date: Date) -> String {
        self == .week ? String(localized: "this week") : name(for: date)
    }

    /// How often a new round begins. Saved with the event, so the repeat mark
    /// and the wording for a repeating event hold, and a version from before
    /// periods still starts it over about when it should.
    var recurrence: Recurrence {
        switch self {
        case .year: return .yearly
        case .quarter: return Recurrence(every: 3, unit: .month)
        case .month: return .monthly
        case .week: return .weekly
        }
    }
}

extension Calendar {
    /// Midnight after the given moment.
    func dayAfter(_ date: Date) -> Date {
        let day = startOfDay(for: date)
        return self.date(byAdding: .day, value: 1, to: day) ?? day.addingTimeInterval(86400)
    }
}

/// A round count that a count-up reaches: 100 days, 2 years.
struct Milestone: Hashable {
    /// Days from the start day to the day it is reached.
    let days: Int
    /// The day it is reached.
    let date: Date
    /// Set for an anniversary, which is counted in years.
    var years: Int? = nil

    /// The day counts that are marked in the first year. After them come the
    /// anniversaries, one a year, for as long as the count runs.
    static let inDays = [10, 30, 50, 100, 200]

    /// "100 days", "2 years".
    var label: String {
        if let years { return Counted.text("milestone.years", years, one: "%lld year", other: "%lld years") }
        return Counted.days(days)
    }
}

/// Where a count-up stands on one day: how far it has come, and between
/// which two milestones. A count-up has no end to measure progress against,
/// so its cards draw the way to the next milestone and start over from there.
struct Climb {
    /// Whole days since the start day.
    let days: Int
    /// The milestone reached on this very day, if there is one.
    let reached: Milestone?
    /// The next milestone still to come.
    let next: Milestone
    /// How many days the stretch on show is long: from the last milestone to
    /// the next, or on a milestone day, the stretch that ends today.
    let length: Int
    /// The share of that stretch behind, from 0 to 1. Full on a milestone day.
    let progress: Double
}

/// The big number on a card and the words beside it.
struct Headline {
    /// The number, or a word on the end day: "Today", "Done".
    let value: String
    /// "days left". Empty when the value says it all.
    let unit: String
    /// True when the value is a word, not a count.
    var isWord = false
    /// True when the count is of hours, on the last day.
    var isHours = false
    /// The count behind the value: days or hours left, or days since the end.
    /// Nil for a word. For a count-up, always the days since its start, also
    /// on an anniversary, when the value is the years.
    var count: Int? = nil
}

/// A completed count-up. Keep the calendar count as it was when the run
/// ended, even if the Mac later changes time zone.
struct PastRun: Codable, Hashable {
    let start: Date
    let end: Date
    let days: Int
}

/// Saved as JSON. A field added later has to be optional, as `slot`,
/// `recurrence`, `period` and `countsUp` are: the events file of someone
/// updating does not have it yet, and a file missing a field that is not
/// optional cannot be read. A new field is also read in `init(from:)`, below.
struct CountdownEvent: Codable, Identifiable, Hashable {
    static let slotCount = 4

    var id = UUID()
    var title = "New event"
    var symbol = "flag.checkered"
    var start = Calendar.current.startOfDay(for: Date())
    var end = Calendar.current.date(
        byAdding: .day, value: 30, to: Calendar.current.startOfDay(for: Date()))!
    var style = CardStyle.bar
    var colorHex = "#2346E8"
    /// Which "Slot N" widget shows this event (1...slotCount), or nil for none.
    var slot: Int? = nil
    /// Set for an event pinned to the Wall widget: pinned events come first
    /// there, lowest number first. Optional, so older files still load.
    var pinOrder: Int? = nil
    /// Set for an event that starts over when it ends, such as rent. Optional,
    /// so files saved before repeating existed still load.
    var recurrence: Recurrence? = nil
    /// Set for an event that follows the calendar, such as this year: its
    /// dates are read off the calendar, and the saved ones are only what they
    /// were when it was added. Optional, so files saved before it still load.
    var period: Period? = nil
    /// True for an event that counts up from its start date and never ends:
    /// days since a first day at work, or a last cigarette. Optional, so files
    /// saved before counting up existed still load, and left out of the file
    /// for a countdown. Read it through `isCountUp`.
    ///
    /// A count-up has no end, does not repeat and follows no stretch of the
    /// calendar. `end` stays in the file, because every version needs it
    /// there to read the event; an older Dayslats shows a count-up as a
    /// countdown that ended on that day.
    var countsUp: Bool? = nil
    /// Oldest first. The live run is still just the event's start date.
    private(set) var runs: [PastRun]? = nil

    var isCountUp: Bool { countsUp == true }

    /// True when the event has been given a name.
    var hasOwnTitle: Bool { !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// What an event with no name is called. One that follows the calendar is
    /// called after the stretch it is on, "2026" or "December", so the name
    /// moves on with it. Read it from the event as `resolved(at:)`.
    var placeholderTitle: String { period?.name(for: start) ?? "Untitled" }

    /// The name to show: never blank.
    var displayTitle: String { hasOwnTitle ? title : placeholderTitle }

    /// Calendar days from the start day to the end day. A stretch of the
    /// calendar ends with its last day, which is one of its days too.
    var spanDays: Int {
        let cal = Calendar.current
        let days = cal.dateComponents(
            [.day], from: cal.startOfDay(for: start), to: cal.startOfDay(for: end)).day ?? 0
        return period == nil ? days : days + 1
    }

    /// Share of the start-to-end span that has passed, clamped to 0...1. For
    /// a count-up, the share of the way to its next milestone.
    func progress(at now: Date) -> Double {
        if isCountUp { return climb(at: now).progress }
        let total = end.timeIntervalSince(start)
        guard total > 0 else { return now >= end ? 1 : 0 }
        return min(1, max(0, now.timeIntervalSince(start) / total))
    }

    /// A count-up is never over.
    func isOver(at now: Date) -> Bool { !isCountUp && now >= end }

    /// Whole days until the start day, for an event that has not begun. Nil
    /// once it has.
    func daysUntilStart(at now: Date) -> Int? {
        let cal = Calendar.current
        let days = cal.dateComponents(
            [.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: start)).day ?? 0
        return days > 0 ? days : nil
    }

    /// Where a click on a widget showing this event leads: the app, on this event.
    var link: URL { URL(string: "dayslats://event/\(id.uuidString)")! }

    /// The id in a link made by `link`, or nil for any other address.
    static func id(from link: URL) -> UUID? {
        guard link.scheme == "dayslats", link.host == "event" else { return nil }
        return UUID(uuidString: link.lastPathComponent)
    }

    /// What to save when this event, shown as `resolved(at: now)`, was edited
    /// into `edited`.
    ///
    /// A repeating event on a later round is shown with that round's dates,
    /// but every round is counted from the end date the event was given. That
    /// date is kept until the end date itself is moved, the repeat is turned
    /// off, or the event gets a different repeat after it has rolled over. In
    /// each of those the round on show becomes the dates to count from, so
    /// the date the event is due on does not move under the edit.
    func saving(_ edited: CountdownEvent, at now: Date) -> CountdownEvent {
        // A count-up is saved as it is edited: it has no rounds.
        guard !edited.isCountUp else { return edited }
        let shown = resolved(at: now)
        guard let repeats = edited.recurrence, edited.end == shown.end else { return edited }
        if let was = recurrence, was != repeats, shown.end != end { return edited }
        var next = edited
        next.end = end
        // Where the round on show starts when no start date falls inside it:
        // the end of the round before, if there was one.
        var bare = self
        bare.start = .distantPast
        if edited.start == shown.start {
            next.start = start
        } else if edited.start < bare.resolved(at: now).start {
            // A round cannot start before the one ahead of it ends, so the
            // round on show becomes the first.
            next.end = shown.end
        }
        return next
    }

    /// True once the end day is over. Through that day the event still counts
    /// as current: it is the day the wait was for. A repeating event, seen
    /// through `resolved(at:)`, is never finished, and nor is a count-up.
    func isFinished(at now: Date) -> Bool { !isCountUp && now >= Calendar.current.dayAfter(end) }

    /// The event as it stands at `now`. A repeating event that has ended is
    /// moved on to its current round: it starts where the last round ended and
    /// ends one repeat later. It reads "Today" through its end
    /// day and rolls over at midnight. A start date that falls inside the
    /// round that is running holds for that round.
    ///
    /// Nothing is written back. Every round is counted from the dates the event
    /// was given, so rent due on the 31st falls on 28 February and on 31 March
    /// again, and the widgets, which cannot write, roll over without the app.
    ///
    /// An event that follows the calendar is on the stretch that holds `now`.
    /// It ends with the last second of the last day, so the count is of the
    /// days after today, "17 days left of 2026" on 14 December, and the next
    /// stretch begins at midnight with no "Today" in between.
    func resolved(at now: Date) -> CountdownEvent {
        let cal = Calendar.current
        if let period {
            let round = period.interval(containing: now)
            var copy = self
            copy.start = round.start
            copy.end = round.end.addingTimeInterval(-1)
            return copy
        }
        guard !isCountUp, let step = recurrence?.step, now >= cal.dayAfter(end) else { return self }
        func ending(_ round: Int) -> Date {
            cal.date(byAdding: step.component, value: round * step.count, to: end) ?? end
        }
        // Whole rounds since the first end, less one: month ends of unequal
        // length can put the count one round ahead.
        let passed = (cal.dateComponents([step.component], from: end, to: now)
            .value(for: step.component) ?? 0) / step.count
        var round = max(1, passed - 1)
        let last = round + 3
        while round < last, now >= cal.dayAfter(ending(round)) { round += 1 }
        var copy = self
        copy.start = start < ending(round) ? max(ending(round - 1), start) : ending(round - 1)
        copy.end = ending(round)
        return copy
    }

    /// When the event ends, short enough for a card: "Thu 17 Dec", with the
    /// year when it is not this one, or the time while it is still to come
    /// today. Through the end day it stays the plain date, beside "Done today"
    /// or a repeating event's "Today"; "Ended" comes with the days since.
    func endLabel(at now: Date) -> String {
        let cal = Calendar.current
        // Not for a stretch of the calendar: its last day ends at midnight,
        // which is no time worth giving.
        if period == nil, now < end, cal.isDate(end, inSameDayAs: now) {
            return String(localized: "Today, \(end.formatted(date: .omitted, time: .shortened))")
        }
        let day = Self.shortDay(end, at: now)
        return isFinished(at: now) ? String(localized: "Ended \(day)") : day
    }

    /// A day, short enough for a card: "Thu 17 Dec", with the year when it is
    /// not this one; "17 Dec" without the weekday.
    static func shortDay(_ date: Date, at now: Date, weekday: Bool = true) -> String {
        let cal = Calendar.current
        var format = Date.FormatStyle.dateTime.day().month(.abbreviated)
        if weekday { format = format.weekday(.abbreviated) }
        if cal.component(.year, from: date) != cal.component(.year, from: now) {
            format = format.year()
        }
        return date.formatted(format)
    }

    // MARK: Counting up

    static let runLimit = 100

    var bestRun: Int? { runs?.lazy.map(\.days).max() }

    /// The day one run ends is day zero of the next. Like the count on
    /// the card this counts midnights, even across a change of the clocks.
    mutating func startOver(on date: Date, at now: Date) {
        let cal = Calendar.current
        let day = cal.startOfDay(for: date)
        guard isCountUp, day >= cal.startOfDay(for: start), day <= now else { return }
        let run = PastRun(start: start, end: day, days: climb(at: day).days)
        runs = Array(((runs ?? []) + [run]).suffix(Self.runLimit))
        start = day
        end = day
    }

    mutating func removeRun(at index: Int) {
        guard runs?.indices.contains(index) == true else { return }
        runs?.remove(at: index)
        if runs?.isEmpty == true { runs = nil }
    }

    /// The event as the other kind. Counting up starts today at the latest,
    /// and drops the repeat and the stretch of the calendar, which it has no
    /// use for. Counting down again needs an end that is still to come, and
    /// gets one a month from today when the end it has is not.
    func counting(up: Bool, at now: Date) -> CountdownEvent {
        guard up != isCountUp else { return self }
        let cal = Calendar.current
        var copy = self
        copy.countsUp = up ? true : nil
        if up {
            copy.recurrence = nil
            copy.period = nil
            copy.start = min(start, cal.startOfDay(for: now))
        } else if end <= now {
            copy.end = cal.date(byAdding: .month, value: 1, to: cal.startOfDay(for: now)) ?? end
        }
        return copy
    }

    /// Where a count-up stands at `now`. Days are calendar days, so the count
    /// goes up at midnight whatever time of day the start was.
    func climb(at now: Date) -> Climb {
        let cal = Calendar.current
        let first = cal.startOfDay(for: start)
        let days = max(0, cal.dateComponents([.day], from: first, to: cal.startOfDay(for: now)).day ?? 0)
        // Milestones by number: the day counts, then the anniversaries. An
        // anniversary is the same date a year on, 365 days or 366.
        func milestone(_ index: Int) -> Milestone {
            if index < Milestone.inDays.count {
                let count = Milestone.inDays[index]
                return Milestone(days: count, date: cal.date(byAdding: .day, value: count, to: first) ?? first)
            }
            let years = index - Milestone.inDays.count + 1
            let date = cal.date(byAdding: .year, value: years, to: first) ?? first
            return Milestone(
                days: cal.dateComponents([.day], from: first, to: date).day ?? 365 * years,
                date: date, years: years)
        }
        // The first milestone not yet behind. After the first year the search
        // starts at the last anniversary, not at ten days.
        let years = cal.dateComponents([.year], from: first, to: cal.startOfDay(for: now)).year ?? 0
        var index = years > 0 ? Milestone.inDays.count + years - 1 : 0
        while milestone(index).days < days { index += 1 }
        let ahead = milestone(index)
        let behind = index > 0 ? milestone(index - 1).days : 0
        if ahead.days == days {
            return Climb(
                days: days, reached: ahead, next: milestone(index + 1),
                length: ahead.days - behind, progress: 1)
        }
        return Climb(
            days: days, reached: nil, next: ahead, length: ahead.days - behind,
            progress: Double(days - behind) / Double(max(1, ahead.days - behind)))
    }

    /// The big number and its caption, e.g. ("42", "days left").
    func headline(at now: Date) -> Headline {
        // In the reader's own digits, without a thousands mark.
        func number(_ count: Int) -> String { count.formatted(.number.grouping(.never)) }
        if isCountUp {
            let climb = climb(at: now)
            // The start day itself has no days behind it to count.
            if climb.days == 0 {
                return Headline(value: String(localized: "Today"), unit: "", isWord: true, count: 0)
            }
            // A milestone day says so: "100 days today", "2 years today".
            if let years = climb.reached?.years {
                return Headline(
                    value: number(years),
                    unit: Counted.text("headline.yearsToday", years, one: "year today", other: "years today"),
                    count: climb.days)
            }
            if climb.reached != nil {
                return Headline(
                    value: number(climb.days),
                    unit: Counted.text("headline.daysToday", climb.days, one: "day today", other: "days today"),
                    count: climb.days)
            }
            return Headline(
                value: number(climb.days),
                unit: Counted.text("headline.daysSince", climb.days, one: "day since", other: "days since"),
                count: climb.days)
        }
        let cal = Calendar.current
        let days = cal.dateComponents(
            [.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: end)).day ?? 0

        if now >= end {
            // "Done" would be wrong for rent that is due, or a birthday.
            if days == 0 {
                return recurrence == nil
                    ? Headline(value: String(localized: "Done"), unit: String(localized: "today"), isWord: true)
                    : Headline(value: String(localized: "Today"), unit: "", isWord: true)
            }
            return Headline(
                value: number(-days),
                unit: Counted.text("headline.daysAgo", -days, one: "day ago", other: "days ago"),
                count: -days)
        }
        if days == 0 {
            let hours = Int(ceil(end.timeIntervalSince(now) / 3600))
            return Headline(
                value: number(hours),
                unit: Counted.text("headline.hoursLeft", hours, one: "hour left", other: "hours left"),
                isHours: true, count: hours)
        }
        return Headline(
            value: number(days),
            unit: Counted.text("headline.daysLeft", days, one: "day left", other: "days left"),
            count: days)
    }
}

extension CountdownEvent {
    /// Reads an event as the generated decoder would, except for a repeat
    /// this version cannot read, such as one in a unit a newer version added:
    /// the event is read as not repeating. Otherwise that one event would make
    /// the whole file unreadable.
    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        id = try fields.decode(UUID.self, forKey: .id)
        title = try fields.decode(String.self, forKey: .title)
        symbol = try fields.decode(String.self, forKey: .symbol)
        start = try fields.decode(Date.self, forKey: .start)
        end = try fields.decode(Date.self, forKey: .end)
        style = try fields.decode(CardStyle.self, forKey: .style)
        colorHex = try fields.decode(String.self, forKey: .colorHex)
        slot = try fields.decodeIfPresent(Int.self, forKey: .slot)
        pinOrder = try fields.decodeIfPresent(Int.self, forKey: .pinOrder)
        recurrence = try? fields.decodeIfPresent(Recurrence.self, forKey: .recurrence)
        // A period a newer version added is read as none: the event keeps
        // the dates and the repeat it was saved with.
        period = try? fields.decodeIfPresent(Period.self, forKey: .period)
        countsUp = try? fields.decodeIfPresent(Bool.self, forKey: .countsUp)
        // A count-up follows no stretch of the calendar: it has no end to
        // follow it with. A file edited by hand could ask for both.
        if isCountUp { period = nil }
        if let saved = try fields.decodeIfPresent([PastRun].self, forKey: .runs), !saved.isEmpty {
            runs = Array(saved.suffix(Self.runLimit))
        }
    }
}

enum EventStore {
    /// The user's real home folder. Inside the sandboxed widget, the usual
    /// home-directory APIs point at the widget's container instead. Looked up
    /// once: `getpwuid` is not safe to call from several widgets at a time.
    static let realHome: URL = {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: dir), isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
    }()

    /// Looked up once. `DAYSLATS_EVENTS` names another file, for trying the
    /// app out on events that are not the real ones; the widgets, in their
    /// sandbox, never see it.
    static let fileURL: URL = {
        if let path = ProcessInfo.processInfo.environment["DAYSLATS_EVENTS"], !path.isEmpty {
            return URL(fileURLWithPath: path)
        }
        return realHome.appendingPathComponent("Library/Application Support/Dayslats/events.json")
    }()

    /// The saved events, or none when there is no file or it cannot be read.
    static func load() -> [CountdownEvent] { (try? read()) ?? [] }

    /// The saved events, or nil when there is no file yet. Throws when there
    /// is a file that cannot be read as events, or when it cannot be told
    /// whether there is one.
    static func read() throws -> [CountdownEvent]? {
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch let error as NSError
            where error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoSuchFileError {
            return nil
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([CountdownEvent].self, from: data)
    }

    /// Copies a file that could not be read next to itself under a name of its
    /// own, so that a save may write over the original. Nil when the copy
    /// could not be made.
    ///
    /// Once per bad file: the file stays where it is until something is saved
    /// over it, so every launch until then finds it again, and a copy that
    /// already holds the same bytes is the one returned.
    static func keepUnreadableFile(at now: Date = Date()) -> URL? {
        let files = FileManager.default
        let folder = fileURL.deletingLastPathComponent()
        guard let bad = try? Data(contentsOf: fileURL) else { return nil }
        let kept = ((try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("events-unreadable-") && $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        if let same = kept.first(where: { (try? Data(contentsOf: $0)) == bad }) { return same }
        // In the time of day on the clock, as someone looking for the copy
        // would read it, not in UTC without saying so.
        let stamp = now.formatted(
            Date.ISO8601FormatStyle(timeZone: .current).year().month().day()
                .time(includingFractionalSeconds: false)
        ).replacingOccurrences(of: ":", with: "")
        // A second bad file in the same second gets a name of its own.
        for name in ["events-unreadable-\(stamp).json"] + (2...9).map({ "events-unreadable-\(stamp)-\($0).json" }) {
            let copy = folder.appendingPathComponent(name)
            guard !files.fileExists(atPath: copy.path) else { continue }
            return (try? bad.write(to: copy, options: .atomic)) != nil ? copy : nil
        }
        return nil
    }

    /// Writes the events. Returns what went wrong, or nil when they are saved.
    @discardableResult
    static func save(_ events: [CountdownEvent]) -> Error? {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            let data = try encoder.encode(events)
            // The write says so if the folder could not be made.
            try? FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: fileURL, options: .atomic)
            return nil
        } catch {
            return error
        }
    }

    /// Events as they stand at `now`: current countdowns first (soonest on
    /// top), then the count-ups (longest running on top), then finished
    /// countdowns.
    static func sorted(_ events: [CountdownEvent], at now: Date) -> [CountdownEvent] {
        func group(_ event: CountdownEvent) -> Int {
            event.isCountUp ? 1 : event.isFinished(at: now) ? 2 : 0
        }
        return events.map { $0.resolved(at: now) }.sorted { a, b in
            let aGroup = group(a), bGroup = group(b)
            if aGroup != bGroup { return aGroup < bGroup }
            switch aGroup {
            case 0: return a.end < b.end
            case 1: return a.start < b.start
            default: return a.end > b.end
            }
        }
    }

    /// The event the Next up widget shows: the one that ends soonest, of
    /// those still counting down. A one-off that ended earlier today reads
    /// "Done today", and gives way to anything still to come; it is shown
    /// only while nothing else is current. A repeating event due today reads
    /// "Today" and keeps its place: that day is what its wait was for. A
    /// count-up is never next: nothing about it is coming up.
    static func nextUp(_ events: [CountdownEvent], at now: Date) -> CountdownEvent? {
        let current = events.lazy.map { $0.resolved(at: now) }
            .filter { !$0.isCountUp && !$0.isFinished(at: now) }
        return current.filter { $0.recurrence != nil || !$0.isOver(at: now) }.min { $0.end < $1.end }
            ?? current.min { $0.end < $1.end }
    }

    static var sample: CountdownEvent {
        let cal = Calendar.current
        let year = cal.component(.year, from: Date())
        var event = CountdownEvent()
        event.title = "New Year \(year + 1)"
        event.symbol = "sparkles"
        event.start = cal.date(from: DateComponents(year: year, month: 1, day: 1))!
        event.end = cal.date(from: DateComponents(year: year + 1, month: 1, day: 1))!
        event.colorHex = "#2346E8"
        event.style = .bar
        return event
    }
}
