import AppKit
import SwiftUI

// The window is two columns under a hidden title bar: a quiet sidebar of
// events, and a studio for the selected one. The studio leads with the real
// small and medium widgets, so what you edit is what lands on the desktop.

struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        HStack(spacing: 0) {
            Sidebar()
            Group {
                if let id = model.selection, let binding = model.binding(for: id) {
                    Studio(event: binding)
                        .id(id)
                } else {
                    EmptyState()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .textBackgroundColor))
        }
        .ignoresSafeArea(.container, edges: .top)
        .background(WindowChrome())
        .onAppear { model.windowAppeared() }
        .onDisappear { model.windowClosed() }
        .sheet(isPresented: Binding(
            get: { model.draft != nil }, set: { if !$0 { model.draft = nil } })
        ) {
            NewEventSheet(event: model.draftBinding)
        }
        .confirmationDialog(
            "Delete “\(model.pendingDeleteTitle)”?",
            isPresented: Binding(
                get: { model.pendingDelete != nil }, set: { if !$0 { model.pendingDelete = nil } })
        ) {
            Button("Delete Event", role: .destructive) {
                if let id = model.pendingDelete { model.delete(id) }
                model.pendingDelete = nil
            }
        } message: {
            Text("This removes it from Dayslats and from any widget showing it.")
        }
        // Last, so the sheet and the popovers hear of it too.
        .environment(\.strongEdges, contrast == .increased || Snapshot.contrast)
    }
}

/// True while Increase Contrast is on in System Settings: faint fills get an
/// outline and hairlines are drawn heavier.
private struct StrongEdgesKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var strongEdges: Bool {
        get { self[StrongEdgesKey.self] }
        set { self[StrongEdgesKey.self] = newValue }
    }
}

/// Removes the hairline macOS draws under the (hidden) title bar, which would
/// otherwise cut across the sidebar and the studio.
struct WindowChrome: NSViewRepresentable {
    final class Probe: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.titlebarSeparatorStyle = .none
            window?.titlebarAppearsTransparent = true
        }
    }

    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ view: Probe, context: Context) {}
}

/// A hairline that keeps a coloured shape defined when its colour is close to
/// the background: Fog in light mode, Ink in dark mode.
private struct Hairline<S: InsettableShape>: ViewModifier {
    let shape: S
    @Environment(\.strongEdges) private var strong

    func body(content: Content) -> some View {
        content.overlay(shape.strokeBorder(Color.primary.opacity(strong ? 0.6 : 0.18), lineWidth: 1))
    }
}

/// An outline for a control that is otherwise only a faint fill. Drawn when
/// Increase Contrast is on in System Settings, and not at all without it.
private struct ContrastEdge<S: InsettableShape>: ViewModifier {
    let shape: S
    var shown = true
    @Environment(\.strongEdges) private var strong

    func body(content: Content) -> some View {
        content.overlay {
            if shown, strong { shape.strokeBorder(Color.primary.opacity(0.6), lineWidth: 1) }
        }
    }
}

extension View {
    fileprivate func hairline<S: InsettableShape>(_ shape: S) -> some View {
        modifier(Hairline(shape: shape))
    }

    func contrastEdge<S: InsettableShape>(_ shape: S, shown: Bool = true) -> some View {
        modifier(ContrastEdge(shape: shape, shown: shown))
    }
}

struct EmptyState: View {
    @EnvironmentObject private var model: AppModel
    // Written without the @State attribute: its macro needs full Xcode to compile.
    /// False until the view is on show; then the slats stand up one by one.
    private let risen = State(initialValue: Motion.still)

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 4) {
                ForEach(0..<9, id: \.self) { index in
                    Rectangle()
                        .frame(width: 7, height: 44)
                        .scaleEffect(y: risen.wrappedValue ? 1 : 0.1, anchor: .bottom)
                        .opacity(risen.wrappedValue ? (index < 6 ? 0.8 : 0.2) : 0)
                        .animation(Motion.settle?.delay(0.15 + Double(index) * 0.04), value: risen.wrappedValue)
                }
            }
            .padding(.bottom, 10)
            .accessibilityHidden(true)
            .onAppear { risen.wrappedValue = true }
            Text("What are you looking forward to?")
                .font(Face.title(20))
            Text("Add a launch, a trip or a birthday and count the days.")
                .font(Face.text(13))
                .foregroundStyle(.secondary)
            Button("New Event…") { model.beginDraft() }
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .padding(.top, 4)
        }
        .padding(40)
    }
}

// MARK: Sidebar

struct Sidebar: View {
    @EnvironmentObject private var model: AppModel
    @FocusState private var focused: Bool
    /// The selection's fill, which slides from row to row.
    @Namespace private var marker

