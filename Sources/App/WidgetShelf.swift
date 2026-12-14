import SwiftUI

/// The four slot widgets at the foot of the sidebar, always in view: what each
/// one holds, and whether its widget is out on the desktop to show it. Without
/// it a slot is only met one event at a time, in that event's own set-up steps.
///
/// Click a slot that holds an event to go to that event. While the selected
/// event has no widget, an empty slot shows a plus: click it to put the event
/// there.
struct WidgetShelf: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        let selected = model.events.first { $0.id == model.selection }
        // The selected event, while it has no widget: an empty slot can take it.
        let candidate = selected?.slot == nil ? selected : nil

        VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1)
                .padding(.horizontal, 8)
            Text("Widgets")
                .font(Face.title(12))
                .padding(.top, 12)
                .padding(.horizontal, 8)
                .accessibilityAddTraits(.isHeader)
            Text("A slot widget shows the one event you give it, once you add it to your desktop.")
                .font(Face.text(11))
                .foregroundStyle(Color.quiet)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
                .padding(.bottom, 8)
                .padding(.horizontal, 8)
            VStack(spacing: 2) {
                ForEach(1...CountdownEvent.slotCount, id: \.self) { slot in
                    let occupant = model.occupant(of: slot)
                    ShelfRow(
                        slot: slot, occupant: occupant,
                        placed: model.placedSlots.contains(slot),
                        selected: occupant != nil && occupant?.id == model.selection,
                        candidate: occupant == nil ? candidate : nil
                    ) {
                        if let occupant {
                            model.select(occupant.id)
                        } else if let candidate {
                            model.assign(slot: slot, to: candidate.id)
                        }
                        // As a click in the list does: the arrow keys go back to it.
                        model.sidebarFocusRequests += 1
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 10)
        // The timing of the widget panel in the studio, which changes with
        // the same click, and none at all under Reduce Motion.
        .animation(Motion.settle, value: model.events.map(\.slot))
        .animation(Motion.settle, value: model.placedSlots)
    }
}

/// One slot on the shelf: the event it holds, or a dashed outline for none.
private struct ShelfRow: View {
    let slot: Int
    let occupant: CountdownEvent?
    /// The slot's widget is out on the desktop or in Notification Centre.
    let placed: Bool
    /// The event it holds is the one open in the studio.
    let selected: Bool
    /// The event a click would put in this empty slot, if any.
    let candidate: CountdownEvent?
    let action: () -> Void
    // Written without the @State attribute: its macro needs full Xcode to compile.
    private let hovered = State(initialValue: false)

    /// An empty slot with no event to take does nothing.
    private var acts: Bool { occupant != nil || candidate != nil }
    /// Under the pointer, an empty slot names the event a click would put in it.
    private var offer: String? {
        // Only a widget that is out can show it straight away.
        hovered.wrappedValue && occupant == nil
            ? candidate.map { "\(placed ? "Show" : "Assign") \($0.displayTitle)" } : nil
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                SlotTile(occupant: occupant, side: 26, fillable: candidate != nil)
                VStack(alignment: .leading, spacing: 0) {
                    Text(offer ?? occupant?.displayTitle ?? "No event")
                        .font(occupant == nil ? Face.text(12) : Face.title(12))
                        .foregroundStyle(occupant == nil && offer == nil ? Color.quiet : Color.primary)
                        .lineLimit(1)
                    Text("Slot \(slot) · \(status)")
                        .font(Face.text(10.5))
                        .foregroundStyle(Color.quiet)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if occupant != nil {
                    // The slot picker's marks: a green tick once the widget is
                    // out to show the event, an empty ring until then.
                    if placed {
                        ShowingBadge()
                    } else {
                        Image(systemName: "circle")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Color.primary.opacity(0.4))
                    }
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 38)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.primary.opacity(selected ? 0.09 : hovered.wrappedValue && acts ? 0.05 : 0))
                    .animation(Motion.hover, value: hovered.wrappedValue))
            .contrastEdge(RoundedRectangle(cornerRadius: 9, style: .continuous), shown: selected)
            .contentShape(Rectangle())
        }
        // Its own style: a plain button greys out an empty slot that does nothing.
        .buttonStyle(Flat())
        .disabled(!acts)
        .onHover { hovered.wrappedValue = $0 }
        .help(help)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Slot \(slot), \(occupant?.displayTitle ?? "no event"), \(status.lowercased())")
        .accessibilityHint(
            occupant != nil
                ? "Opens this event"
                : candidate.map { "\(placed ? "Shows" : "Puts") \($0.displayTitle) in this widget" } ?? "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private struct Flat: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
        }
    }

    private var status: String {
        switch (occupant != nil, placed) {
        case (true, true): return "Showing now"
        case (true, false): return "Not yet added"
        case (false, true): return "Widget added"
        case (false, false): return "Available"
        }
    }

    private var help: String {
        if let occupant {
            return placed
                ? "Your Slot \(slot) widget is showing \(occupant.displayTitle)"
                : "\(occupant.displayTitle) has Slot \(slot), but that widget is not on your desktop yet. "
                    + (selected ? "" : "Click for the steps to add it.")
        }
        if let candidate {
            return placed
                ? "Show \(candidate.displayTitle) in your Slot \(slot) widget"
                : "Give \(candidate.displayTitle) the Slot \(slot) widget. You get the steps to add it next."
        }
        return placed
            ? "Your Slot \(slot) widget is out but has no event. Select an event without a widget to show it here."
            : "No event uses Slot \(slot). Select an event without a widget to show it here."
    }
}

/// The green tick that says a widget on the desktop is showing an event.
struct ShowingBadge: View {
    var body: some View {
        Image(systemName: "checkmark.circle.fill")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(.green)
            .accessibilityLabel("Showing in a widget")
    }
}

/// An event's slot, on the corner of its tile in the sidebar. The number is
/// which slot widget the event has. The disc is solid green once that widget
/// is out and showing the event, as the shelf's tick is, and an outline until
/// then, as the slot picker's is.
struct SlotBadge: View {
    let slot: Int
    /// The slot's widget is out on the desktop or in Notification Centre.
    let showing: Bool

    /// Dark enough for the white number on it, which the system's green is not.
    private static let green = Color(.sRGB, red: 0.10, green: 0.53, blue: 0.24)

    var body: some View {
        let ground = Color(nsColor: .windowBackgroundColor)
        Text("\(slot)")
            .font(Face.title(9))
            .foregroundStyle(showing ? Color.white : Color.primary)
            .frame(width: 15, height: 15)
            .background(showing ? Self.green : ground, in: Circle())
            // Solid, a ring in the window's colour parts it from the tile.
            .overlay(Circle().strokeBorder(showing ? ground : Color.primary.opacity(0.75), lineWidth: showing ? 1.5 : 1))
            .animation(Motion.quick, value: showing)
            .help(showing
                ? "Showing in your Slot \(slot) widget"
                : "Has the Slot \(slot) widget, which is not placed yet")
            // The row says it, in its one sentence.
            .accessibilityHidden(true)
    }
}
