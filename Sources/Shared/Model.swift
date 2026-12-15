import Foundation

enum CardStyle: String, Codable, CaseIterable, Identifiable {
    case bar, dots, gradient, ring, number

    var id: String { rawValue }

    /// A style this version does not know, saved by a newer one, is drawn as
    /// Slats. Otherwise that one event would make the whole file unreadable.
    init(from decoder: Decoder) throws {
        self = Self.parse(try decoder.singleValueContainer().decode(String.self)) ?? .bar
    }

    /// Matches a raw value ("bar", "dots", "gradient", "ring", "number") or a
    /// display label ("Slats", "Grid", "Fill", "Dial", "Numeral"), ignoring case.
    static func parse(_ input: String) -> CardStyle? {
        let key = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let raw = CardStyle(rawValue: key) { return raw }
        switch key {
        case "slats": return .bar
        case "grid": return .dots
        case "fill": return .gradient
        case "dial": return .ring
        case "numeral": return .number
        default: return nil
        }
    }

    var label: String {
        switch self {
        case .bar: return "Slats"
        case .dots: return "Grid"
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

    /// Matches "weekly", "monthly" or "yearly", ignoring case.
    static func parse(_ input: String) -> Recurrence? {
        switch input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "weekly": return .weekly
        case "monthly": return .monthly
        case "yearly": return .yearly
        default: return nil
        }
    }

    init(every: Int = 1, unit: Unit) {
        self.every = every
        self.unit = unit
    }

    /// Accepts either the object form Dayslats writes (`{"every": 1, "unit": "month"}`,
    /// with `every` optional) or a preset name (`"weekly"`, `"monthly"`, `"yearly"`).
    init(from decoder: Decoder) throws {
        if let single = try? decoder.singleValueContainer(),
           let word = try? single.decode(String.self),
           let preset = Self.parse(word) {
            self = preset
            return
        }
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        unit = try fields.decode(Unit.self, forKey: .unit)
        every = try fields.decodeIfPresent(Int.self, forKey: .every) ?? 1
    }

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

extension Calendar {
    /// Midnight after the given moment.
    func dayAfter(_ date: Date) -> Date {
        let day = startOfDay(for: date)
        return self.date(byAdding: .day, value: 1, to: day) ?? day.addingTimeInterval(86400)
    }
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
    /// Nil for a word.
    var count: Int? = nil
}

/// Saved as JSON. A field added later has to be optional, as `slot` and
/// `recurrence` are: the events file of someone updating does not have it yet,
/// and a file missing a field that is not optional cannot be read. A new
/// field is also read in `init(from:)`, below.
struct CountdownEvent: Codable, Identifiable, Hashable {
    static let slotCount = 4
    static let defaultSymbol = "flag.checkered"
    static let defaultColorHex = "#2346E8"

    enum CodingKeys: String, CodingKey {
        case id, title, symbol, start, end, style, colorHex, slot, recurrence
    }

    var id = UUID()
    var title = "New event"
    var symbol = defaultSymbol
    var start = Calendar.current.startOfDay(for: Date())
    var end = Calendar.current.date(
        byAdding: .day, value: 30, to: Calendar.current.startOfDay(for: Date()))!
    var style = CardStyle.bar
    var colorHex = defaultColorHex
    /// Which "Slot N" widget shows this event (1...slotCount), or nil for none.
    var slot: Int? = nil
    /// Set for an event that starts over when it ends, such as rent. Optional,
    /// so files saved before repeating existed still load.
    var recurrence: Recurrence? = nil

    /// The name to show: never blank.
    var displayTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Untitled" : title
    }

    /// Calendar days from the start day to the end day.
    var spanDays: Int {
        let cal = Calendar.current
        return cal.dateComponents(
            [.day], from: cal.startOfDay(for: start), to: cal.startOfDay(for: end)).day ?? 0
    }

    /// Share of the start-to-end span that has passed, clamped to 0...1.
    func progress(at now: Date) -> Double {
        let total = end.timeIntervalSince(start)
        guard total > 0 else { return now >= end ? 1 : 0 }
        return min(1, max(0, now.timeIntervalSince(start) / total))
    }

    func isOver(at now: Date) -> Bool { now >= end }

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
    /// through `resolved(at:)`, is never finished.
    func isFinished(at now: Date) -> Bool { now >= Calendar.current.dayAfter(end) }

    /// The event as it stands at `now`. A repeating event that has ended is
    /// moved on to its current round: it starts where the last round ended and
    /// ends one repeat later. It reads "Today" through its end
    /// day and rolls over at midnight. A start date that falls inside the
    /// round that is running holds for that round.
    ///
    /// Nothing is written back. Every round is counted from the dates the event
    /// was given, so rent due on the 31st falls on 28 February and on 31 March
    /// again, and the widgets, which cannot write, roll over without the app.
    func resolved(at now: Date) -> CountdownEvent {
        let cal = Calendar.current
        guard let step = recurrence?.step, now >= cal.dayAfter(end) else { return self }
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
        if now < end, cal.isDate(end, inSameDayAs: now) {
            return String(localized: "Today, \(end.formatted(date: .omitted, time: .shortened))")
        }
        var format = Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.abbreviated)
        if cal.component(.year, from: end) != cal.component(.year, from: now) {
            format = format.year()
        }
        let day = end.formatted(format)
        return isFinished(at: now) ? String(localized: "Ended \(day)") : day
    }

