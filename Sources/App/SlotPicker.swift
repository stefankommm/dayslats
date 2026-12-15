import AppKit
import SwiftUI

/// The four slot widgets as a list to pick one from, each drawn as what is in
/// it now: this event, another event it would replace, or nothing. Stands in for a system menu,
/// which can only say all of that in one long line of text per slot.
///
/// Click a slot to move the event there and close. The arrow keys move a
/// highlight that Return chooses, 1 to 4 choose a slot outright, and Escape
/// closes and leaves things as they were.
struct SlotPicker: View {
    @ObservedObject var model: AppModel
    let event: CountdownEvent
    let title: String
    let choose: (Int) -> Void
    let close: () -> Void

    // Written without the @State attribute: its macro needs full Xcode to compile.
    /// The slot under the pointer or the arrow keys.
    private let cursor = State<Int?>(initialValue: nil)
    /// True while the highlight was last moved by the arrow keys, which shows
    /// it stronger than the pointer does: there is no pointer to say where it is.
    private let keyed = State(initialValue: false)
    @FocusState private var focused: Bool
    @Environment(\.colorScheme) private var scheme

    /// White, or in dark mode a step up from the window so the popover's edge shows.
    private static let ground = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 0.19, alpha: 1) : .white
    })

    /// Wider when an event to be replaced has a long name, so less of it is cut.
    private var width: CGFloat {
        let longest = slots.compactMap { $0 == event.slot ? nil : model.occupant(of: $0)?.displayTitle.count }.max() ?? 0
        return longest > 18 ? 292 : 248
    }

    private var slots: ClosedRange<Int> { 1...CountdownEvent.slotCount }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(Face.title(13))
                .padding(.horizontal, 8)
                .padding(.top, 4)
                .padding(.bottom, 9)
                .accessibilityAddTraits(.isHeader)
            ForEach(slots, id: \.self) { row($0) }
            // "Replaces" could be read as the other event going altogether.
            if slots.contains(where: { $0 != event.slot && model.occupant(of: $0) != nil }) {
                Text("A replaced event stays in your list, without a slot.")
                    .font(Face.text(11))
                    .foregroundStyle(Color.quiet)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8)
                    .padding(.top, 7)
                    .padding(.bottom, 3)
            }
        }
        .padding(8)
        .frame(width: width)
        // Opaque, and wide enough to fill the popover's arrow too.
        .background(Self.ground.scaleEffect(1.6))
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(.upArrow) { move(-1) }
        .onKeyPress(.downArrow) { move(1) }
        .onKeyPress(keys: [.return, "\u{3}"]) { _ in
            // With nothing highlighted, Return leaves things as they are.
            if let slot = cursor.wrappedValue { pick(slot) } else { close() }
            return .handled
        }
        .onKeyPress(characters: .decimalDigits) { press in
            guard let slot = Int(press.characters), slots.contains(slot) else { return .ignored }
            pick(slot)
            return .handled
        }
        .onKeyPress(.escape) { close(); return .handled }
        .onAppear {
            // The popover's window takes a moment to become key; focus set
            // before then is dropped.
            DispatchQueue.main.async { focused = true }
        }
    }

    // MARK: Rows

    private func row(_ slot: Int) -> some View {
        let current = event.slot == slot
        let occupant = current ? event : model.occupant(of: slot)
        let lit = cursor.wrappedValue == slot && !current
        return Button {
            pick(slot)
        } label: {
            HStack(spacing: 10) {
                SlotTile(occupant: occupant, fillable: true)
                VStack(alignment: .leading, spacing: 1) {
                    // The shelf's line: which slot, and what its widget is doing.
                    Text(digits: heading(slot, occupied: occupant != nil), size: 12.5)
                        .font(Face.title(12.5))
                    Text(digits: caption(slot, occupant: occupant, current: current), size: 11)
                        .font(Face.text(11))
                        .foregroundStyle(Color.primary.opacity(scheme == .dark ? 0.74 : 0.68))
                        .lineLimit(1)
                        // Keeps the end of a long name, where names tend to differ.
                        .truncationMode(.middle)
                }
                Spacer(minLength: 8)
                if occupant != nil {
                    // The shelf's marks, on every slot that holds an event: a
                    // green tick where the widget is out and showing it, so a
                    // choice that changes the desktop at once can be told
                    // from one that does not; a dashed ring until then.
                    let placed = model.placedSlots.contains(slot)
                    Image(systemName: placed ? "checkmark.circle.fill" : "circle.dashed")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(placed ? Color.green : Color.primary.opacity(0.45))
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 42)
            // Where the event is now is outlined; where it would go is filled.
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.primary.opacity(current ? 0.04 : lit ? glow : 0))
                    .animation(Motion.hover, value: lit))
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(Color.primary.opacity(current ? 0.09 : 0), lineWidth: 1))
            .contrastEdge(RoundedRectangle(cornerRadius: 9, style: .continuous), shown: current || lit)
            .contentShape(Rectangle())
        }
        .buttonStyle(Springy(scale: 0.98))
        .onHover { inside in
            if inside {
                keyed.wrappedValue = false
                cursor.wrappedValue = current ? nil : slot
            } else if cursor.wrappedValue == slot {
                cursor.wrappedValue = nil
            }
        }
        // A long event name is cut short in the row.
        .help(heading(slot, occupied: occupant != nil) + ". " + caption(slot, occupant: occupant, current: current))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Slot \(slot), \(spoken(slot, occupant: occupant, current: current))")
        .accessibilityAddTraits(current ? .isSelected : [])
    }

    private func caption(_ slot: Int, occupant: CountdownEvent?, current: Bool) -> String {
        if current { return String(localized: "This event is here now") }
        if let occupant { return String(localized: "Replaces \(occupant.displayTitle)") }
        // The one choice that shows the event at once and takes nothing away.
        return model.placedSlots.contains(slot)
            ? String(localized: "Empty · shows it straight away") : String(localized: "Empty")
    }

    /// "Slot 1 · Showing": the widget's side of it beside the number, in
    /// words, so that the tick and the ring are not the only way to tell.
    private func heading(_ slot: Int, occupied: Bool) -> String {
        let placed = model.placedSlots.contains(slot)
        // As on the shelf: an empty slot with no widget out is only its number.
        if !occupied && !placed { return String(localized: "Slot \(slot)") }
        let status = occupied && placed ? String(localized: "Showing")
            : placed ? String(localized: "Placed") : String(localized: "Not placed")
        return String(localized: "Slot \(slot)") + " · " + status
    }

    private func spoken(_ slot: Int, occupant: CountdownEvent?, current: Bool) -> String {
        let placed = model.placedSlots.contains(slot)
        if current { return placed ? "showing this event now" : "this event is assigned here, widget not placed yet" }
        if let occupant {
            return "replaces \(occupant.displayTitle), " + (placed ? "which its widget is showing now" : "widget not placed yet")
        }
        return placed ? "empty, widget placed" : "empty, widget not placed yet"
    }

    // MARK: Choosing

    /// Choosing the slot the event is already in just closes.
    private func pick(_ slot: Int) {
        if slot != event.slot { choose(slot) }
        close()
    }

    /// How strongly the highlighted row is filled: more in dark mode, where a
    /// faint fill is lost, and more under the arrow keys than under the pointer.
    private var glow: Double {
        (scheme == .dark ? 0.13 : 0.1) + (keyed.wrappedValue ? 0.05 : 0)
    }

    /// Arrow keys: steps the highlight over the slots the event is not in,
    /// starting from the event's own.
    private func move(_ step: Int) -> KeyPress.Result {
        let open = slots.filter { $0 != event.slot }
        let from = cursor.wrappedValue ?? event.slot ?? (step > 0 ? slots.lowerBound - 1 : slots.upperBound + 1)
        // Past either end it comes round to the other.
        let next = step > 0
            ? open.first { $0 > from } ?? open.first
            : open.last { $0 < from } ?? open.last
        if let next {
            cursor.wrappedValue = next
            keyed.wrappedValue = true
        }
        return .handled
    }
}

