import AppKit
import SwiftUI

// The window is two columns under a hidden title bar: a quiet sidebar of
// events, and a studio for the selected one. The studio leads with the real
// small and medium widgets, so what you edit is what lands on the desktop.

struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.undoManager) private var undoManager
    @AppStorage("sidebarWidth") private var sidebarWidth = Double(Sidebar.usualWidth)

    var body: some View {
        GeometryReader { window in
        HStack(spacing: 0) {
            if !model.sidebarHidden {
                Sidebar(width: Sidebar.width(sidebarWidth, inWindow: window.size.width)) { sidebarWidth = $0 }
                    .transition(.move(edge: .leading))
            }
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
        }
        .ignoresSafeArea(.container, edges: .top)
        .background(WindowChrome())
        .onAppear {
            model.undoManager = undoManager
            model.windowAppeared()
        }
        .onChange(of: undoManager) { _, manager in model.undoManager = manager }
        .onDisappear { model.windowClosed() }
        // A click on a widget.
        .onOpenURL { model.open($0) }
        .alert(
            problemTitle,
            isPresented: Binding(get: { model.problem != nil }, set: { if !$0 { model.problem = nil } }),
            presenting: model.problem
        ) { problem in
            if case .unreadable(let copy?) = problem {
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([copy]) }
            }
            Button("OK", role: .cancel) {}
        } message: { problem in
            Text(problemMessage(problem))
        }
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
            Text("This removes it from Dayslats and from any widget showing it. Edit > Undo brings it back.")
        }
    }

    private var problemTitle: String {
        if case .notSaved = model.problem { return "Your changes could not be saved" }
        return "Dayslats could not read your events"
    }

    private func problemMessage(_ problem: AppModel.StoreProblem) -> String {
        switch problem {
        case .unreadable(let copy?):
            return "The events file is damaged or was written by a newer Dayslats, so the list starts empty. "
                + "Nothing was thrown away: the file was kept as “\(copy.lastPathComponent)”."
        case .unreadable(nil):
            return "The events file is damaged or was written by a newer Dayslats, so the list starts empty. "
                + "It could not be copied, so nothing will be saved until you quit: the file stays as it is."
        case .notSaved(let reason):
            return "\(reason) They are still here in the window, and Dayslats will try again with the next change."
        }
    }
}

extension Color {
    /// Grey for small type that has something to say: dates, hints, labels.
    /// The system's secondary grey comes to about 3:1 on white at these sizes;
    /// this is nearer 6:1 and still steps back from the black.
    static let quiet = Color.primary.opacity(0.6)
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

    func body(content: Content) -> some View {
        content.overlay(shape.strokeBorder(Color.primary.opacity(0.18), lineWidth: 1))
    }
}

extension View {
    fileprivate func hairline<S: InsettableShape>(_ shape: S) -> some View {
        modifier(Hairline(shape: shape))
    }
}

