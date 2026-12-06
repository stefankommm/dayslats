import SwiftUI
import WidgetKit

struct DaybarEntry: TimelineEntry {
    let date: Date
    let events: [CountdownEvent]
}

struct DaybarProvider: TimelineProvider {
    func placeholder(in context: Context) -> DaybarEntry {
        DaybarEntry(date: Date(), events: [EventStore.sample])
    }

    func getSnapshot(in context: Context, completion: @escaping (DaybarEntry) -> Void) {
        let events = EventStore.load()
        completion(DaybarEntry(date: Date(), events: events.isEmpty ? [EventStore.sample] : events))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DaybarEntry>) -> Void) {
        let events = EventStore.load()
        let now = Date()
        let cal = Calendar.current
        // One entry now, then one at the top of each of the next 24 hours, so the
        // day count flips at midnight and the percentage keeps moving.
        let nextHour = cal.nextDate(
            after: now, matching: DateComponents(minute: 0, second: 0),
            matchingPolicy: .nextTime) ?? now.addingTimeInterval(3600)
        var entries = [DaybarEntry(date: now, events: events)]
        for hour in 0..<24 {
            entries.append(DaybarEntry(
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
        } else {
            EmptyHint(text: hint)
                .containerBackground(.fill.tertiary, for: .widget)
        }
    }
}

struct ListView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DaybarEntry

    var body: some View {
        let limit = family == .systemLarge ? 8 : 3
        let events = Array(EventStore.sorted(entry.events, at: entry.date).prefix(limit))
        Group {
            if events.isEmpty {
                EmptyHint(text: "Add an event in Daybar")
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(events) { event in
                        EventStrip(event: event, now: entry.date)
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
    StaticConfiguration(kind: "local.daybar.slot\(slot)", provider: DaybarProvider()) { entry in
        SingleEventView(
            event: entry.events.first { $0.slot == slot },
            date: entry.date,
            hint: "Assign an event to slot \(slot) in Daybar")
    }
    // Plain strings on purpose: WidgetKit crashes on interpolated (formatted) text here.
    .configurationDisplayName(String("Slot \(slot)"))
    .description(String("The event you put in slot \(slot) in Daybar."))
    .supportedFamilies([.systemSmall, .systemMedium])
}

struct Slot1Widget: Widget { var body: some WidgetConfiguration { slotConfiguration(1) } }
struct Slot2Widget: Widget { var body: some WidgetConfiguration { slotConfiguration(2) } }
struct Slot3Widget: Widget { var body: some WidgetConfiguration { slotConfiguration(3) } }
struct Slot4Widget: Widget { var body: some WidgetConfiguration { slotConfiguration(4) } }

struct NextUpWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "local.daybar.next", provider: DaybarProvider()) { entry in
            SingleEventView(
                event: EventStore.sorted(entry.events, at: entry.date)
                    .first { !$0.isOver(at: entry.date) },
                date: entry.date,
                hint: "Nothing coming up.\nAdd an event in Daybar")
        }
        .configurationDisplayName("Next up")
        .description("Whichever event ends soonest.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct ListWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "local.daybar.list", provider: DaybarProvider()) { entry in
            ListView(entry: entry)
        }
        .configurationDisplayName("All events")
        .description("A list of your countdowns, soonest first.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

@main
struct DaybarWidgets: WidgetBundle {
    var body: some Widget {
        NextUpWidget()
        ListWidget()
        Slot1Widget()
        Slot2Widget()
        Slot3Widget()
        Slot4Widget()
    }
}
