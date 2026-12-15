import SwiftUI
import WidgetKit

struct DayslatsEntry: TimelineEntry {
    let date: Date
    /// The events as they stand at `date`, repeating ones on their current round.
    let events: [CountdownEvent]
    /// The events as saved. The timeline counts a repeating event's coming
    /// rounds from the dates it was given.
    let stored: [CountdownEvent]
    /// The events file is there and could not be read: the widget says so,
    /// not that its slot is empty, which would send someone to assign again.
    var unreadable = false
    static let unreadableHint = "Dayslats cannot read your events.\nOpen Dayslats to see why."

    init(date: Date, events: [CountdownEvent], unreadable: Bool = false) {
        self.unreadable = unreadable
        self.date = date
        stored = events
        self.events = events.map { $0.resolved(at: date) }
    }
}

struct DayslatsProvider: TimelineProvider {
    /// When true, the widget still advances at midnight even with no saved
    /// events (Year in slats always shows today and the days left in the year).
    var updatesWhenEmpty = false

    func placeholder(in context: Context) -> DayslatsEntry {
        DayslatsEntry(date: Date(), events: [EventStore.sample])
    }

    func getSnapshot(in context: Context, completion: @escaping (DayslatsEntry) -> Void) {
        let events = EventStore.load()
        // The sample is for the widget gallery only: on the desktop, no events
        // means an empty widget, not somebody else's countdown.
        completion(DayslatsEntry(
            date: Date(), events: events.isEmpty && context.isPreview ? [EventStore.sample] : events))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DayslatsEntry>) -> Void) {
        let now = Date()
        // A file that cannot be read may be readable later: look again in an hour.
        let events: [CountdownEvent]
        do {
            events = try EventStore.read() ?? []
        } catch {
            completion(Timeline(
                entries: [DayslatsEntry(date: now, events: [], unreadable: true)],
                policy: .after(now.addingTimeInterval(3600))))
            return
        }
        // Nothing to count: one entry, and no more work until the app saves
        // an event and reloads the widgets — unless the widget tracks the
        // calendar itself.
        guard !events.isEmpty else {
            if updatesWhenEmpty {
                let tomorrow = Calendar.current.dayAfter(now)
                completion(Timeline(
                    entries: [
                        DayslatsEntry(date: now, events: events),
                        DayslatsEntry(date: tomorrow, events: events),
                    ],
                    policy: .atEnd))
                return
            }
            completion(Timeline(entries: [DayslatsEntry(date: now, events: events)], policy: .never))
            return
        }
        let cal = Calendar.current
        // One entry now, then one at the top of each of the next 24 hours, so the
        // day count flips at midnight and the percentage keeps moving.
        let nextHour = cal.nextDate(
            after: now, matching: DateComponents(minute: 0, second: 0),
            matchingPolicy: .nextTime) ?? now.addingTimeInterval(3600)
        let last = nextHour.addingTimeInterval(23 * 3600)
        var dates = Set((0..<24).map { nextHour.addingTimeInterval(Double($0) * 3600) })
        // And one the moment an event ends, where that is not on the hour, so
        // it reads "Done" or "Today" without waiting for the hour. The end is
        // that of the round a repeating event is on now, and of the round it
        // will be on by the last entry. Rolling over, and Next up moving on,
        // happen at midnight, which is one of the hours above.
        let ends = events.flatMap { [$0.resolved(at: now).end, $0.resolved(at: last).end] }
        dates.formUnion(ends.filter { $0 > now && $0 < last })
        let entries = ([now] + dates.sorted()).map { DayslatsEntry(date: $0, events: events) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

// MARK: Views

struct EmptyHint: View {
    let text: String

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "hourglass")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct SingleEventView: View {
    @Environment(\.widgetFamily) private var family
    /// False while macOS draws the widget faded or tinted, without its colour.
    @Environment(\.showsWidgetContainerBackground) private var hasSurface
    let event: CountdownEvent?
    let date: Date
    let hint: String

    var body: some View {
        if let event {
            EventCard(event: event, now: date, wide: family != .systemSmall, hasSurface: hasSurface)
                .containerBackground(for: .widget) { EventSurface(event: event, now: date) }
                // A click opens the app on this event.
                .widgetURL(event.link)
        } else {
            EmptyHint(text: hint)
                .containerBackground(.fill.tertiary, for: .widget)
        }
    }
}

struct ListView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DayslatsEntry

    var body: some View {
        let limit = family == .systemLarge ? 8 : 3
        let all = EventStore.sorted(entry.events, at: entry.date)
        let events = Array(all.prefix(limit))
        Group {
            if events.isEmpty {
                EmptyHint(text: entry.unreadable ? DayslatsEntry.unreadableHint : "Add an event in Dayslats.")
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(events) { event in
                        // A click on a row opens the app on that event. The
                        // gap between two rows is part of the rows either
                        // side of it: a click there used to open the app on
                        // nothing in particular.
                        Link(destination: event.link) {
                            EventStrip(event: event, now: entry.date)
                                .padding(.vertical, 3)
                                .contentShape(Rectangle())
                        }
                    }
                    // Says so when the list is longer than the widget.
                    if all.count > events.count {
                        Text(digits: Counted.text(
                            "list.more", all.count - events.count,
                            one: "+%lld more in Dayslats", other: "+%lld more in Dayslats"), size: 10)
                            .font(Face.text(10))
                            .foregroundStyle(.secondary)
                            .padding(.leading, 2)
                            .padding(.top, 3)
                    }
                    Spacer(minLength: 0)
                }
                // The rows stand where they stood before their gaps were theirs.
                .padding(.vertical, -3)
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

// MARK: Widgets

/// Shows the event assigned to a numbered slot in the app. Widgets built without
/// Xcode cannot have a per-widget "choose event" option, so slots stand in for it.
private func slotConfiguration(_ slot: Int) -> some WidgetConfiguration {
    StaticConfiguration(kind: "local.dayslats.slot\(slot)", provider: DayslatsProvider()) { entry in
        SingleEventView(
            event: entry.events.first { $0.slot == slot },
            date: entry.date,
            hint: entry.unreadable
                ? DayslatsEntry.unreadableHint
                : "Slot \(slot) is empty.\nIn Dayslats, assign an event to Slot \(slot).")
    }
    // Plain strings on purpose: WidgetKit crashes on interpolated (formatted) text here.
    .configurationDisplayName(String("Slot \(slot)"))
    .description(String("Always the event you assign to Slot \(slot) in Dayslats."))
    .supportedFamilies([.systemSmall, .systemMedium])
}

struct Slot1Widget: Widget { var body: some WidgetConfiguration { slotConfiguration(1) } }
struct Slot2Widget: Widget { var body: some WidgetConfiguration { slotConfiguration(2) } }
struct Slot3Widget: Widget { var body: some WidgetConfiguration { slotConfiguration(3) } }
struct Slot4Widget: Widget { var body: some WidgetConfiguration { slotConfiguration(4) } }

struct NextUpWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "local.dayslats.next", provider: DayslatsProvider()) { entry in
            SingleEventView(
                event: EventStore.nextUp(entry.events, at: entry.date),
                date: entry.date,
                hint: entry.unreadable ? DayslatsEntry.unreadableHint : "Nothing coming up.\nAdd an event in Dayslats.")
        }
        .configurationDisplayName("Next up")
        .description("Changes by itself: always the countdown that ends soonest. For one fixed event, use a slot widget.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

/// Several cards on one widget, with no slots to assign: the pinned events
/// first, then the countdowns that end soonest.
struct WallView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.showsWidgetContainerBackground) private var hasSurface
    let entry: DayslatsEntry

    var body: some View {
        Group {
            if entry.unreadable {
                EmptyHint(text: DayslatsEntry.unreadableHint).padding()
            } else if EventStore.wall(entry.events, at: entry.date).isEmpty {
                EmptyHint(text: "Nothing coming up.\nAdd an event in Dayslats.").padding()
            } else {
                Wall(events: entry.events, now: entry.date,
                     capacity: family == .systemExtraLarge ? 8 : family == .systemLarge ? 4 : 2,
                     hasSurface: hasSurface)
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

struct WallWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "local.dayslats.wall", provider: DayslatsProvider()) { entry in
            WallView(entry: entry)
        }
        .configurationDisplayName("Wall")
        .description("Your pinned cards first, then the countdowns that end soonest. No slots needed.")
        .supportedFamilies([.systemMedium, .systemLarge, .systemExtraLarge])
        .contentMarginsDisabled()
    }
}

struct ListWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "local.dayslats.list", provider: DayslatsProvider()) { entry in
            ListView(entry: entry)
        }
        .configurationDisplayName("All events")
        .description("A list of your events: countdowns soonest first, then what you are counting up.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

@main
struct DayslatsWidgets: WidgetBundle {
    var body: some Widget {
        // Slots first: they are what the app's set-up steps send people to
        // find. Next up shows a real event in the gallery too, and coming
        // first it passed for that event's own widget.
        Slot1Widget()
        Slot2Widget()
        Slot3Widget()
        Slot4Widget()
        WallWidget()
        NextUpWidget()
        ListWidget()
        TimeAheadWidget()
        YearInSlatsWidget()
    }
}