struct EmptyState: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 4) {
                ForEach(0..<9, id: \.self) { index in
                    Rectangle()
                        .frame(width: 7, height: 44)
                        .opacity(index < 6 ? 0.8 : 0.2)
                }
            }
            .padding(.bottom, 10)
            .accessibilityHidden(true)
            Text("What are you looking forward to?")
                .font(Face.title(20))
            Text("Add a launch, a trip or a birthday and count the days.")
                .font(Face.text(13))
                .foregroundStyle(Color.quiet)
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
    @Environment(\.controlActiveState) private var windowState
    let width: CGFloat
    /// Called with the width asked for while the edge is dragged.
    let resize: (Double) -> Void

    static let usualWidth: CGFloat = 236
    private static let widths: ClosedRange<CGFloat> = 200...340

    /// The width to draw at: the one asked for, as far as the window has room
    /// for it beside the studio.
    static func width(_ asked: Double, inWindow total: CGFloat) -> CGFloat {
        let room = max(widths.lowerBound, min(widths.upperBound, total - Studio.width - 64))
        return min(room, max(widths.lowerBound, CGFloat(asked)))
    }

    /// True while the arrow keys go to the list: it has the focus and the
    /// window is the one in front.
    private var holdsKeys: Bool { (focused && windowState == .key) || Snapshot.showsFocus }

    var body: some View {
        let upcoming = model.sortedEvents.filter { !$0.isFinished(at: model.now) }
        let finished = model.sortedEvents.filter { $0.isFinished(at: model.now) }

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
                    .background(Color.primary.opacity(0.07))
                    .clipShape(Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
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
                            .foregroundStyle(Color.quiet)
                            .padding(.leading, 8)
                            .padding(.top, 16)
                            .padding(.bottom, 4)
                        rows(finished)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 12)
            }
            // Arrow keys can move the selection past the visible rows.
            .onChange(of: model.selection) { _, id in
                if let id { proxy.scrollTo(id) }
            }
            // A new end date can move the selected row somewhere else in the list.
            .onChange(of: model.sortedEvents.map(\.id)) { _, _ in
                if let id = model.selection { proxy.scrollTo(id) }
            }
            }
        }
        .frame(width: width)
        .background(Color(nsColor: .windowBackgroundColor))
        .overlay(alignment: .trailing) {
            Rectangle().fill(Color(nsColor: .separatorColor)).frame(width: 1)
        }
        // The edge can be dragged, as a sidebar's can. The strip that takes
        // the drag is wider than the line it sits on.
        .overlay(alignment: .trailing) {
            Color.clear
                .frame(width: 9)
                .contentShape(Rectangle())
                .offset(x: 4)
                .onHover { inside in
                    if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
                }
                .gesture(
                    DragGesture(minimumDistance: 1, coordinateSpace: .global)
                        .onChanged { drag in
                            resize(Double(min(Self.widths.upperBound, max(Self.widths.lowerBound, drag.location.x))))
                        })
                .accessibilityHidden(true)
        }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(.upArrow) { model.moveSelection(by: -1); return .handled }
        .onKeyPress(.downArrow) { model.moveSelection(by: 1); return .handled }
        // Return renames, as in Finder.
        .onKeyPress(.return) {
            guard model.selection != nil else { return .ignored }
            model.renameRequests += 1
            return .handled
        }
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
                    holdsKeys: holdsKeys)
            }
            .buttonStyle(.plain)
            .contextMenu {
                Button("Rename") {
                    model.select(event.id)
                    model.renameRequests += 1
                }
                Button("Duplicate") { model.duplicate(event.id) }
                Divider()
                Button("Delete Event…", role: .destructive) { model.requestDelete(event.id) }
            }
            .id(event.id)
            // A long name is cut short in the row.
            .help(event.displayTitle)
            // One sentence in place of the icon's name, "3" and "d".
            .accessibilityLabel(spoken(event))
            .accessibilityAddTraits(model.selection == event.id ? .isSelected : [])
        }
    }

    private func spoken(_ event: CountdownEvent) -> String {
        var text = "\(event.spoken(at: model.now)), ends \(event.end.formatted(date: .long, time: .omitted))"
        if let slot = event.slot { text += ", in the Slot \(slot) widget" }
        return text
    }
}

/// A sidebar entry: the event's colour and icon as a tile, its name and end
/// date, and the days left in the numeral face.
struct SidebarRow: View {
    let event: CountdownEvent
    let now: Date
    let selected: Bool
    /// True while the arrow keys go to the list. The selected row then wears
    /// the accent colour, so it shows where a key press will land.
    var holdsKeys = false

