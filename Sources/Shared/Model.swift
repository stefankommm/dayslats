import Foundation

enum CardStyle: String, Codable, CaseIterable, Identifiable {
    case bar, dots, gradient, ring, number

    var id: String { rawValue }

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

/// How often an event comes round again once it has ended: every so many
/// days, weeks, months or years.
struct Recurrence: Codable, Hashable {
    enum Unit: String, Codable, CaseIterable, Identifiable {
        case day, week, month, year

        var id: String { rawValue }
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

    /// `every`, kept to a count that can be stepped by: a file edited by hand
    /// could hold zero.
    var count: Int { min(Self.longest, max(1, every)) }

    /// "monthly", or "every 10 days": reads on after "Repeats".
    var phrase: String {
        guard count > 1 else {
            switch unit {
            case .day: return "daily"
            case .week: return "weekly"
            case .month: return "monthly"
            case .year: return "yearly"
            }
        }
        return "every \(count) \(unit.rawValue)s"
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

    /// The big number and its caption, e.g. ("42", "days left").
    func headline(at now: Date) -> (value: String, unit: String) {
        let cal = Calendar.current
        let days = cal.dateComponents(
            [.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: end)).day ?? 0

        if now >= end {
            // "Done" would be wrong for rent that is due, or a birthday.
            if days == 0 { return recurrence == nil ? ("Done", "today") : ("Today", "") }
            return ("\(-days)", -days == 1 ? "day ago" : "days ago")
        }
        if days == 0 {
            let hours = Int(ceil(end.timeIntervalSince(now) / 3600))
            return ("\(hours)", hours == 1 ? "hour left" : "hours left")
        }
        return ("\(days)", days == 1 ? "day left" : "days left")
    }
}

enum EventStore {
    /// The user's real home folder. Inside the sandboxed widget, the usual
    /// home-directory APIs point at the widget's container instead.
    static var realHome: URL {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: dir), isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
    }

    static var fileURL: URL {
        // For trying things out on a file that is not the real one.
        if let path = ProcessInfo.processInfo.environment["DAYSLATS_EVENTS"], !path.isEmpty {
            return URL(fileURLWithPath: path)
        }
        return realHome.appendingPathComponent("Library/Application Support/Dayslats/events.json")
    }

    /// What reading the file came to.
    enum Contents {
        /// No file yet: a first run.
        case missing
        case events([CountdownEvent])
        /// A file is there but cannot be read as events: damaged, edited by
        /// hand, or written by a newer Dayslats.
        case unreadable
    }

    static func read() -> Contents {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return .missing }
        guard let data = try? Data(contentsOf: fileURL) else { return .unreadable }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let events = try? decoder.decode([CountdownEvent].self, from: data) else { return .unreadable }
        return .events(events)
    }

    /// The saved events, or none when there is no file or it cannot be read.
    /// The widgets use this: they have nowhere to report a problem.
    static func load() -> [CountdownEvent] {
        if case .events(let events) = read() { return events }
        return []
    }

    /// Puts a copy of a file that could not be read next to it, so the next
    /// save does not take the only copy with it. Returns where it went.
    static func setAsideUnreadableFile() -> URL? {
        let stamp = Date().formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false))
            .replacingOccurrences(of: ":", with: "")
        let copy = fileURL.deletingLastPathComponent()
            .appendingPathComponent("events-unreadable-\(stamp).json")
        do {
            try FileManager.default.copyItem(at: fileURL, to: copy)
            return copy
        } catch {
            return nil
        }
    }

    /// Writes the events. Returns what went wrong, or nil when they are saved.
    @discardableResult
    static func save(_ events: [CountdownEvent]) -> Error? {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            let data = try encoder.encode(events)
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: fileURL, options: .atomic)
            return nil
        } catch {
            return error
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