    var body: some View {
        // Sorted once for the whole pass: finished events come after the rest.
        let sorted = model.sortedEvents
        let split = sorted.firstIndex { $0.isFinished(at: model.now) } ?? sorted.endIndex
        let upcoming = Array(sorted[..<split])
        let finished = Array(sorted[split...])

        VStack(spacing: 0) {
            // Shares its row with the window's traffic lights.
            HStack {
                Spacer()
                Button {
                    model.beginDraft()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .bold))
                        Text("New Event")
                            .font(Face.title(12))
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 24)
                    .ground(Capsule(), rest: 0.07, lift: 0.13)
                    .contrastEdge(Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(Springy())
                .help("New event (⌘N)")
            }
            .padding(.horizontal, 12)
            // Centred on the traffic lights.
            .frame(height: 32)
            .padding(.bottom, 12)

            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    rows(upcoming)
                    if !finished.isEmpty {
                        Text("Finished")
                            .font(Face.text(11))
                            .foregroundStyle(.secondary)
                            .padding(.leading, 8)
                            .padding(.top, 16)
                            .padding(.bottom, 4)
                        rows(finished)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 12)
                // A new end date slides the row to its new place.
                .animation(Motion.settle, value: [upcoming.map(\.id), finished.map(\.id)])
            }
            // Arrow keys can move the selection past the visible rows.
            .onChange(of: model.selection) { _, id in
                if let id { proxy.scrollTo(id) }
            }
            // A new end date can move the selected row somewhere else in the list.
            .onChange(of: sorted.map(\.id)) { _, _ in
                if let id = model.selection { proxy.scrollTo(id) }
            }
            }

            WidgetShelf()
        }
        .frame(width: 236)
        .background(Color(nsColor: .windowBackgroundColor))
        .overlay(alignment: .trailing) {
            Rectangle().fill(Color(nsColor: .separatorColor)).frame(width: 1)
        }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(.upArrow) { model.moveSelection(by: -1); return .handled }
        .onKeyPress(.downArrow) { model.moveSelection(by: 1); return .handled }
        .onAppear { focused = true }
        .onChange(of: model.sidebarFocusRequests) { _, _ in focused = true }
    }

    private func rows(_ events: [CountdownEvent]) -> some View {
        ForEach(events) { event in
            Button {
                model.select(event.id)
                focused = true
            } label: {
                SidebarRow(
                    event: event, now: model.now, selected: model.selection == event.id,
                    showing: event.slot.map(model.placedSlots.contains) ?? false, marker: marker)
            }
            .buttonStyle(Springy(scale: 0.985))
            .contextMenu {
                Button("Delete Event…", role: .destructive) { model.requestDelete(event.id) }
            }
            .id(event.id)
            .accessibilityAddTraits(model.selection == event.id ? .isSelected : [])
        }
    }
}

/// A sidebar entry: the event's colour and icon as a tile, its name and end
/// date, and the days left in the numeral face.
struct SidebarRow: View {
    let event: CountdownEvent
    let now: Date
    let selected: Bool
    /// True while a widget on the desktop is showing this event.
    var showing = false
    /// Shared by every row, so the selection's fill can slide between them.
    let marker: Namespace.ID