    /// The big number and its caption, e.g. ("42", "days left").
    func headline(at now: Date) -> Headline {
        // In the reader's own digits, without a thousands mark.
        func number(_ count: Int) -> String { count.formatted(.number.grouping(.never)) }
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

/// Parses the date formats Dayslats accepts in `events.json` and `dayslats://add`
/// links: plain local calendar dates (`YYYY-MM-DD`) and ISO-8601 timestamps
/// (with or without fractional seconds).
enum EventDate {
    static func parse(_ input: String, calendar: Calendar = .current) -> Date? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let day = parsePlainDay(trimmed, timeZone: calendar.timeZone) {
            return day
        }
        if let iso = try? Date(trimmed, strategy: .iso8601) {
            return iso
        }
        if let fractional = try? Date(
            trimmed, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        ) {
            return fractional
        }
        return nil
    }

    /// Strictly parses `YYYY-MM-DD` at local midnight. Rejects invalid calendar
    /// dates such as `2026-02-30` rather than rolling them over.
    private static func parsePlainDay(_ text: String, timeZone: TimeZone) -> Date? {
        let bytes = Array(text.utf8)
        guard bytes.count == 10, bytes[4] == UInt8(ascii: "-"), bytes[7] == UInt8(ascii: "-") else {
            return nil
        }
        func digits(_ range: Range<Int>) -> Int? {
            var value = 0
            for i in range {
                let b = bytes[i]
                guard b >= UInt8(ascii: "0"), b <= UInt8(ascii: "9") else { return nil }
                value = value * 10 + Int(b - UInt8(ascii: "0"))
            }
            return value
        }
        guard let year = digits(0..<4), let month = digits(5..<7), let day = digits(8..<10),
              (1...12).contains(month), (1...31).contains(day) else {
            return nil
        }
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = timeZone
        var parts = DateComponents()
        parts.year = year
        parts.month = month
        parts.day = day
        parts.hour = 0
        parts.minute = 0
        parts.second = 0
        guard let date = gregorian.date(from: parts) else { return nil }
        let check = gregorian.dateComponents([.year, .month, .day], from: date)
        guard check.year == year, check.month == month, check.day == day else { return nil }
        return date
    }
}

extension CountdownEvent {
    /// Decodes an event forgivingly: only `title` and `end` are required.
    /// Missing optional-looking fields (`id`, `start`, `symbol`, `style`,
    /// `colorHex`) take defaults, and an unreadable `recurrence` or
    /// out-of-range `slot` is dropped rather than rejecting the event.
    init(from decoder: Decoder) throws {
        let decoded = try DecodedEvent(from: decoder)
        self = decoded.event
    }
}

/// Internal decoding wrapper that also records whether `id` was omitted in the
/// JSON so the app knows when to write generated UUIDs back.
private struct DecodedEvent: Decodable {
    let event: CountdownEvent
    let hadID: Bool

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CountdownEvent.CodingKeys.self)
        let decodedID = try fields.decodeIfPresent(UUID.self, forKey: .id)
        let title = try fields.decode(String.self, forKey: .title)
        let end = try fields.decode(Date.self, forKey: .end)
        let start = try fields.decodeIfPresent(Date.self, forKey: .start)
            ?? Calendar.current.startOfDay(for: Date())
        let rawSymbol = try fields.decodeIfPresent(String.self, forKey: .symbol)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let symbol = (rawSymbol?.isEmpty == false ? rawSymbol! : CountdownEvent.defaultSymbol)
        let style = try fields.decodeIfPresent(CardStyle.self, forKey: .style) ?? .bar
        let rawColor = try fields.decodeIfPresent(String.self, forKey: .colorHex)
        let colorHex = rawColor.flatMap(Stock.resolveHex) ?? CountdownEvent.defaultColorHex
        let rawSlot = try? fields.decodeIfPresent(Int.self, forKey: .slot)
        let slot = rawSlot.flatMap { (1...CountdownEvent.slotCount).contains($0) ? $0 : nil }
        let recurrence = try? fields.decodeIfPresent(Recurrence.self, forKey: .recurrence)

