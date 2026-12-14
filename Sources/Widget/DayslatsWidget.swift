import SwiftUI
import WidgetKit

struct DayslatsEntry: TimelineEntry {
    let date: Date
    /// The events as they stand at `date`, repeating ones on their current round.
    let events: [CountdownEvent]

    init(date: Date, events: [CountdownEvent]) {
        self.date = date
        self.events = events.map { $0.resolved(at: date) }
    }
}

struct DayslatsProvider: TimelineProvider {
    func placeholder(in context: Context) -> DayslatsEntry {
        DayslatsEntry(date: Date(), events: [EventStore.sample])
    }

    func getSnapshot(in context: Context, completion: @escaping (DayslatsEntry) -> Void) {
        let events = EventStore.load()
        completion(DayslatsEntry(date: Date(), events: events.isEmpty ? [EventStore.sample] : events))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DayslatsEntry>) -> Void) {
        let events = EventStore.load()
        let now = Date()
        let cal = Calendar.current
        // One entry now, then one at the top of each of the next 24 hours, so the
        // day count flips at midnight and the percentage keeps moving.
        let nextHour = cal.nextDate(
            after: now, matching: DateComponents(minute: 0, second: 0),
            matchingPolicy: .nextTime) ?? now.addingTimeInterval(3600)
        var entries = [DayslatsEntry(date: now, events: events)]
        for hour in 0..<24 {
            entries.append(DayslatsEntry(
                date: nextHour.addingTimeInterval(Double(hour) * 3600), events: events))
        }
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
    let event: CountdownEvent?
    let date: Date
    let hint: String

    var body: some View {
        if let event {
            EventCard(event: event, now: date, wide: family != .systemSmall)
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
                EmptyHint(text: "Add an event in Dayslats")
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(events) { event in
                        // A click on a row opens the app on that event.
                        Link(destination: event.link) {
                            EventStrip(event: event, now: entry.date)
                        }
                    }
                    // Says so when the list is longer than the widget.
                    if all.count > events.count {
                        Text("+\(all.count - events.count) more in Dayslats")
                            .font(Face.text(10))
                            .foregroundStyle(.secondary)
                            .padding(.leading, 2)
                    }
                    Spacer(minLength: 0)
                }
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
            hint: "Slot \(slot) is empty.\nIn Dayslats, set up a widget for an event and choose Slot \(slot).")
    }
    // Plain strings on purpose: WidgetKit crashes on interpolated (formatted) text here.
    .configurationDisplayName(String("Slot \(slot)"))
    .description(String("Always the event you gave Slot \(slot) in Dayslats."))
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
                event: EventStore.sorted(entry.events, at: entry.date)
                    .first { !$0.isFinished(at: entry.date) },
                date: entry.date,
                hint: "Nothing coming up.\nAdd an event in Dayslats")
        }
        .configurationDisplayName("Next up")
        .description("Changes by itself: always the event that ends soonest. For one fixed event, use a Slot widget.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct ListWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "local.dayslats.list", provider: DayslatsProvider()) { entry in
            ListView(entry: entry)
        }
        .configurationDisplayName("All events")
        .description("A list of your countdowns, soonest first.")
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
        NextUpWidget()
        ListWidget()
    }
}