    var body: some View {
        let h = event.headline(at: now)
        let finished = event.isFinished(at: now)
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        Hovering { hovered in
            HStack(spacing: 10) {
                Image(systemName: event.symbol)
                    .font(.system(size: 13, weight: .bold))
                    .contentTransition(.symbolEffect(.replace))
                    .foregroundStyle(event.onSurface)
                    .frame(width: 30, height: 30)
                    .background(event.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .hairline(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .opacity(finished ? 0.55 : 1)
                    .animation(Motion.quick, value: event.symbol)
                    .animation(Motion.settle, value: event.colorHex)
                    .overlay(alignment: .bottomTrailing) {
                        // Hangs off the tile's trailing corner, on either side.
                        if showing { ShowingBadge(ringed: true).padding([.bottom, .trailing], -4) }
                    }
                VStack(alignment: .leading, spacing: 1) {
                    Text(event.displayTitle)
                        .font(Face.title(13))
                        .lineLimit(1)
                    HStack(spacing: 3) {
                        if let recurrence = event.recurrence {
                            Image(systemName: "repeat")
                                .font(.system(size: 8.5, weight: .bold))
                                .help("Repeats \(recurrence.phrase)")
                        }
                        Text(shortDate)
                            .font(Face.text(10.5))
                            .lineLimit(1)
                        if let slot = event.slot {
                            // Kept whole: with the repeat mark on the line, the
                            // date gives way before the slot does.
                            Text("· Slot \(slot)")
                                .font(Face.text(10.5))
                                .lineLimit(1)
                                .fixedSize()
                                .layoutPriority(1)
                        }
                    }
                    .foregroundStyle(.secondary)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(event.recurrence.map { "\(subtitle), repeats \($0.phrase)" } ?? subtitle)
                }
                Spacer(minLength: 6)
                if h.isWord {
                    // The end day itself: "Done", or "Today" for a repeating event.
                    Text(h.value)
                        .font(Face.title(12))
                } else if finished {
                    Text("\(h.value)d ago")
                        .font(Face.text(11))
                        .foregroundStyle(.secondary)
                } else {
                    HStack(alignment: .center, spacing: 2) {
                        Text(h.value)
                            .font(Face.numeral(25))
                            .padding(.bottom, -6)
                            .contentTransition(.numericText(value: Double(h.value) ?? 0))
                            .animation(Motion.quick, value: h.value)
                        Text(h.isHours ? "h" : "d")
                            .font(Face.text(11))
                            .foregroundStyle(.secondary)
                            .padding(.top, 5)
                    }
                }
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 46, maxHeight: 46)
            .background {
                if selected {
                    shape.fill(Color.primary.opacity(0.09))
                        .matchedGeometryEffect(id: "selection", in: marker)
                }
            }
            .background(
                shape.fill(Color.primary.opacity(hovered && !selected ? 0.045 : 0))
                    .animation(Motion.hover, value: hovered))
            .contrastEdge(shape, shown: selected)
            .contentShape(Rectangle())
        }
    }

    /// The end date as the row shows it: without the year while that is this
    /// year, so the repeat mark and the slot fit on the line beside it.
    private var shortDate: String {
        let cal = Calendar.current
        guard cal.component(.year, from: event.end) == cal.component(.year, from: now) else {
            return event.end.formatted(date: .abbreviated, time: .omitted)
        }
        return event.end.formatted(.dateTime.day().month(.abbreviated))
    }

    /// The whole line in words, for VoiceOver.
    private var subtitle: String {
        let date = event.end.formatted(date: .abbreviated, time: .omitted)
        guard let slot = event.slot else { return date }
        return "\(date) · Slot \(slot)"
    }
}

// MARK: Studio

/// Everything about one event: its name, its widgets, and the few controls
/// that shape them.
struct Studio: View {
    @EnvironmentObject private var model: AppModel
    @Binding var event: CountdownEvent
    @FocusState private var nameFocused: Bool
    // Written without the @State attribute: its macro needs full Xcode to compile.
    private let nameHovered = State(initialValue: false)

    static let width: CGFloat = 560
    static let labelWidth: CGFloat = 64

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                Group {
                    WidgetTray(event: $event)
                    VStack(alignment: .leading, spacing: 18) {
                        row("Dates") { DateFields(event: $event) }
                        row("Repeat", alignment: .top, labelInset: 7) {
                            RepeatField(
                                event: $event, now: model.now,
                                stored: model.events.first { $0.id == event.id } ?? event)
                        }
                        row("Style", alignment: .top) { StylePicker(event: $event, now: model.now) }
                        row("Colour") { SwatchPicker(colorHex: $event.colorHex) }
                        row("Icon", alignment: .top) { IconPicker(event: $event) }
                    }
                }
                // Clicking a control ends a name edit, so the arrow keys go
                // back to the list instead of staying in the text field.
                .simultaneousGesture(TapGesture().onEnded {
                    if nameFocused { model.sidebarFocusRequests += 1 }
                })
            }
            .frame(width: Self.width)
            // The widget panel changes height: the rows under it move with it.
            .animation(Motion.settle, value: event.slot)
            .animation(Motion.settle, value: model.placedSlots)
            .padding(.horizontal, 28)
            .padding(.top, 20)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity)
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: event.symbol)
                .font(.system(size: 16, weight: .bold))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(event.onSurface)
                .frame(width: 38, height: 38)
                .background(event.surface)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .hairline(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .animation(Motion.quick, value: event.symbol)
                .animation(Motion.settle, value: event.colorHex)
                .accessibilityHidden(true)
            TextField("Event name", text: $event.title, prompt: Text("Event name"))
                .textFieldStyle(.plain)
                .font(Face.title(24))
                .focused($nameFocused)
                .padding(.horizontal, 8)
                .frame(height: 38)
                // A field shows up under the pointer, so the name reads as editable.
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(nameFocused ? 0.06 : nameHovered.wrappedValue ? 0.045 : 0))
                        .animation(Motion.hover, value: nameHovered.wrappedValue)
                        .animation(Motion.hover, value: nameFocused))
                .padding(.leading, -8)
                .onHover { nameHovered.wrappedValue = $0 }
                // Return or Escape ends the edit and gives the arrow keys back to the list.
                .onSubmit { model.sidebarFocusRequests += 1 }
                .onExitCommand { model.sidebarFocusRequests += 1 }
                .help("Click to rename")
                .accessibilityLabel("Event name")
            Button {
                model.requestDelete(event.id)
            } label: {
                // Under the pointer it says what it does: red, on a red ground.
                Hovering { hovered in
                    Image(systemName: "trash")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(hovered ? Color.red : Color.secondary)
                        .frame(width: 28, height: 28)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.red.opacity(hovered ? 0.12 : 0)))
                        .contentShape(Rectangle())
                        .animation(Motion.hover, value: hovered)
                }
            }
            .buttonStyle(Springy(scale: 0.9))
            .help("Delete event (⌘⌫)")
            .accessibilityLabel("Delete event")
        }
    }

    private func row<Content: View>(
        _ label: String, alignment: VerticalAlignment = .center, labelInset: CGFloat = 3,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(alignment: alignment, spacing: 0) {
            Text(label)
                .font(Face.text(12))
                .foregroundStyle(.secondary)
                .frame(width: Self.labelWidth, alignment: .leading)
                .padding(.top, alignment == .top ? labelInset : 0)
            content()
            Spacer(minLength: 0)
        }
    }
}

/// A card at widget size on its coloured surface.
struct CardTile: View {
    let event: CountdownEvent
    let now: Date
    var wide = false
    // Written without the @State attribute: its macro needs full Xcode to compile.
    /// False until the card is on show; then its marks fill up to today.
    private let drawn = State(initialValue: Motion.still)

    var body: some View {
        let glass = Self.desktopIsGlass
        let shape = RoundedRectangle(cornerRadius: glass ? 27 : 22, style: .continuous)
        let size = CGSize(width: wide ? 344 : 164, height: 164)
        let reveal = drawn.wrappedValue ? 1.0 : 0
        EventCard(event: event, now: now, wide: wide, reveal: reveal)
            .padding(16)
            .frame(width: size.width, height: size.height)
            .background(EventSurface(event: event, now: now, reveal: reveal))
            .overlay { if glass { Self.sheen } }
            .clipShape(shape)
            .hairline(shape)
            .overlay { if glass { shape.strokeBorder(Self.rim, lineWidth: 1.5).blendMode(.plusLighter) } }
            .modifier(Tilt(size: size))
            .animation(Motion.settle, value: look)
            .onAppear {
                withAnimation(Motion.sweep) { drawn.wrappedValue = true }
            }
    }

    /// What animates on the card when it changes: the dates, style, colour
    /// and icon, and the count. Not the name, which would blur while it is typed.
    private var look: [AnyHashable] {
        var unnamed = event
        unnamed.title = ""
        unnamed.slot = nil
        return [unnamed, event.headline(at: now).value, event.progress(at: now)]
    }

