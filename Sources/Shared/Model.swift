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

    /// When the event ends, short enough for a card: "Thu 17 Dec", with the
    /// year when it is not this one, or the time when it ends today.
    func endLabel(at now: Date) -> String {
        let cal = Calendar.current
        if cal.isDate(end, inSameDayAs: now), end != cal.startOfDay(for: end) {
            return "Today, " + end.formatted(date: .omitted, time: .shortened)
        }
        var format = Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.abbreviated)
        if cal.component(.year, from: end) != cal.component(.year, from: now) {
            format = format.year()
        }
        let day = end.formatted(format)
        return now >= end ? "Ended \(day)" : day
    }

    /// The big number and its caption, e.g. ("42", "days left").
    func headline(at now: Date) -> (value: String, unit: String) {
        let cal = Calendar.current
        let days = cal.dateComponents(
            [.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: end)).day ?? 0

        if now >= end {
            if days == 0 { return ("Done", "today") }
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
        realHome.appendingPathComponent("Library/Application Support/Dayslats/events.json")
    }

    static func load() -> [CountdownEvent] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([CountdownEvent].self, from: data)) ?? []
    }

    static func save(_ events: [CountdownEvent]) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(events) else { return }
        try? FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: fileURL, options: .atomic)
    }

    /// Events still to come first (soonest on top), then finished ones.
    static func sorted(_ events: [CountdownEvent], at now: Date) -> [CountdownEvent] {
        events.sorted { a, b in
            let aOver = a.isOver(at: now), bOver = b.isOver(at: now)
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
        event.slot = 1
        return event
    }
}