    var body: some View {
        let h = event.headline(at: now)
        let finished = event.isFinished(at: now)
        HStack(spacing: 10) {
            Image(systemName: event.symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(event.onSurface)
                .frame(width: 30, height: 30)
                .background(event.surface)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .hairline(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .opacity(finished ? 0.55 : 1)
                // The slot, on the tile's corner where it takes no room from
                // the line of type. Written out after the date, "Slot 4" was
                // the first thing to be cut off.
                .overlay(alignment: .bottomTrailing) {
                    if let slot = event.slot {
                        Text("\(slot)")
                            .font(Face.title(9))
                            .foregroundStyle(Color(nsColor: .windowBackgroundColor))
                            .frame(width: 14, height: 14)
                            .background(Color.primary.opacity(0.82), in: Circle())
                            .overlay(Circle().strokeBorder(Color(nsColor: .windowBackgroundColor), lineWidth: 1.5))
                            .offset(x: 5, y: 5)
                            .help("Shows in the Slot \(slot) widget")
                    }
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
                    Text(event.end.formatted(date: .abbreviated, time: .omitted))
                        .font(Face.text(10.5))
                        .lineLimit(1)
                }
                .foregroundStyle(Color.quiet)
            }
            Spacer(minLength: 6)
            if Int(h.value) == nil {
                // The end day itself: "Done", or "Today" for a repeating event.
                Text(h.value)
                    .font(Face.title(12))
            } else if finished {
                Text("\(h.value)d ago")
                    .font(Face.text(11))
                    .foregroundStyle(Color.quiet)
            } else {
                HStack(alignment: .center, spacing: 2) {
                    Text(h.value)
                        .font(Face.numeral(25))
                        .padding(.bottom, -6)
                        .contentTransition(.numericText())
                    Text(h.unit.hasPrefix("hour") ? "h" : "d")
                        .font(Face.text(11))
                        .foregroundStyle(Color.quiet)
                        .padding(.top, 5)
                }
            }
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, minHeight: 46, maxHeight: 46)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(
                    !selected ? Color.clear
                        : holdsKeys ? Color.accentColor.opacity(0.24) : Color.primary.opacity(0.09)))
        .contentShape(Rectangle())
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
    /// The name as it was when the edit began, for Escape to put back.
    private let nameBefore = State<String?>(initialValue: nil)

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
                .foregroundStyle(event.onSurface)
                .frame(width: 38, height: 38)
                .background(event.surface)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .hairline(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)
            // The prompt is what an event with no name is called everywhere else.
            TextField("Event name", text: $event.title, prompt: Text("Untitled"))
                .textFieldStyle(.plain)
                .font(Face.title(24))
                .focused($nameFocused)
                .padding(.horizontal, 8)
                .frame(height: 38)
                // A field shows up under the pointer, so the name reads as editable.
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(nameFocused ? 0.06 : nameHovered.wrappedValue ? 0.045 : 0)))
                .padding(.leading, -8)
                .onHover { nameHovered.wrappedValue = $0 }
                // Return ends the edit and gives the arrow keys back to the
                // list. Escape does too, and puts the old name back.
                .onSubmit { model.sidebarFocusRequests += 1 }
                .onExitCommand {
                    if let before = nameBefore.wrappedValue, before != event.title { event.title = before }
                    model.sidebarFocusRequests += 1
                }
                .onChange(of: nameFocused) { _, editing in
                    nameBefore.wrappedValue = editing ? event.title : nil
                }
                // Event > Rename, Return in the list, Rename in a row's menu.
                .onChange(of: model.renameRequests) { _, _ in nameFocused = true }
                .help("Click to rename")
                .accessibilityLabel("Event name")
            Button {
                model.requestDelete(event.id)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.quiet)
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
                .foregroundStyle(Color.quiet)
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

    var body: some View {
        let glass = Self.desktopIsGlass
        let shape = RoundedRectangle(cornerRadius: glass ? 27 : 22, style: .continuous)
        EventCard(event: event, now: now, wide: wide)
            .padding(16)
            .frame(width: wide ? 344 : 164, height: 164)
            .background(EventSurface(event: event, now: now))
            .overlay { if glass { Self.sheen } }
            .clipShape(shape)
            .hairline(shape)
            .overlay { if glass { shape.strokeBorder(Self.rim, lineWidth: 1.5).blendMode(.plusLighter) } }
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
        .animation(.snappy(duration: 0.25), value: event.slot)
        .animation(.snappy(duration: 0.25), value: model.placedSlots)
    }

    private func preview(wide: Bool, caption: String) -> some View {
        VStack(spacing: 7) {
            CardTile(event: event, now: model.now, wide: wide)
            Text(caption)
                .font(Face.text(11))
                .foregroundStyle(Color.quiet)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(caption) preview: \(event.spoken(at: model.now))")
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
                .foregroundStyle(Color.quiet)
                .frame(width: 30)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(finished ? "This countdown has finished" : "Put this countdown on your desktop")
                    .font(Face.title(13))
                Text(unpinnedHint)
                    .font(Face.text(11.5))
                    .foregroundStyle(Color.quiet)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if let free = model.firstFreeSlot {
                // Not the thing to do next for a countdown that is over.
                Group {
                    if finished {
                        Button("Set Up Widget") { model.assign(slot: free, to: event.id) }
                            .buttonStyle(.bordered)
                    } else {
                        Button("Set Up Widget") { model.assign(slot: free, to: event.id) }
                            .buttonStyle(.borderedProminent)
                    }
                }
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
    private var finished: Bool { event.isFinished(at: model.now) }

    private var unpinnedHint: LocalizedStringKey {
        if finished {
            return "A widget would count the days since it ended. The four slots are better kept for what is still to come."
        }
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
                    .foregroundStyle(placed ? Color.green : Color.quiet)
                    .accessibilityHidden(true)
                Text(placed
                    ? "Showing in your “Slot \(slot)” widget"
                    : "Add the “Slot \(slot)” widget to your desktop")
                    .font(Face.title(13))
                if placed {
                    // The widget may sit in Notification Centre, or a second copy may be wanted.
                    // "How to add it" read oddly next to "Showing".
                    Button(stepsReopened.wrappedValue ? "Hide steps" : "Show steps") {
                        stepsReopened.wrappedValue.toggle()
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
                // Not "Remove": next to the bin that read as removing the
                // event, and the widget itself stays where it is.
                DockButton(label: "Unassign", quiet: true) {
                    stepsReopened.wrappedValue = false
                    model.assign(slot: nil, to: event.id)
                }
                .help("Take this event off its widget. The widget stays on the desktop, empty.")
                .accessibilityLabel("Unassign from widget")
            }
            // The buttons are taller than the line of type they sit on.
            .padding(.vertical, -3)

            if finished {
                Text("This countdown has finished and still holds Slot \(slot). Unassign it to free the widget for another.")
                    .font(Face.text(11.5))
                    .foregroundStyle(Color.quiet)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !placed || stepsReopened.wrappedValue {
                HStack(alignment: .top, spacing: 14) {
                    step(1, "Right-click the desktop and choose **Edit Widgets**.")
                    step(2, "Search for **Dayslats** in the widget gallery.")
                    step(3, "Drag the **Slot \(slot)** widget onto the desktop.")
                }
            }
        }
    }

    private func step(_ number: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("\(number)")
                .font(Face.numeral(30))
                .padding(.bottom, -8)
                .accessibilityLabel("Step \(number)")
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
    @EnvironmentObject private var model: AppModel
    @Binding var event: CountdownEvent

    var body: some View {
        HStack(spacing: 8) {
            DateButton(label: "Start date", date: start, earliest: nil, event: event)
            Image(systemName: "arrow.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.quiet)
                .accessibilityHidden(true)
            DateButton(
                label: "End date", date: $event.end, earliest: Self.dayAfter(event.start), event: event,
                startsOpen: Snapshot.opensCalendar && !Snapshot.opensNew)
            Text(span)
                .font(Face.text(12))
                .foregroundStyle(Color.quiet)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .padding(.leading, 8)
        }
    }

    /// The length of the wait, and for an event that has not begun, how long
    /// until it does: its card reads 0% until then, which wants a reason.
    private var span: String {
        guard let wait = event.daysUntilStart(at: model.now) else {
            return event.spanDays == 1 ? "1 day in total" : "\(event.spanDays) days in total"
        }
        return "Starts \(wait == 1 ? "tomorrow" : "in \(wait) days") · \(event.spanDays) in total"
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
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(selected ? Face.title(12) : Face.text(12))
                .foregroundStyle(selected ? Color(nsColor: .windowBackgroundColor) : Color.primary)
                .padding(.horizontal, 9)
                .frame(height: 28)
                .background(selected ? Color.primary : Color.primary.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
                Chip(label: "Never", selected: event.recurrence == nil) {
                    custom.wrappedValue = false
                    choose(nil)
                }
                ForEach(Self.presets, id: \.label) { preset in
                    Chip(label: preset.label, selected: !isCustom && event.recurrence == preset.value) {
                        custom.wrappedValue = false
                        choose(preset.value)
                    }
                }
                Chip(label: "Custom", selected: isCustom) {
                    custom.wrappedValue = true
                    // Starts from the repeat it has, or from a fortnight.
                    if event.recurrence == nil { choose(Recurrence(every: 2, unit: .week)) }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Repeat")
            if isCustom, let recurrence = event.recurrence {
                interval(recurrence)
            }
            if !(brief && event.recurrence == nil) {
                Text(caption)
                    .font(Face.text(11.5))
                    .foregroundStyle(Color.quiet)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .animation(.snappy(duration: 0.2), value: event.recurrence)
        .animation(.snappy(duration: 0.2), value: isCustom)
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
                if let number = Int(digits), number >= 1, number != recurrence.count {
                    choose(Recurrence(every: number, unit: recurrence.unit), whileTyping: true)
                }
            })
        return HStack(spacing: 6) {
            Text("Every")
                .font(Face.text(12))
                .foregroundStyle(Color.quiet)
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
            ForEach(Recurrence.Unit.allCases) { unit in
                Chip(
                    label: recurrence.count == 1 ? unit.rawValue : "\(unit.rawValue)s",
                    selected: recurrence.unit == unit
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
        let possible = (1...Recurrence.longest).contains(count)
        return Button {
            choose(Recurrence(every: count, unit: recurrence.unit))
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .frame(width: 22, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.quiet)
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
                    .foregroundStyle(Color.quiet)
                Text(date.formatted(date: .abbreviated, time: .omitted))
                    .font(Face.title(12.5))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(Color.primary.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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

    var body: some View {
        HStack(spacing: 8) {
            ForEach(CardStyle.allCases) { style in
                let selected = event.style == style
                Button {
                    event.style = style
                } label: {
                    VStack(spacing: 6) {
                        StyleGlyph(event: event, style: style, now: now)
                            .frame(width: 86, height: 52)
                            .background(event.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .hairline(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .padding(3)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(Color.primary, lineWidth: selected ? 2 : 0))
                        Text(style.label)
                            .font(selected ? Face.title(11.5) : Face.text(11.5))
                            .foregroundStyle(selected ? Color.primary : Color.quiet)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(style.label) style")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .arrowChoice(
            count: CardStyle.allCases.count, index: CardStyle.allCases.firstIndex(of: event.style)
        ) { event.style = CardStyle.allCases[$0] }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Style")
        .animation(.snappy(duration: 0.2), value: event.style)
    }
}

/// Makes a row or grid of choices one stop for the Tab key. The arrow keys
/// then move the choice, as they do in a system segmented control, and a ring
/// shows that they will.
private struct ArrowChoice: ViewModifier {
    let count: Int
    /// How many to a row, for up and down. Nil for a single row.
    let columns: Int?
    let index: Int?
    let choose: (Int) -> Void
    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        content
            .padding(5)
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(Color.accentColor.opacity(focused ? 0.85 : 0), lineWidth: 2.5))
            .padding(-5)
            .focusable()
            .focusEffectDisabled()
            .focused($focused)
            .onKeyPress(.leftArrow) { step(-1) }
            .onKeyPress(.rightArrow) { step(1) }
            .onKeyPress(.upArrow) { step(-(columns ?? 1)) }
            .onKeyPress(.downArrow) { step(columns ?? 1) }
    }

    private func step(_ by: Int) -> KeyPress.Result {
        // From no choice at all, a custom colour say, the first arrow takes the first.
        let next = index.map { $0 + by } ?? 0
        if (0..<count).contains(next) { choose(next) }
        return .handled
    }
}

extension View {
    fileprivate func arrowChoice(
        count: Int, columns: Int? = nil, index: Int?, choose: @escaping (Int) -> Void
    ) -> some View {
        modifier(ArrowChoice(count: count, columns: columns, index: index, choose: choose))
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
                let count = 16
                let filled = Int((progress * Double(count)).rounded(.down))
                HStack(spacing: 2) {
                    ForEach(0..<count, id: \.self) { index in
                        Rectangle().opacity(index < filled ? 1 : 0.28)
                    }
                }
                .frame(height: 22)
                .padding(.horizontal, 10)
            case .dots:
                let columns = 9, rows = 3
                let filled = Int((progress * Double(columns * rows)).rounded())
                VStack(spacing: 2) {
                    ForEach(0..<rows, id: \.self) { row in
                        HStack(spacing: 2) {
                            ForEach(0..<columns, id: \.self) { column in
                                Rectangle()
                                    .opacity(row * columns + column < filled ? 1 : 0.28)
                                    .frame(width: 6, height: 6)
                            }
                        }
                    }
                }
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
            HStack(spacing: 6) {
            ForEach(Stock.all, id: \.hex) { stock in
                let selected = colorHex.uppercased() == stock.hex
                Button {
                    colorHex = stock.hex
                } label: {
                    Circle()
                        .fill(Color(hex: stock.hex))
                        .frame(width: 22, height: 22)
                        .hairline(Circle())
                        .overlay {
                            if selected {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 10, weight: .heavy))
                                    .foregroundStyle(Self.isLight(stock.hex) ? Stock.ink : .white)
                            }
                        }
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(stock.name)
                .accessibilityLabel(stock.name)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            }
            .arrowChoice(
                count: Stock.all.count, index: Stock.all.firstIndex { $0.hex == colorHex.uppercased() }
            ) { colorHex = Stock.all[$0].hex }
            ColorPicker("Custom colour", selection: custom, supportsOpacity: false)
                .labelsHidden()
                .help("Any other colour")
                .padding(.leading, 6)
            Text(name)
                .font(Face.text(12))
                .foregroundStyle(Color.quiet)
                .padding(.leading, 6)
        }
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
                        .background(selected ? event.surface : Color.primary.opacity(0.05))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(Color.primary.opacity(selected ? 0.35 : 0), lineWidth: 1))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(item.name)
                .accessibilityLabel(item.name)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .fixedSize()
        .arrowChoice(
            count: Self.symbols.count, columns: 12,
            index: Self.symbols.firstIndex { $0.symbol == event.symbol }
        ) { event.symbol = Self.symbols[$0].symbol }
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
                Text("The countdown starts now. You can change the start, style and colour afterwards.")
                    .font(Face.text(11.5))
                    .foregroundStyle(Color.quiet)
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
                            .foregroundStyle(Color.quiet)
                    }
                    .padding(.leading, 4)
                }
                .toggleStyle(.checkbox)
            } else {
                Text("All four slot widgets are in use. You can swap this event into one after adding it.")
                    .font(Face.text(11.5))
                    .foregroundStyle(Color.quiet)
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
