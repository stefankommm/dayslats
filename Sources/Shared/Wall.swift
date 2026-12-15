import SwiftUI

extension EventStore {
    /// The cards on the Wall, in order: the pinned ones in the order they
    /// were pinned, then the rest as the sidebar has them. That puts the
    /// countdowns still to come first, soonest first, and count-ups after
    /// them, so a count-up nobody pinned never takes the place of a countdown
    /// about to end. Finished events are left out unless pinned.
    static func wall(_ events: [CountdownEvent], at now: Date) -> [CountdownEvent] {
        let sorted = sorted(events, at: now)
        let pins = sorted.filter { $0.pinOrder != nil }.sorted { $0.pinOrder! < $1.pinOrder! }
        return pins + sorted.filter { $0.pinOrder == nil && !$0.isFinished(at: now) }
    }

    /// Pins the event with `id` after the ones pinned already. The pins are
    /// numbered 1 to N again in their order first, so a number written in
    /// the file, however large, cannot run past the largest there is.
    static func pinning(_ id: CountdownEvent.ID, in events: [CountdownEvent]) -> [CountdownEvent] {
        var events = events
        let pinned = events.indices
            .filter { events[$0].pinOrder != nil && events[$0].id != id }
            .sorted { (events[$0].pinOrder!, $0) < (events[$1].pinOrder!, $1) }
        for (place, index) in pinned.enumerated() { events[index].pinOrder = place + 1 }
        if let index = events.firstIndex(where: { $0.id == id }) { events[index].pinOrder = pinned.count + 1 }
        return events
    }
}

/// The Wall widget's grid: 2 cards in the medium size, 4 in the large and 8
/// in the extra large, each a small widget's card scaled to its cell. A click
/// on a card opens Dayslats on that event.
struct Wall: View {
    let events: [CountdownEvent]
    let now: Date
    let capacity: Int
    var hasSurface = true

    var body: some View {
        let cards = EventStore.wall(events, at: now)
        let columns = capacity == 8 ? 4 : 2
        VStack(spacing: 8) {
            ForEach(0..<(capacity / columns), id: \.self) { row in
                HStack(spacing: 8) {
                    ForEach(0..<columns, id: \.self) { column in
                        let index = row * columns + column
                        if index < cards.count {
                            let event = cards[index]
                            Link(destination: event.link) {
                                WallCard(event: event, now: now, hasSurface: hasSurface)
                            }
                            .buttonStyle(.plain)
                        } else {
                            // The first free cell says how to fill it; the
                            // ones after it only show where a card would go.
                            WallSpace(explains: index == cards.count)
                        }
                    }
                }
            }
        }
        .padding(8)
    }
}

/// One card on the Wall: the small widget's card, drawn at its own size and
/// scaled to fit the cell, so that every style keeps its proportions.
private struct WallCard: View {
    let event: CountdownEvent
    let now: Date
    let hasSurface: Bool

    var body: some View {
        GeometryReader { area in
            EventCard(event: event, now: now, hasSurface: hasSurface)
                .padding(16)
                .frame(width: 164, height: 164)
                .scaleEffect(min(area.size.width, area.size.height) / 164)
                .position(x: area.size.width / 2, y: area.size.height / 2)
        }
        .background {
            if hasSurface { EventSurface(event: event, now: now) }
            else { Color.primary.opacity(0.055) }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contentShape(Rectangle())
    }
}

/// A cell with no card yet: a faint outline with a pin in it, and in the
/// first such cell a word on how a card gets there. Not a grey box that looks
/// like a card that failed to load.
private struct WallSpace: View {
    let explains: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        VStack(spacing: 5) {
            Image(systemName: "pin")
                .font(.system(size: 13, weight: .medium))
            if explains {
                Text("Pin an event in Dayslats, or add a countdown")
                    .font(.system(size: 10.5))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
            }
        }
        .foregroundStyle(.tertiary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(shape.strokeBorder(.primary.opacity(0.12), style: StrokeStyle(lineWidth: 1, dash: [4, 4])))
        .accessibilityElement(children: .combine)
        .accessibilityHidden(!explains)
    }
}
