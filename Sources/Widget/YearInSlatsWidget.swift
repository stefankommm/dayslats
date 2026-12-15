import SwiftUI
import WidgetKit

/// The current calendar year as 365 (or 366) vertical slats in a dense weekly
/// grid, with event dates marked in their colour. Tapping anywhere opens
/// Dayslats via `dayslats://`.
struct YearInSlatsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DayslatsEntry

    var body: some View {
        Group {
            if entry.unreadable {
                EmptyHint(text: DayslatsEntry.unreadableHint)
            } else {
                YearInSlatsView(
                    events: entry.stored,
                    now: entry.date,
                    large: family == .systemLarge)
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
        .widgetURL(YearInSlats.link)
    }
}

struct YearInSlatsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: "local.dayslats.year",
            provider: DayslatsProvider(updatesWhenEmpty: true)
        ) { entry in
            YearInSlatsWidgetView(entry: entry)
        }
        .configurationDisplayName("Year in slats")
        .description("The whole year as vertical slats, with your countdowns and count-ups marked in colour.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}
