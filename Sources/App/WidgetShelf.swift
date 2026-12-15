import SwiftUI

/// The slot widgets at the foot of the sidebar: what each one in use holds,
/// and whether its widget is out to show it, then one spare slot while there
/// is one. Without it a slot is only met one event at a time, in that event's
/// own set-up steps.
///
/// It opens and closes on its heading. Until that has been clicked it is
/// closed while no slot is in use, so that someone with no slot widgets gets
/// the room for the list, and open once one is.
///
/// Click a slot that holds an event to go to that event. An empty slot shows
/// a plus while an event is selected: click it to put the event there, or to
/// move it there from the slot it has.
struct WidgetShelf: View {
    @EnvironmentObject private var model: AppModel
    /// Open or closed as last left. Nil until the heading has been clicked.
    @AppStorage("widgetShelfOpen") private var remembered: Bool?
    // Written without the @State attribute: its macro needs full Xcode to compile.
    /// The same, for this window alone: demo events leave no settings behind.
    private let chosen = State<Bool?>(initialValue: nil)
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        // The selected event: an empty slot can take it, whether or not it
        // has a slot already.
        let candidate = model.events.first { $0.id == model.selection }
        // A widget that is out counts too: unassigned, it is still on the
        // desktop, and the shelf is where it can be given an event again.
        let inUse = model.events.contains { $0.slot != nil } || !model.placedSlots.isEmpty
        let open = chosen.wrappedValue ?? (Snapshot.isDemo ? nil : remembered) ?? inUse

        VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1)
                .padding(.horizontal, 8)
            Button {
                withAnimation(Motion.settle) { chosen.wrappedValue = !open }
                if !Snapshot.isDemo { remembered = !open }
            } label: {
                HStack(spacing: 5) {
                    Text("Widgets")
                        .font(Face.title(12))
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.forward")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Color.quiet)
                        // Points the way the language reads, then turns down:
                        // clockwise from right, the other way from left.
                        .rotationEffect(.degrees(open ? (direction == .rightToLeft ? -90 : 90) : 0))
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 8)
                .frame(height: 30)
                .ground(RoundedRectangle(cornerRadius: 8, style: .continuous), rest: 0, lift: 0.05)
                .contentShape(Rectangle())
            }
            .buttonStyle(Springy(scale: 0.985))
            .padding(.top, 5)
            .help(open ? "Hide the slot widgets" : "Show the slot widgets and what each one holds")
            .accessibilityAddTraits(.isHeader)
            .accessibilityValue(open ? Text("Expanded") : Text("Collapsed"))
            if open {
                VStack(alignment: .leading, spacing: 0) {
                    Text("A slot widget shows the one event you assign to it. **Wall**, **Next up**, **All events**, **Time ahead** and **Year in slats**, in the same widget gallery, need no slot.")
                        .font(Face.text(11))
                        .foregroundStyle(Color.quiet)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 8)
                        .padding(.horizontal, 8)
                    VStack(spacing: 2) {
                        // The slots in use and one spare: an empty slot is
                        // only ever needed one at a time.
                        let free = model.firstFreeSlot
                        let slots = (1...CountdownEvent.slotCount).filter {
                            $0 == free || model.occupant(of: $0) != nil
                        }
                        ForEach(slots, id: \.self) { slot in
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
                                    // Through the model, as every slot change
                                    // goes: one step for Edit > Undo.
                                    model.assign(slot: slot, to: candidate.id)
                                }
                                // As a click in the list does: the arrow keys go back to it.
                                model.sidebarFocusRequests += 1
                            }
                        }
                    }
                    YearInSlatsShelfPreview(events: model.events, now: model.now)
                        .contrastEdge(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .padding(.top, 8)
                        .help("Year in slats widget: add it from the macOS widget gallery")
                }
                .transition(.opacity)
            }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, open ? 10 : 5)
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
        guard hovered.wrappedValue, occupant == nil, let candidate else { return nil }
        if candidate.slot != nil { return String(localized: "Move \(candidate.displayTitle) here") }
        // Only a widget that is out can show it straight away.
        return placed
            ? String(localized: "Show \(candidate.displayTitle)")
            : String(localized: "Assign \(candidate.displayTitle)")
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                SlotTile(occupant: occupant, side: 26, fillable: candidate != nil)
                VStack(alignment: .leading, spacing: 0) {
                    Text(offer ?? occupant?.displayTitle ?? String(localized: "Empty"))
                        .font(occupant == nil ? Face.text(12) : Face.title(12))
                        .foregroundStyle(occupant == nil && offer == nil ? Color.quiet : Color.primary)
                        .lineLimit(1)
                    // An empty slot with no widget out is only its number:
                    // "Not placed" three times over read as three things to do.
                    Text(digits: occupant == nil && !placed ? String(localized: "Slot \(slot)") : String(localized: "Slot \(slot)") + " · " + status, size: 10.5)
                        .font(Face.text(10.5))
                        .foregroundStyle(Color.quiet)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if occupant != nil {
                    // A green tick once the widget is out to show the event.
                    // Until then a dashed ring, as an empty slot's tile is
                    // dashed: a grey tick read as done.
                    if placed {
                        ShowingBadge()
                    } else {
                        Image(systemName: "circle.dashed")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Color.primary.opacity(0.45))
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
        .accessibilityLabel("Slot \(slot), \(occupant?.displayTitle ?? "empty"), \(status.lowercased())")
        .accessibilityHint(hint)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private struct Flat: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
        }
    }

    private var hint: String {
        if occupant != nil { return String(localized: "Opens this event") }
        guard let candidate else { return "" }
        if candidate.slot != nil { return String(localized: "Moves \(candidate.displayTitle) to this slot") }
        return placed
            ? String(localized: "Shows \(candidate.displayTitle) in this widget")
            : String(localized: "Assigns \(candidate.displayTitle) to this slot")
    }

    /// The widget's side of it, after "Slot N": the line above already says
    /// which event is assigned, or "Empty". Short, so that it is not cut
    /// off in the narrowest sidebar beside the tick.
    private var status: String {
        switch (occupant != nil, placed) {
        case (true, true): return String(localized: "Showing")
        case (false, true): return String(localized: "Placed")
        case (_, false): return String(localized: "Not placed")
        }
    }

    private var help: String {
        if let occupant {
            if placed { return String(localized: "Your Slot \(slot) widget is showing \(occupant.displayTitle)") }
            let waiting = String(
                localized: "\(occupant.displayTitle) is assigned to Slot \(slot), but that widget is not placed yet.")
            return selected ? waiting : waiting + " " + String(localized: "Click for the steps to place it.")
        }
        if let candidate {
            if let from = candidate.slot {
                return String(localized: "Move \(candidate.displayTitle) from Slot \(from) to Slot \(slot)")
            }
            return placed
                ? String(localized: "Show \(candidate.displayTitle) in your Slot \(slot) widget")
                : String(localized: "Assign \(candidate.displayTitle) to Slot \(slot). The steps to place its widget come next.")
        }
        return placed
            ? String(localized: "Your Slot \(slot) widget is placed but empty. Select an event to show it here.")
            : String(localized: "Slot \(slot) is empty. Select an event to assign it.")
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
            .font(Face.numeral(12))
            .contentTransition(.numericText())
            .padding(.bottom, -2)
            .foregroundStyle(showing ? Color.white : Color.primary)
            .frame(width: 15, height: 15)
            .background(showing ? Self.green : ground, in: Circle())
            // Solid, a ring in the window's colour parts it from the tile.
            .overlay(Circle().strokeBorder(showing ? ground : Color.primary.opacity(0.75), lineWidth: showing ? 1.5 : 1))
            .animation(Motion.quick, value: showing)
            .help(showing
                ? "Showing in your Slot \(slot) widget"
                : "Assigned to Slot \(slot). Its widget is not placed yet")
            // The row says it, in its one sentence.
            .accessibilityHidden(true)
    }
}