    /// From macOS 26 the desktop sets widgets in glass: the colour is lit from
    /// above and the top and bottom edges catch the light. The preview copies
    /// that, so it looks like the widget it stands for. The real glass also
    /// picks up the wallpaper, which a preview cannot know.
    private static var desktopIsGlass: Bool {
        if #available(macOS 26, *) { return true }
        return false
    }

    private static let sheen = LinearGradient(
        stops: [
            .init(color: .white.opacity(0.16), location: 0),
            .init(color: .white.opacity(0.10), location: 0.5),
            .init(color: .white.opacity(0.05), location: 1),
        ], startPoint: .top, endPoint: .bottom)

    private static let rim = LinearGradient(
        stops: [
            .init(color: .white.opacity(0.42), location: 0),
            .init(color: .white.opacity(0.06), location: 0.07),
            .init(color: .white.opacity(0), location: 0.5),
            .init(color: .white.opacity(0.06), location: 0.93),
            .init(color: .white.opacity(0.34), location: 1),
        ], startPoint: .top, endPoint: .bottom)
}

// MARK: Widgets and the desktop

/// The two widget sizes at real size, and under them the way onto the desktop.
struct WidgetTray: View {
    @EnvironmentObject private var model: AppModel
    @Binding var event: CountdownEvent

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                preview(wide: false, caption: "Small widget")
                preview(wide: true, caption: "Medium widget")
            }
            .padding(.top, 20)
            .padding(.bottom, 12)

            Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1)

            DesktopDock(event: event)
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
        }
        .frame(maxWidth: .infinity)
        .background(Color.primary.opacity(0.045))
        .clipShape(shape)
        .hairline(shape)
    }

    private func preview(wide: Bool, caption: String) -> some View {
        VStack(spacing: 7) {
            CardTile(event: event, now: model.now, wide: wide)
            Text(caption)
                .font(Face.text(11))
                .foregroundStyle(.secondary)
        }
    }
}

/// Gives the event one of the numbered slot widgets and says, in three steps,
/// how to get that widget onto the desktop.
struct DesktopDock: View {
    @EnvironmentObject private var model: AppModel
    let event: CountdownEvent
    // Written without the @State attribute: its macro needs full Xcode to compile.
    private let stepsReopened = State(initialValue: false)
    private let picking = State(initialValue: Snapshot.opensSlots)

    var body: some View {
        if let slot = event.slot {
            pinned(slot)
        } else {
            unpinned
        }
    }

    private var unpinned: some View {
        HStack(spacing: 12) {
            Image(systemName: "macwindow.badge.plus")
                .font(.system(size: 20, weight: .regular))
                .foregroundStyle(.secondary)
                .frame(width: 30)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Put this countdown on your desktop")
                    .font(Face.title(13))
                Text(unpinnedHint)
                    .font(Face.text(11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if let free = model.firstFreeSlot {
                Button("Set Up Widget") { model.assign(slot: free, to: event.id) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .help("Shows this event in the widget named Slot \(free)")
            } else {
                // Every slot is taken: ask which event to take off its widget.
                Button("Set Up Widget") { picking.wrappedValue = true }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .popover(isPresented: picking.projectedValue, arrowEdge: .bottom) {
                        picker("Choose a widget")
                    }
            }
        }
    }

    private func picker(_ title: String) -> some View {
        SlotPicker(model: model, event: event, title: title) { slot in
            stepsReopened.wrappedValue = false
            model.assign(slot: slot, to: event.id)
        } close: {
            picking.wrappedValue = false
        }
    }

    /// What "Set Up Widget" will lead to: straight onto a widget that is already
    /// out and empty, or to the steps for dragging one out.
    private var unpinnedHint: LocalizedStringKey {
        if let free = model.firstFreeSlot, model.placedSlots.contains(free) {
            return "Your **Slot \(free)** widget is empty and will show it straight away."
        }
        if model.firstFreeSlot == nil {
            return "All four slot widgets are in use. Choose one to show this event instead."
        }
        return "Give it a widget of its own to drag out of the macOS widget gallery. The **Next up** and **All events** widgets fill themselves in."
    }

    private func pinned(_ slot: Int) -> some View {
        // WidgetKit says whether this slot's widget is out on the desktop or in
        // Notification Centre. Until it is, the steps to put it there stay up.
        let placed = model.placedSlots.contains(slot)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: placed ? "checkmark.circle.fill" : "macwindow.badge.plus")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(placed ? Color.green : Color.secondary)
                    // The tick takes the icon's place once the widget is out.
                    .contentTransition(.symbolEffect(.replace))
                    .accessibilityHidden(true)
                Text(placed
                    ? "Showing in your “Slot \(slot)” widget"
                    : "Add the “Slot \(slot)” widget to your desktop")
                    .font(Face.title(13))
                if placed {
                    // The widget may sit in Notification Centre, or a second copy may be wanted.
                    Button(stepsReopened.wrappedValue ? "Hide steps" : "How to add it") {
                        withAnimation(Motion.settle) { stepsReopened.wrappedValue.toggle() }
                    }
                    .buttonStyle(.link)
                    .font(Face.text(11.5))
                    .padding(.leading, 2)
                }
                Spacer(minLength: 8)
                DockButton(label: "Change", chevron: true, held: picking.wrappedValue) { picking.wrappedValue = true }
                    .help("Show this event in a different slot widget")
                    .accessibilityLabel("Change widget")
                    .popover(isPresented: picking.projectedValue, arrowEdge: .bottom) {
                        picker("Move to widget")
                    }
                DockButton(label: "Remove", quiet: true) {
                    stepsReopened.wrappedValue = false
                    model.assign(slot: nil, to: event.id)
                }
                .help("Take this event off its widget")
                .accessibilityLabel("Remove from widget")
            }
            // The buttons are taller than the line of type they sit on.
            .padding(.vertical, -3)

            if !placed || stepsReopened.wrappedValue {
                HStack(alignment: .top, spacing: 14) {
                    step(1, "Right-click the desktop and choose **Edit Widgets**.")
                    step(2, "Search for **Dayslats** in the widget gallery.")
                    step(3, "Drag the **Slot \(slot)** widget onto the desktop.")
                }
                .transition(.opacity.combined(with: .offset(y: -6)))
            }
        }
    }