        self.hadID = (decodedID != nil)
        self.event = CountdownEvent(
            id: decodedID ?? UUID(),
            title: title,
            symbol: symbol,
            start: start,
            end: end,
            style: style,
            colorHex: colorHex,
            slot: slot,
            recurrence: recurrence
        )
    }
}

/// Decodes one array element without aborting the surrounding array on error.
private enum LossyDecodedEvent: Decodable {
    case valid(DecodedEvent)
    case skipped

    init(from decoder: Decoder) throws {
        do {
            self = .valid(try DecodedEvent(from: decoder))
        } catch {
            self = .skipped
        }
    }
}

/// Parses and validates `dayslats://add?...` URLs.
enum AddLink {
    enum Outcome: Equatable {
        case event(CountdownEvent)
        case invalid(String)
    }

    static func isAddURL(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "dayslats" && url.host?.lowercased() == "add"
    }

    static func parse(
        _ url: URL,
        defaultColorHex: String,
        defaultStyle: CardStyle,
        validSymbol: (String) -> Bool,
        now: Date = Date()
    ) -> Outcome {
        guard isAddURL(url) else {
            return .invalid(String(localized: "Unsupported link."))
        }
        let params = queryParameters(from: url)

        guard let rawTitle = params["title"]?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawTitle.isEmpty else {
            return .invalid(String(localized: "The link is missing a title. Add title=… to the URL."))
        }

        guard let rawDate = (params["date"] ?? params["end"])?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawDate.isEmpty else {
            return .invalid(String(localized: "The link is missing a date. Use date=YYYY-MM-DD."))
        }
        guard let endDate = EventDate.parse(rawDate) else {
            return .invalid(String(localized: "“\(rawDate)” is not a valid date. Use YYYY-MM-DD."))
        }

        let startDate: Date
        if let rawStart = params["start"] {
            let trimmed = rawStart.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, let parsed = EventDate.parse(trimmed) else {
                return .invalid(String(localized: "“\(trimmed)” is not a valid start date. Use YYYY-MM-DD."))
            }
            guard parsed <= endDate else {
                return .invalid(String(localized: "The start date (\(trimmed)) is after the end date (\(rawDate))."))
            }
            startDate = parsed
        } else {
            startDate = Calendar.current.startOfDay(for: now)
        }

        var recurrence: Recurrence? = nil
        if let rawRepeat = params["repeat"] {
            let trimmed = rawRepeat.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let parsed = Recurrence.parse(trimmed) else {
                return .invalid(String(localized: "“\(trimmed)” is not a valid repeat. Use weekly, monthly or yearly."))
            }
            recurrence = parsed
        }

        var colorHex = defaultColorHex
        if let rawColor = params["colour"] ?? params["color"] {
            let trimmed = rawColor.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                return .invalid(String(localized: "The colour is empty. Use a colour name like Spruce, or a hex value without # (12735F) or with %23 (%2312735F)."))
            }
            guard let resolved = Stock.resolveHex(trimmed) else {
                return .invalid(String(localized: "“\(trimmed)” is not a valid colour. Use a hex value like 12735F or a Dayslats colour name such as Spruce."))
            }
            colorHex = resolved
        }

        var symbol = CountdownEvent.defaultSymbol
        if let rawSymbol = params["symbol"] {
            let trimmed = rawSymbol.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, validSymbol(trimmed) else {
                return .invalid(String(localized: "“\(trimmed)” is not a known SF Symbol name."))
            }
            symbol = trimmed
        }

        var style = defaultStyle
        if let rawStyle = params["style"] {
            let trimmed = rawStyle.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let parsed = CardStyle.parse(trimmed) else {
                return .invalid(String(localized: "“\(trimmed)” is not a valid style. Use bar (Slats), dots (Grid), gradient (Fill), ring (Dial) or number (Numeral)."))
            }
            style = parsed
        }