/// What a slot holds, drawn the way the sidebar draws an event: its icon on its
/// colour. An empty slot is a dashed outline.
struct SlotTile: View {
    let occupant: CountdownEvent?
    var side: CGFloat = 30
    /// Draws a plus in the empty slot, where a click would fill it.
    var fillable = false
    @Environment(\.strongEdges) private var strongEdges

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: side * 4 / 15, style: .continuous)
        Group {
            if let occupant {
                Image(systemName: occupant.symbol)
                    .font(.system(size: side * 0.4, weight: .bold))
                    .foregroundStyle(occupant.onSurface)
                    .frame(width: side, height: side)
                    .background(occupant.surface)
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(Color.primary.opacity(0.18), lineWidth: 1))
            } else {
                shape.fill(Color.primary.opacity(0.04))
                    .frame(width: side, height: side)
                    .overlay {
                        if fillable {
                            Image(systemName: "plus")
                                .font(.system(size: side / 3, weight: .semibold))
                                .foregroundStyle(Color.primary.opacity(0.55))
                        }
                    }
                    .overlay(
                        shape.strokeBorder(
                            Color.primary.opacity(strongEdges ? 0.65 : 0.32), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
            }
        }
        .accessibilityHidden(true)
    }
}

/// The app's own small button: a quiet grey lozenge that darkens under the
/// pointer, darker when pressed or while the popover it opened is up.
struct DockButton: View {
    let label: String
    var chevron = false
    /// Stays pressed while the popover it opened is up.
    var held = false
    /// For the lesser of two buttons side by side.
    var quiet = false
    let action: () -> Void
    // Written without the @State attribute: its macro needs full Xcode to compile.
    private let hovered = State(initialValue: false)

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(label)
                    .font(Face.title(12.5))
                    .foregroundStyle(quiet ? Color.primary.opacity(0.72) : Color.primary)
                if chevron {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(Color.quiet)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 28)
        }
        .buttonStyle(Lozenge(lifted: hovered.wrappedValue, held: held))
        .onHover { hovered.wrappedValue = $0 }
    }

    private struct Lozenge: ButtonStyle {
        let lifted: Bool
        let held: Bool

        func makeBody(configuration: Configuration) -> some View {
            let fill = configuration.isPressed ? 0.16 : held ? 0.13 : lifted ? 0.1 : 0.06
            return configuration.label
                .background(Color.primary.opacity(fill).animation(Motion.hover, value: fill))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .contrastEdge(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .contentShape(Rectangle())
                .animation(Motion.press) {
                    $0.scaleEffect(configuration.isPressed && !Motion.still ? 0.96 : 1)
                }
        }
    }
}