    private func step(_ number: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("\(number)")
                .font(Face.numeral(30))
                .padding(.bottom, -8)
                .accessibilityHidden(true)
            Text(text)
                .font(Face.text(11.5))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: Controls

/// Start and end dates. Moving the start past the end pushes the end along,
/// so the span can never be empty.
struct DateFields: View {
    @Binding var event: CountdownEvent

    var body: some View {
        HStack(spacing: 8) {
            DateButton(label: "Start date", date: start, earliest: nil, event: event)
            Image(systemName: "arrow.forward")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            DateButton(
                label: "End date", date: $event.end, earliest: Self.dayAfter(event.start), event: event,
                startsOpen: Snapshot.opensCalendar && !Snapshot.opensNew)
            Text(Counted.text("span.days", event.spanDays, one: "%lld day in total", other: "%lld days in total"))
                .font(Face.text(12))
                .foregroundStyle(.secondary)
                .padding(.leading, 8)
                .contentTransition(.numericText(value: Double(event.spanDays)))
                .animation(Motion.quick, value: event.spanDays)
        }
    }

    private var start: Binding<Date> {
        Binding(
            get: { event.start },
            set: { newValue in
                // Both dates in one write. Saved one at a time, a repeating
                // event would drop a start that is still past its end.
                var moved = event
                moved.start = newValue
                if moved.end < Self.dayAfter(newValue) { moved.end = Self.dayAfter(newValue) }
                event = moved
            })
    }

    /// Midnight after the given moment: the earliest an event starting then can end.
    static func dayAfter(_ date: Date) -> Date { Calendar.current.dayAfter(date) }
}

/// A choice in a short row of them. The chosen one is drawn solid.
struct Chip: View {
    let label: String
    let selected: Bool
    /// Shared by a row of chips where one is always chosen, so the solid
    /// ground slides from the old choice to the new.
    var slide: Namespace.ID? = nil
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        Button(action: action) {
            Text(label)
                .font(selected ? Face.title(12) : Face.text(12))
                .foregroundStyle(selected ? Color(nsColor: .windowBackgroundColor) : Color.primary)
                .padding(.horizontal, 9)
                .frame(height: 28)
                .background {
                    if selected, let slide {
                        shape.fill(Color.primary).matchedGeometryEffect(id: "chosen", in: slide)
                    } else if selected {
                        shape.fill(Color.primary)
                    }
                }
                .ground(shape, lift: selected ? 0.06 : 0.105)
                .contrastEdge(shape, shown: !selected)
                .contentShape(Rectangle())
        }
        .buttonStyle(Springy())
        .fixedSize()
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Whether the event starts over when it ends, and under the choices, what
/// that will mean for this event in plain words.
struct RepeatField: View {
    @EnvironmentObject private var model: AppModel
    @Binding var event: CountdownEvent
    let now: Date
    /// The event as saved. A repeating event is shown on its current round,
    /// but the rounds to come are counted from the dates it was given.
    let stored: CountdownEvent
    /// In the New Event sheet: leaves out the line about an event that does
    /// not repeat.
    let brief: Bool
    // Written without the @State attribute: its macro needs full Xcode to compile.
    /// True while Custom is the choice, which it can be with a repeat that
    /// also has a name: every 1 week on the way to every 2.
    private let custom: State<Bool>
    /// The event as it was before a repeat was turned on in this visit. While
    /// its dates stand, each repeat is tried on them, and Never puts them back.
    private let before = State<CountdownEvent?>(initialValue: nil)
    /// The count as typed, while it is being typed.
    private let typed = State<String?>(initialValue: nil)
    @FocusState private var typing: Bool
    /// The solid ground of the chosen repeat, and of the chosen unit.
    @Namespace private var choice
    @Namespace private var unitChoice

    init(event: Binding<CountdownEvent>, now: Date, stored: CountdownEvent, brief: Bool = false) {
        _event = event
        self.now = now
        self.stored = stored
        self.brief = brief
        let repeats = event.wrappedValue.recurrence
        custom = State(initialValue: repeats.map { !Recurrence.presets.contains($0) } ?? false)
    }

    private static let presets: [(label: String, value: Recurrence)] = [
        ("Weekly", .weekly), ("Monthly", .monthly), ("Yearly", .yearly),
    ]

    var body: some View {
        let isCustom = custom.wrappedValue && event.recurrence != nil
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                // Each choice is made in an animation of its own, so the rows
                // under this one, in the window and in the sheet, move with
                // the lines that come and go here.
                Chip(label: "Never", selected: event.recurrence == nil, slide: choice) {
                    withAnimation(Motion.quick) {
                        custom.wrappedValue = false
                        choose(nil)
                    }
                }
                ForEach(Self.presets, id: \.label) { preset in
                    Chip(
                        label: preset.label, selected: !isCustom && event.recurrence == preset.value,
                        slide: choice
                    ) {
                        withAnimation(Motion.quick) {
                            custom.wrappedValue = false
                            choose(preset.value)
                        }
                    }
                }
                Chip(label: "Custom", selected: isCustom, slide: choice) {
                    withAnimation(Motion.quick) {
                        custom.wrappedValue = true
                        // Starts from the repeat it has, or from a fortnight.
                        if event.recurrence == nil { choose(Recurrence(every: 2, unit: .week)) }
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Repeat")
            if isCustom, let recurrence = event.recurrence {
                interval(recurrence)
                    .transition(.opacity.combined(with: .offset(y: -6)))
            }
            if !(brief && event.recurrence == nil) {
                Text(caption)
                    .font(Face.text(11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .animation(Motion.quick, value: event.recurrence)
        .animation(Motion.quick, value: isCustom)
    }

    /// Sets the repeat, in one write. A repeat turned on in this visit is a
    /// try-out: until a date is changed, every choice is counted from the
    /// dates the event had, so the order of the tries does not matter and
    /// Never gives a finished event its dates back.
    private func choose(_ repeats: Recurrence?, whileTyping: Bool = false) {
        var was = before.wrappedValue
        if stored.recurrence == nil, repeats != nil {
            was = stored
            before.wrappedValue = stored
        }
        var next = event
        if let was, was.start == stored.start, was.end == stored.end {
            next.start = was.start
            next.end = was.end
        } else {
            before.wrappedValue = nil
        }
        next.recurrence = repeats
        if !whileTyping { endTyping() }
        event = next
    }

    private func endTyping() {
        typed.wrappedValue = nil
        typing = false
    }

    /// "Every [ 2 ] days weeks months years": a custom repeat, spelt out.
    private func interval(_ recurrence: Recurrence) -> some View {
        // Taken as it is typed: a click on a unit or on Add Event does not
        // end the edit of a text field, and would otherwise leave it unsaved.
        let count = Binding<String>(
            get: { typed.wrappedValue ?? String(recurrence.count) },
            set: { text in
                let digits = String(text.filter { ("0"..."9").contains($0) }.prefix(3))
                guard digits != typed.wrappedValue else { return }
                typed.wrappedValue = digits
                if let number = Int(digits), number >= recurrence.least, number != recurrence.count {
                    choose(Recurrence(every: number, unit: recurrence.unit), whileTyping: true)
                }
            })
        return HStack(spacing: 6) {
            Text("Every")
                .font(Face.text(12))
                .foregroundStyle(.secondary)
                .fixedSize()
            HStack(spacing: 0) {
                nudge("minus", "Fewer", to: recurrence.count - 1, of: recurrence)
                TextField("Count", text: count)
                    .textFieldStyle(.plain)
                    .font(Face.title(12.5))
                    .monospacedDigit()
                    .multilineTextAlignment(.center)
                    .frame(width: 30)
                    .focused($typing)
                    // Return or Escape ends the edit. In the window that gives
                    // the arrow keys back to the list.
                    .onSubmit { finishTyping() }
                    .onExitCommand { finishTyping() }
                    .onChange(of: typing) { _, on in if !on { typed.wrappedValue = nil } }
                    .accessibilityLabel("Every how many")
                nudge("plus", "More", to: recurrence.count + 1, of: recurrence)
            }
            .frame(height: 28)
            .background(Color.primary.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contrastEdge(RoundedRectangle(cornerRadius: 8, style: .continuous))
            ForEach(Recurrence.Unit.allCases) { unit in
                Chip(
                    label: unit.name(for: recurrence.count),
                    selected: recurrence.unit == unit, slide: unitChoice
                ) { choose(Recurrence(every: recurrence.count, unit: unit)) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Custom repeat")
    }

    private func finishTyping() {
        endTyping()
        if !brief { model.sidebarFocusRequests += 1 }
    }

    /// A step down or up. Greyed out at either end of what the count can be.
    private func nudge(_ symbol: String, _ label: String, to count: Int, of recurrence: Recurrence) -> some View {
        let possible = (recurrence.least...Recurrence.longest).contains(count)
        return Button {
            choose(Recurrence(every: count, unit: recurrence.unit))
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .frame(width: 22, height: 28)
                .ground(Rectangle(), rest: 0)
                .contentShape(Rectangle())
        }
        .buttonStyle(Springy(scale: 0.85, disabled: 1))
        .foregroundStyle(.secondary)
        .opacity(possible ? 1 : 0.35)
        .disabled(!possible)
        .accessibilityLabel(label)
    }

    private var caption: String {
        guard event.recurrence != nil else {
            guard event.isOver(at: now) else {
                return "Counts down once. After the end date it moves to Finished."
            }
            let ended = Calendar.current.isDate(event.end, inSameDayAs: now)
                ? "today" : event.end.formatted(date: .abbreviated, time: .omitted)
            return "Ended \(ended). Choose how often it repeats to count down to the next one."
        }
        // The round after this one, which begins the day after this one ends.
        let next = stored.resolved(at: Calendar.current.dayAfter(event.end)).end
            .formatted(date: .abbreviated, time: .omitted)
        if event.isOver(at: now) { return "Starts over tomorrow and counts down to \(next)." }
        let end = event.end.formatted(date: .abbreviated, time: .omitted)
        return "After \(end) it starts over and counts down to \(next)."
    }
}

/// A date shown in words. Clicking it opens a month calendar.
struct DateButton: View {
    let label: String
    @Binding var date: Date
    /// Days before this one cannot be chosen.
    let earliest: Date?
    /// The event's colour, for the chosen day, and the type colour that reads on it.
    let tint: Color
    let onTint: Color
    // Written without the @State attribute: its macro needs full Xcode to compile.
    private let open: State<Bool>

    init(
        label: String, date: Binding<Date>, earliest: Date?, event: CountdownEvent,
        startsOpen: Bool = false
    ) {
        self.label = label
        _date = date
        self.earliest = earliest
        tint = event.surface
        onTint = event.onSurface
        open = State(initialValue: startsOpen)
    }

    var body: some View {
        Button {
            open.wrappedValue = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "calendar")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(date.formatted(date: .abbreviated, time: .omitted))
                    .font(Face.title(12.5))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                    // The parts of the date that changed roll over.
                    // A later date rolls up, an earlier one down.
                    .contentTransition(.numericText(value: date.timeIntervalSinceReferenceDate))
                    .animation(Motion.quick, value: date)
            }
            .padding(.horizontal, 10)
            .frame(height: 28)
            .ground(RoundedRectangle(cornerRadius: 8, style: .continuous), rest: open.wrappedValue ? 0.13 : 0.06)
            .contrastEdge(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(Springy())
        .help("Change the \(label.lowercased())")
        .accessibilityLabel(label)
        .accessibilityValue(date.formatted(date: .long, time: .omitted))
        .popover(isPresented: open.projectedValue, arrowEdge: .bottom) {
            MonthCalendar(date: $date, earliest: earliest, tint: tint, onTint: onTint) {
                open.wrappedValue = false
            }
        }
    }
}

/// The five card styles as small drawings in the event's colour.
struct StylePicker: View {
    @Binding var event: CountdownEvent
    let now: Date
    /// The frame round the chosen style, which slides from one to the next.
    @Namespace private var frame

    var body: some View {
        let ring = RoundedRectangle(cornerRadius: 12, style: .continuous)
        HStack(spacing: 8) {
            ForEach(CardStyle.allCases) { style in
                let selected = event.style == style
                Button {
                    event.style = style
                } label: {
                    Hovering { hovered in
                        VStack(spacing: 6) {
                            StyleGlyph(event: event, style: style, now: now)
                                .frame(width: 86, height: 52)
                                .background(event.surface)
                                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                .hairline(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                .padding(3)
                                .overlay {
                                    if selected {
                                        ring.strokeBorder(Color.primary, lineWidth: 2)
                                            .matchedGeometryEffect(id: "chosen", in: frame)
                                    }
                                }
                                .overlay(
                                    ring.strokeBorder(Color.primary.opacity(hovered && !selected ? 0.22 : 0), lineWidth: 2)
                                        .animation(Motion.hover, value: hovered))
                            Text(style.label)
                                .font(selected ? Face.title(11.5) : Face.text(11.5))
                                .foregroundStyle(selected ? Color.primary : Color.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                }
                .buttonStyle(Springy(scale: 0.97))
                .accessibilityLabel("\(style.label) style")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .animation(Motion.quick, value: event.style)
        // A new colour washes over the card, its tile and these together.
        .animation(Motion.settle, value: event.colorHex)
    }
}

/// A miniature of what each style draws, at the event's real progress.
struct StyleGlyph: View {
    let event: CountdownEvent
    let style: CardStyle
    let now: Date

    var body: some View {
        let progress = event.progress(at: now)
        let value = event.headline(at: now).value
        ZStack {
            switch style {
            case .bar:
                SlatRow(count: 16, progress: progress)
                    .frame(height: 22)
                    .padding(.horizontal, 10)
            case .dots:
                DotGrid(columns: 9, rows: 3, progress: progress, side: 6)
            case .gradient:
                GeometryReader { geo in
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        event.remainderTint
                            .frame(width: geo.size.width * (1 - progress))
                    }
                }
                Text(value)
                    .font(Face.numeral(30))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.bottom, value.hasDescender ? 0 : -6)
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
            case .ring:
                ZStack {
                    Circle().stroke(lineWidth: 6).opacity(0.28)
                    Circle()
                        .trim(from: 0, to: max(0.001, progress))
                        .stroke(style: StrokeStyle(lineWidth: 6, lineCap: .butt))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 28, height: 28)
            case .number:
                Text(value)
                    .font(Face.numeral(value.hasDescender ? 32 : 40))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.bottom, value.hasDescender ? 0 : -8)
                    .padding(.horizontal, 8)
            }
        }
        .foregroundStyle(event.onSurface)
        .accessibilityHidden(true)
    }
}

/// Preset colours as dots, a well for any other colour, and the colour's name.
struct SwatchPicker: View {
    @Binding var colorHex: String

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Stock.all, id: \.hex) { stock in
                let selected = colorHex.uppercased() == stock.hex
                Button {
                    colorHex = stock.hex
                } label: {
                    Hovering { hovered in
                        Circle()
                            .fill(Color(hex: stock.hex))
                            .frame(width: 22, height: 22)
                            .hairline(Circle())
                            .overlay {
                                if selected {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 10, weight: .heavy))
                                        .foregroundStyle(Self.isLight(stock.hex) ? Stock.ink : .white)
                                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                                }
                            }
                            // Grows a little under the pointer, like a paint chip picked up.
                            .animation(Motion.hover) { $0.scaleEffect(hovered && !Motion.still ? 1.14 : 1) }
                            .contentShape(Circle())
                    }
                }
                .buttonStyle(Springy(scale: 0.88))
                .help(stock.name)
                .accessibilityLabel(stock.name)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            ColorPicker("Custom colour", selection: custom, supportsOpacity: false)
                .labelsHidden()
                .help("Any other colour")
                .padding(.leading, 6)
            Text(name)
                .font(Face.text(12))
                .foregroundStyle(.secondary)
                .padding(.leading, 6)
        }
        .animation(Motion.quick, value: name)
    }

    private var name: String {
        Stock.all.first { $0.hex == colorHex.uppercased() }?.name ?? "Custom"
    }

    private static func isLight(_ hex: String) -> Bool {
        var probe = CountdownEvent()
        probe.colorHex = hex
        return probe.surfaceIsLight
    }

    private var custom: Binding<Color> {
        Binding(
            get: { Color(hex: colorHex) },
            set: { newValue in
                guard let rgb = NSColor(newValue).usingColorSpace(.sRGB) else { return }
                colorHex = String(
                    format: "#%02X%02X%02X",
                    Int((rgb.redComponent * 255).rounded()),
                    Int((rgb.greenComponent * 255).rounded()),
                    Int((rgb.blueComponent * 255).rounded()))
            })
    }
}

/// Every icon on show at once; the chosen one wears the event's colour.
struct IconPicker: View {
    @Binding var event: CountdownEvent

    static let symbols: [(symbol: String, name: String)] = [
        ("flag.checkered", "Finish flag"), ("sparkles", "Sparkles"),
        ("graduationcap.fill", "Graduation"), ("airplane", "Plane"), ("gift.fill", "Gift"),
        ("birthday.cake.fill", "Cake"), ("heart.fill", "Heart"), ("briefcase.fill", "Work"),
        ("calendar", "Calendar"), ("book.fill", "Book"), ("figure.run", "Run"),
        ("house.fill", "Home"), ("star.fill", "Star"), ("trophy.fill", "Trophy"),
        ("hammer.fill", "Build"), ("shippingbox.fill", "Delivery"), ("sun.max.fill", "Sun"),
        ("snowflake", "Snow"), ("leaf.fill", "Leaf"), ("music.note", "Music"),
        ("gamecontroller.fill", "Game"), ("cart.fill", "Shopping"),
        ("banknote.fill", "Money"), ("hourglass", "Hourglass"),
    ]

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(36), spacing: 5), count: 12), spacing: 5) {
            ForEach(Self.symbols, id: \.symbol) { item in
                let selected = event.symbol == item.symbol
                Button {
                    event.symbol = item.symbol
                } label: {
                    Image(systemName: item.symbol)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(selected ? event.onSurface : Color.primary.opacity(0.75))
                        .frame(width: 36, height: 30)
                        .background { if selected { event.surface } }
                        .ground(Rectangle(), rest: 0.05)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(Color.primary.opacity(selected ? 0.35 : 0), lineWidth: 1))
                        .contrastEdge(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(Springy(scale: 0.9))
                .help(item.name)
                .accessibilityLabel(item.name)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .fixedSize()
        .animation(Motion.quick, value: event.symbol)
        .animation(Motion.settle, value: event.colorHex)
    }
}

// MARK: New event

/// Three questions, what, when and how often, with the widget drawn live above them.
/// Nothing is saved until "Add Event".
struct NewEventSheet: View {
    @EnvironmentObject private var model: AppModel
    @Binding var event: CountdownEvent
    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            CardTile(event: preview, now: model.now, wide: true)

            VStack(alignment: .leading, spacing: 6) {
                Text("What are you counting down to?")
                    .font(Face.title(13))
                TextField("Name", text: $event.title, prompt: Text("Trip, launch, birthday…"))
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.large)
                    .focused($nameFocused)
                    .onSubmit { model.commitDraft() }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("When is it?")
                    .font(Face.title(13))
                HStack(spacing: 6) {
                    DateButton(
                        label: "End date", date: $event.end, earliest: DateFields.dayAfter(event.start),
                        event: event, startsOpen: Snapshot.opensCalendar)
                    Spacer(minLength: 8)
                    quick("1 week", DateComponents(day: 7))
                    quick("1 month", DateComponents(month: 1))
                    quick("3 months", DateComponents(month: 3))
                }
                .animation(Motion.quick, value: event.end)
                Text("The countdown starts now. You can change the start, style and colour afterwards.")
                    .font(Face.text(11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Does it repeat?")
                    .font(Face.title(13))
                RepeatField(event: $event, now: model.now, stored: event, brief: true)
            }

            if let slot = model.draftSlotOffer {
                Toggle(isOn: Binding(
                    get: { event.slot != nil }, set: { event.slot = $0 ? slot : nil })
                ) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Give it a desktop widget")
                            .font(Face.title(13))
                        Text(event.slot == nil
                            ? "No widget for now. You can set one up later."
                            : model.placedSlots.contains(slot)
                                ? "Your Slot \(slot) widget is empty and will show it straight away."
                                : "It will show in the widget named Slot \(slot). You get the steps to place it next.")
                            .font(Face.text(11.5))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.leading, 4)
                }
                .toggleStyle(.checkbox)
            } else {
                Text("All four slot widgets are in use. You can swap this event into one after adding it.")
                    .font(Face.text(11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Spacer()
                Button("Cancel") { model.draft = nil }
                    .keyboardShortcut(.cancelAction)
                Button("Add Event") { model.commitDraft() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(event.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .controlSize(.large)
            .padding(.top, 2)
        }
        .padding(24)
        .frame(width: 392)
        .onAppear { nameFocused = true }
    }

    /// The draft as drawn in the preview, with a stand-in name while it has none.
    private var preview: CountdownEvent {
        var copy = event
        if copy.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { copy.title = "Your countdown" }
        return copy
    }

    /// A shortcut date. The one matching the chosen date is drawn selected.
    private func quick(_ label: String, _ step: DateComponents) -> some View {
        let calendar = Calendar.current
        let target = calendar.date(byAdding: step, to: calendar.startOfDay(for: event.start)) ?? event.end
        let selected = Calendar.current.isDate(target, inSameDayAs: event.end)
        return Chip(label: label, selected: selected) { event.end = target }
    }
}