        return .event(CountdownEvent(
            id: UUID(),
            title: rawTitle,
            symbol: symbol,
            start: startDate,
            end: endDate,
            style: style,
            colorHex: colorHex,
            slot: nil,
            recurrence: recurrence
        ))
    }

    /// Parses query items while decoding `+` as space (before percent-decoding
    /// so `%2B` stays `+`) and tolerating an unencoded `#` in `colour=#RRGGBB`.
    private static func queryParameters(from url: URL) -> [String: String] {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              var rawQuery = components.percentEncodedQuery else {
            return [:]
        }
        // If someone wrote `colour=#12735F` without encoding `#` as `%23`,
        // URLComponents puts everything from `#` onward into the fragment.
        if let fragment = components.percentEncodedFragment,
           rawQuery.hasSuffix("colour=") || rawQuery.hasSuffix("color=") {
            rawQuery += "%23" + fragment
        }
        var result: [String: String] = [:]
        for pair in rawQuery.split(separator: "&", omittingEmptySubsequences: true) {
            let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            let rawKey = String(parts[0]).replacingOccurrences(of: "+", with: "%20")
            guard let key = rawKey.removingPercentEncoding?.lowercased(), !key.isEmpty else { continue }
            let rawValue = parts.count > 1
                ? String(parts[1]).replacingOccurrences(of: "+", with: "%20")
                : ""
            let value = rawValue.removingPercentEncoding ?? rawValue
            result[key] = value
        }
        return result
    }
}

enum EventStore {
    struct ReadResult: Equatable {
        let events: [CountdownEvent]
        /// Entries in the JSON array that could not be decoded and were skipped.
        let skipped: Int
        /// True when one or more valid events lacked an `id` (or shared a
        /// duplicate `id`) and were assigned a new UUID.
        let filledMissingIDs: Bool
    }

