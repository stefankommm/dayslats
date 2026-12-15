import SwiftUI
import WidgetKit

/// The next four weeks as a timeline, with a lane for each of the next
/// events. A click on a lane opens the app on that event, and a click
/// anywhere else opens it on the timeline.
struct TimeAheadWidgetView: View {
    let entry: DayslatsEntry

    var body: some View {
        Group {
            if AheadLane.count(of: entry.stored, at: entry.date) == 0 {
                EmptyHint(text: entry.unreadable
                    ? DayslatsEntry.unreadableHint : "No countdown coming up.\nAdd one in Dayslats.")
            } else {
                TimeAheadChart(
                    events: entry.stored, now: entry.date, horizon: .weeks, metrics: .widget, fits: true
                ) { event, lane in
                    Link(destination: event.link) {
                        lane.contentShape(Rectangle())
                    }
                }
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
        .widgetURL(TimeAhead.link)
    }
}

struct TimeAheadWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "local.dayslats.ahead", provider: DayslatsProvider()) { entry in
            TimeAheadWidgetView(entry: entry)
        }
        .configurationDisplayName("Time ahead")
        .description("Your next countdowns on one timeline: the four weeks from today.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}