    /// The user's real home folder. Inside the sandboxed widget, the usual
    /// home-directory APIs point at the widget's container instead. Looked up
    /// once: `getpwuid` is not safe to call from several widgets at a time.
    static let realHome: URL = {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: dir), isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
    }()

    /// True when running inside the sandboxed widget extension.
    private static let isWidgetExtension: Bool = {
        Bundle.main.bundleURL.pathExtension == "appex"
            || ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil
    }()

    /// Custom events file path from `DAYSLATS_EVENTS_FILE` (or the older
    /// `DAYSLATS_EVENTS`), honoured only by the app and never by the widget.
    private static let customFilePath: String? = {
        guard !isWidgetExtension else { return nil }
        let env = ProcessInfo.processInfo.environment
        for key in ["DAYSLATS_EVENTS_FILE", "DAYSLATS_EVENTS"] {
            if let path = env[key], !path.isEmpty { return path }
        }
        return nil
    }()

    /// True when the app is pointed at an alternate events file for development
    /// or automated testing.
    static let usesCustomFile: Bool = customFilePath != nil

    /// Looked up once. `DAYSLATS_EVENTS_FILE` (or `DAYSLATS_EVENTS`) names
    /// another file, for development and tests; the widget never honours it.
    static let fileURL: URL = {
        if let path = customFilePath {
            return URL(fileURLWithPath: path)
        }
        return realHome.appendingPathComponent("Library/Application Support/Dayslats/events.json")
    }()

    /// The saved events, or none when there is no file or it cannot be read.
    static func load() -> [CountdownEvent] { (try? read()) ?? [] }

    /// The saved events, or nil when there is no file yet. Throws when there
    /// is a file that cannot be read as a JSON array, or when it cannot be told
    /// whether there is one.
    static func read() throws -> [CountdownEvent]? {
        try readDetailed()?.result.events
    }

    /// Reads and forgivingly decodes `events.json`, returning the events, the
    /// number of skipped malformed entries, whether any missing IDs were filled,
    /// and the raw bytes read from disk. Nil when the file does not exist yet.
    static func readDetailed() throws -> (result: ReadResult, data: Data)? {
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch let error as NSError
            where error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoSuchFileError {
            return nil
        }
        return (try decode(data), data)
    }

    /// Decodes a JSON array of events one by one. Throws if `data` is not valid
    /// JSON or not a JSON array; malformed elements are skipped and counted.
    static func decode(_ data: Data) throws -> ReadResult {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)
            guard let date = EventDate.parse(string) else {
                throw DecodingError.dataCorruptedError(
                    in: container,
                    debugDescription: "Invalid date string: \(string)")
            }
            return date
        }
        let items = try decoder.decode([LossyDecodedEvent].self, from: data)
        var events: [CountdownEvent] = []
        var skipped = 0
        var filledMissingIDs = false
        var seenIDs = Set<UUID>()
        for item in items {
            switch item {
            case .skipped:
                skipped += 1
            case .valid(let decoded):
                var event = decoded.event
                if !decoded.hadID {
                    filledMissingIDs = true
                }
                if !seenIDs.insert(event.id).inserted {
                    event.id = UUID()
                    seenIDs.insert(event.id)
                    filledMissingIDs = true
                }
                events.append(event)
            }
        }
        return ReadResult(events: events, skipped: skipped, filledMissingIDs: filledMissingIDs)
    }

    /// Merges an outside edit (`disk`) with the app's in-memory list (`local`),
    /// relative to the last disk state (`base`).
    ///
    /// Rule: outside changes win for every event the app has not touched since
    /// the last save; unsaved in-app edits (additions, edits or deletions) win
    /// for events the app has touched.
    static func merge(
        base: [CountdownEvent], local: [CountdownEvent], disk: [CountdownEvent]
    ) -> [CountdownEvent] {
        let baseByID = Dictionary(base.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let localByID = Dictionary(local.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let diskByID = Dictionary(disk.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

        var merged: [CountdownEvent] = []
        var locallyTouched = Set<UUID>()

        for diskEvent in disk {
            let id = diskEvent.id
            if let baseEvent = baseByID[id] {
                guard let localEvent = localByID[id] else {
                    // Deleted locally since last save: keep deleted.
                    continue
                }
                if localEvent != baseEvent {
                    // Edited locally since last save: local edit wins.
                    merged.append(localEvent)
                    locallyTouched.insert(id)
                } else {
                    // Untouched locally: outside edit wins.
                    merged.append(diskEvent)
                }
            } else {
                // Added from outside.
                if let localEvent = localByID[id] {
                    merged.append(localEvent)
                    locallyTouched.insert(id)
                } else {
                    merged.append(diskEvent)
                }
            }
        }

        for localEvent in local where diskByID[localEvent.id] == nil {
            if let baseEvent = baseByID[localEvent.id] {
                // Deleted externally: keep only if locally edited since last save.
                if localEvent != baseEvent {
                    merged.append(localEvent)
                    locallyTouched.insert(localEvent.id)
                }
            } else {
                // Added locally since last save: keep.
                merged.append(localEvent)
                locallyTouched.insert(localEvent.id)
            }
        }

        // Resolve any slot collisions, letting locally touched events keep their slot.
        var claimedSlots = Set<Int>()
        for index in merged.indices where locallyTouched.contains(merged[index].id) {
            if let slot = merged[index].slot {
                if !claimedSlots.insert(slot).inserted {
                    merged[index].slot = nil
                }
            }
        }
        for index in merged.indices where !locallyTouched.contains(merged[index].id) {
            if let slot = merged[index].slot {
                if !claimedSlots.insert(slot).inserted {
                    merged[index].slot = nil
                }
            }
        }

        return merged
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
        if case .failure(let error) = saveReturningData(events) { return error }
        return nil
    }

    /// Writes the events and returns the exact bytes written so the file watcher
    /// can recognise the app's own save and avoid a reload loop.
    static func saveReturningData(_ events: [CountdownEvent]) -> Result<Data, Error> {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            let data = try encoder.encode(events)
            // The write says so if the folder could not be made.
            try? FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: fileURL, options: .atomic)
            return .success(data)
        } catch {
            return .failure(error)
        }
    }

    /// Events as they stand at `now`: current ones first (soonest on top),
    /// then finished ones.
    static func sorted(_ events: [CountdownEvent], at now: Date) -> [CountdownEvent] {
        events.map { $0.resolved(at: now) }.sorted { a, b in
            let aOver = a.isFinished(at: now), bOver = b.isFinished(at: now)
            if aOver != bOver { return !aOver }
            return aOver ? a.end > b.end : a.end < b.end
        }
    }

    /// The event the Next up widget shows: the one that ends soonest, of
    /// those still counting down. A one-off that ended earlier today reads
    /// "Done today", and gives way to anything still to come; it is shown
    /// only while nothing else is current. A repeating event due today reads
    /// "Today" and keeps its place: that day is what its wait was for.
    static func nextUp(_ events: [CountdownEvent], at now: Date) -> CountdownEvent? {
        let current = events.lazy.map { $0.resolved(at: now) }.filter { !$0.isFinished(at: now) }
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
