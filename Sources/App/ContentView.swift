import AppKit
import SwiftUI

// The window is two columns under a hidden title bar: a quiet sidebar of
// events, and a studio for the selected one. The studio leads with the real
// small and medium widgets, so what you edit is what lands on the desktop.

struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.undoManager) private var undoManager
    @AppStorage("sidebarWidth") private var sidebarWidth = Double(Sidebar.usualWidth)
    @Environment(\.layoutDirection) private var direction
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        GeometryReader { window in
        HStack(spacing: 0) {
            if !model.sidebarHidden {
                Sidebar(width: Sidebar.width(sidebarWidth, inWindow: window.size.width)) { edge in
                    // Demo and alternate-file runs leave the real preferences alone.
                    guard !Snapshot.isolatesPreferences else { return }
                    // The sidebar is on the right where the language reads right to left.
                    sidebarWidth = Sidebar.clamped(direction == .rightToLeft ? window.size.width - edge : edge)
                }
                    .transition(.move(edge: .leading))
            }
            Group {
                if model.showsTimeAhead, !model.events.isEmpty {
                    TimeAheadView()
                } else if let id = model.selection, let binding = model.binding(for: id) {
                    Studio(event: binding)
                        .id(id)
                } else {
                    EmptyState()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .textBackgroundColor))
            // Quiet problem banners along the foot of the window.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    if let notice = model.notice { NoticeBanner(notice: notice) }
                    if let trouble = model.notSaving { SavingWarning(trouble: trouble) }
                }
            }
        }
        }
        .ignoresSafeArea(.container, edges: .top)
        .background(WindowChrome())
        .onAppear {
            model.use(undoManager)
            model.windowAppeared()
            if Snapshot.opensSettings { openSettings() }
            if Snapshot.asksToClear { model.requestClearFinished() }
            if Snapshot.opensAbout { About.show() }
        }
        .onChange(of: undoManager) { _, manager in model.use(manager) }
        .onDisappear { model.windowClosed() }
        .alert(
            problemTitle,
            isPresented: Binding(get: { model.problem != nil }, set: { if !$0 { model.problem = nil } }),
            presenting: model.problem
        ) { problem in
            // The file is in a folder of the Library, which Finder does not
            // show: a path alone would be no help in getting to it.
            if case .unreadable(let copy) = problem {
                Button("Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([copy ?? EventStore.fileURL])
                }
                // The way back is a few steps in Finder: too long for an alert.
                if copy != nil {
                    Button("How to Restore Them") { NSWorkspace.shared.open(EventCommands.restoreHelp) }
                }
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
        .sheet(item: $model.restarting) { event in
            StartOverSheet(event: event)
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
        .confirmationDialog(
            Counted.text(
                "clear.title", model.pendingClearCount,
                one: "Clear %lld finished countdown?", other: "Clear %lld finished countdowns?"),
            isPresented: $model.pendingClear
        ) {
            Button("Clear Finished", role: .destructive) { model.clearFinished() }
        } message: {
            Text("This deletes every countdown in Finished, and takes them off any widget. Edit > Undo brings them back.")
        }
        // Last, so the sheet and the popovers hear of it too.
        .environment(\.strongEdges, contrast == .increased || Snapshot.contrast)
    }

    private var problemTitle: String {
        if case .notSaved = model.problem { return String(localized: "Your changes could not be saved") }
        return String(localized: "Dayslats could not read your events")
    }

    private func problemMessage(_ problem: AppModel.StoreProblem) -> String {
        switch problem {
        case .unreadable(.some):
            return String(localized: "The events file is damaged or was written by a newer Dayslats, so the list starts empty.\n\nNothing was thrown away: a copy was kept next to it. Show in Finder takes you there.")
        case .unreadable(nil):
            return String(localized: "The events file is damaged or was written by a newer Dayslats, so the list starts empty. It could not be copied either, so the file is left as it is and nothing you change now will be saved.")
        case .notSaved(let reason):
            return String(localized: "\(reason) Your changes are still here in the window, and Dayslats will try again when you next change something or leave the app.")
        }
    }
}

/// A quiet, dismissible strip along the foot of the window for problems with an
/// outside edit, a skipped entry in `events.json`, or a bad `dayslats://add` link.
struct NoticeBanner: View {
    @EnvironmentObject private var model: AppModel
    let notice: AppModel.Notice

    var body: some View {
        ProblemStrip(title: title, detail: detail) {
            if showsFile {
                DockButton(label: String(localized: "Show in Finder")) {
                    NSWorkspace.shared.activateFileViewerSelecting([EventStore.fileURL])
                }
            }
            DockButton(label: String(localized: "Dismiss")) {
                model.notice = nil
            }
        }
    }

    private var showsFile: Bool {
        switch notice {
        case .skippedEvents, .unreadableUpdate: return true
        case .invalidLink: return false
        }
    }

    private var title: String {
        switch notice {
        case .skippedEvents(let count):
            return Counted.text(
                "notice.skipped.title", count,
                one: "%lld event could not be read",
                other: "%lld events could not be read")
        case .invalidLink:
            return String(localized: "Could not add event from link")
        case .unreadableUpdate:
            return String(localized: "The updated events file could not be read")
        }
    }

    private var detail: String {
        switch notice {
        case .skippedEvents(let count):
            return count == 1
                ? String(localized: "The rest of your list is here, and the entry stays in events.json as it is. Mend it there to see it here.")
                : String(localized: "The rest of your list is here, and the entries stay in events.json as they are. Mend them there to see them here.")
        case .invalidLink(let reason):
            return reason
        case .unreadableUpdate:
            return String(localized: "Dayslats kept your current list open. Mend events.json, or change something here to save over it: the file is kept beside it first.")
        }
    }
}

/// A strip along the foot of the window for as long as changes are not being
/// saved. The alert says it once; this is what is left when the alert is gone.
struct SavingWarning: View {
    @EnvironmentObject private var model: AppModel
    let trouble: AppModel.NotSaving

    var body: some View {
        ProblemStrip(title: String(localized: "Changes are not being saved"), detail: reason) {
            DockButton(label: String(localized: "Show in Finder")) {
                NSWorkspace.shared.activateFileViewerSelecting([EventStore.fileURL])
            }
            if trouble == .fileKept {
                DockButton(label: String(localized: "Try Again")) { model.retryKeepingFile() }
                    .help("Try again to keep a copy of the file, so that saving can start")
            }
        }
    }

    private var reason: String {
        switch trouble {
        case .fileKept:
            return String(localized: "The events file can be neither read nor copied, so Dayslats is leaving it as it is. Try Again reads it once more: if it can be read, its events replace what is in the window.")
        case .failed:
            return String(localized: "Dayslats tries again when you next change something or leave the app.")
        }
    }
}

/// Shared visual frame for the problem banners along the foot of the studio.
private struct ProblemStrip<Actions: View>: View {
    let title: String
    let detail: String
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(Face.title(12))
                Text(detail)
                    .font(Face.text(11.5))
                    .foregroundStyle(Color.quiet)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            actions()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(Color.orange.opacity(0.14))
        .background(Color(nsColor: .textBackgroundColor))
        .overlay(alignment: .top) { Rectangle().fill(Color.primary.opacity(0.12)).frame(height: 1) }
        .contrastEdge(Rectangle())
        .accessibilityElement(children: .contain)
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
    func hairline<S: InsettableShape>(_ shape: S) -> some View {
        modifier(Hairline(shape: shape))
    }

    func contrastEdge<S: InsettableShape>(_ shape: S, shown: Bool = true) -> some View {
        modifier(ContrastEdge(shape: shape, shown: shown))
    }
}

/// The main pane while no event is open: with an empty list, and on the
/// first launch. It leads with the ready-made countdowns, so there is
/// something worth adding before anyone has had to think of one.
struct EmptyState: View {
    @EnvironmentObject private var model: AppModel
    // Written without the @State attribute: its macro needs full Xcode to compile.
    /// False until the view is on show; then the slats stand up one by one.
    private let risen = State(initialValue: Motion.still)

    /// Wide enough that the three columns fill the pane at its narrowest.
    private static let cardWidth: CGFloat = 184

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 3) {
                        ForEach(0..<9, id: \.self) { index in
                            Rectangle()
                                .frame(width: 5, height: 28)
                                .scaleEffect(y: risen.wrappedValue ? 1 : 0.1, anchor: .bottom)
                                .opacity(risen.wrappedValue ? (index < 6 ? 0.8 : 0.2) : 0)
                                .animation(Motion.settle?.delay(0.15 + Double(index) * 0.04), value: risen.wrappedValue)
                        }
                    }
                    .padding(.bottom, 12)
                    .accessibilityHidden(true)
                    .onAppear { risen.wrappedValue = true }
                    Text("What are you looking forward to?")
                        .font(Face.title(20))
                    // No "widget" yet: the New Event sheet brings the word in
                    // with a tick box beside it.
                    Text("Start with one of these, or add a trip, a birthday or a deadline of your own. Dayslats counts the days to it, here and on your desktop.")
                        .font(Face.text(13))
                        .foregroundStyle(Color.quiet)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ReadyGallery(cardWidth: Self.cardWidth) { model.use($0) }
                HStack(spacing: 12) {
                    Button("New Event…") { model.beginDraft() }
                        .controlSize(.large)
                        .keyboardShortcut(.defaultAction)
                    Text("For anything else: a name and a date are all it takes.")
                        .font(Face.text(11.5))
                        .foregroundStyle(Color.quiet)
                }
            }
            .frame(width: ReadyGallery.width(cardWidth: Self.cardWidth), alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.top, 44)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity)
        }
    }
}

// MARK: Sidebar

struct Sidebar: View {
    @EnvironmentObject private var model: AppModel
    @FocusState private var focused: Bool
    /// The selection's fill, which slides from row to row.
    @Namespace private var marker
    @Environment(\.controlActiveState) private var windowState
    let width: CGFloat
    /// Called with where in the window the edge has been dragged to.
    let resize: (CGFloat) -> Void

    static let usualWidth: CGFloat = 236
    private static let widths: ClosedRange<CGFloat> = 200...340

    /// The width to draw at: the one asked for, as far as the window has room
    /// for it beside the studio.
    static func width(_ asked: Double, inWindow total: CGFloat) -> CGFloat {
        let room = max(widths.lowerBound, min(widths.upperBound, total - Studio.width - 64))
        return min(room, max(widths.lowerBound, CGFloat(asked)))
    }

    /// A width asked for by dragging, held to what a sidebar can be.
    static func clamped(_ asked: CGFloat) -> Double {
        Double(min(widths.upperBound, max(widths.lowerBound, asked)))
    }

    /// True while the arrow keys go to the list: it has the focus and the
    /// window is the one in front.
    private var holdsKeys: Bool { (focused && windowState == .key) || Snapshot.showsFocus }

    var body: some View {
        // Sorted once for the whole pass: countdowns, then the events that
        // count up, then finished countdowns.
        let sorted = model.sortedEvents
        let counting = sorted.filter(\.isCountUp)
        let finished = sorted.filter { $0.isFinished(at: model.now) }
        let upcoming = sorted.filter { !$0.isCountUp && !$0.isFinished(at: model.now) }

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
                    if sorted.isEmpty {
                        // An empty column said nothing about what it is for.
                        Text("Your events will be listed here.")
                            .font(Face.text(12))
                            .foregroundStyle(Color.quiet)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 8)
                            .padding(.top, 6)
                    }
                    if !sorted.isEmpty {
                        TimeAheadRow(count: upcoming.count, holdsKeys: holdsKeys, marker: marker) { focused = true }
                            .id(TimeAheadRow.id)
                            .padding(.bottom, 6)
                    }
                    rows(upcoming)
                    // A group of their own: they never end, so they would
                    // otherwise sit in the way of what is coming up.
                    if !counting.isEmpty {
                        heading("Counting up", first: upcoming.isEmpty)
                        rows(counting)
                    }
                    if !finished.isEmpty {
                        FinishedHeader(count: finished.count)
                            .padding(.top, upcoming.isEmpty && counting.isEmpty ? 0 : 12)
                        if !model.finishedCollapsed { rows(finished) }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 12)
                // A new end date slides the row to its new place.
                .animation(Motion.settle, value: [upcoming.map(\.id), counting.map(\.id), finished.map(\.id)])
                .animation(Motion.settle, value: model.finishedCollapsed)
            }
            // Arrow keys can move the selection past the visible rows.
            .onChange(of: model.selection) { _, id in
                if let id { proxy.scrollTo(id) }
            }
            .onChange(of: model.showsTimeAhead) { _, shown in
                if shown { proxy.scrollTo(TimeAheadRow.id) }
            }
            // A new end date can move the selected row somewhere else in the list.
            .onChange(of: sorted.map(\.id)) { _, _ in
                if let id = model.selection { proxy.scrollTo(id) }
            }
            }

            WidgetShelf()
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
                // Half over the edge, on whichever side the edge is.
                .padding(.trailing, -4)
                .onHover { inside in
                    if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
                }
                .gesture(
                    DragGesture(minimumDistance: 1, coordinateSpace: .global)
                        .onChanged { drag in
                            resize(drag.location.x)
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

    /// The name of a group, over its rows. The first thing in the list needs
    /// no gap above it.
    private func heading(_ title: LocalizedStringKey, first: Bool) -> some View {
        Text(title)
            .font(Face.text(11))
            .foregroundStyle(Color.quiet)
            .padding(.leading, 8)
            .padding(.top, first ? 2 : 16)
            .padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
    }

    private func rows(_ events: [CountdownEvent]) -> some View {
        ForEach(events) { event in
            Button {
                model.select(event.id)
                focused = true
            } label: {
                SidebarRow(
                    event: event, now: model.now, selected: model.selection == event.id,
                    showing: event.slot.map(model.placedSlots.contains) ?? false,
                    holdsKeys: holdsKeys, marker: marker)
            }
            .buttonStyle(Springy(scale: 0.985))
            .contextMenu {
                Button("Rename") {
                    model.select(event.id)
                    // After the studio of a row that was not the selected
                    // one is there to hear it.
                    DispatchQueue.main.async { model.renameRequests += 1 }
                }
                Button("Duplicate") { model.duplicate(event.id) }
                WallPin(event: event)
                if event.isCountUp {
                    Button("Start Over…") { model.restarting = event }
                }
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
        let day = (event.isCountUp ? event.start : event.end).formatted(date: .long, time: .omitted)
        // A repeating event on its end day is due, not over.
        var text = event.isCountUp
            ? String(localized: "\(event.spoken(at: model.now)), counting up from \(day)")
            : event.isOver(at: model.now) && event.recurrence == nil
            ? String(localized: "\(event.spoken(at: model.now)), ended \(day)")
            : String(localized: "\(event.spoken(at: model.now)), ends \(day)")
        if event.pinOrder != nil { text = String(localized: "\(text), pinned to the Wall") }
        guard let slot = event.slot else { return text }
        return model.placedSlots.contains(slot)
            ? String(localized: "\(text), showing in the Slot \(slot) widget")
            : String(localized: "\(text), assigned to the Slot \(slot) widget, which is not placed yet")
    }
}

/// The heading of the Finished group: it folds the group away, says how many
/// are in it, and has Clear Finished… for all of them at once.
struct FinishedHeader: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.layoutDirection) private var direction
    let count: Int

    var body: some View {
        let open = !model.finishedCollapsed
        HStack(spacing: 2) {
            Button {
                withAnimation(Motion.settle) {
                    model.finishedCollapsed = open
                    // A selected row is not left out of sight, where the
                    // arrow keys could not reach it.
                    if open, let event = model.selectedEvent, event.resolved(at: model.now).isFinished(at: model.now) {
                        model.selection = model.sortedEvents.first { !$0.isFinished(at: model.now) }?.id
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "chevron.forward")
                        .font(.system(size: 8, weight: .bold))
                        // As on the Widgets shelf: points the way the
                        // language reads, then turns down.
                        .rotationEffect(.degrees(open ? (direction == .rightToLeft ? -90 : 90) : 0))
                        .frame(width: 9)
                        .accessibilityHidden(true)
                    Text("Finished")
                        .font(Face.text(11))
                    Text(count.formatted())
                        .font(Face.numeral(14))
                        .contentTransition(.numericText(value: Double(count)))
                    Spacer(minLength: 4)
                }
                .foregroundStyle(Color.quiet)
                .padding(.horizontal, 8)
                .frame(height: 24)
                .contentShape(Rectangle())
            }
            .buttonStyle(Springy(scale: 0.985))
            .help(open ? "Hide the finished countdowns" : "Show the finished countdowns")
            .accessibilityLabel(Counted.text(
                "sidebar.finished", count, one: "Finished, %lld countdown", other: "Finished, %lld countdowns"))
            .accessibilityAddTraits(.isHeader)
            .accessibilityValue(open ? Text("Expanded") : Text("Collapsed"))
            Menu {
                Button("Clear Finished…", role: .destructive) { model.requestClearFinished() }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.quiet)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Clear the finished countdowns")
            .accessibilityLabel("Finished countdowns")
        }
        .padding(.bottom, 2)
    }
}

/// A sidebar entry: the event's colour and icon as a tile, its name and end
/// date, and the days left in the numeral face. A count-up has the day it
/// counts from and the days since.
struct SidebarRow: View {
    let event: CountdownEvent
    let now: Date
    let selected: Bool
    /// True while a widget on the desktop or in Notification Centre is
    /// showing this event.
    var showing = false
    /// True while the arrow keys go to the list. The selected row then wears
    /// the accent colour, so it shows where a key press will land.
    var holdsKeys = false
    /// Shared by every row, so the selection's fill can slide between them.
    let marker: Namespace.ID

    var body: some View {
        let h = event.headline(at: now)
        let finished = event.isFinished(at: now)
        // The milestone a count-up reaches today, if it does.
        let reached = event.isCountUp ? event.climb(at: now).reached : nil
        // The days since, also on an anniversary, when the card says the years.
        let figure = event.isCountUp ? (h.count ?? 0).formatted(.number.grouping(.never)) : h.value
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
                    // The slot, on the tile's corner where it takes no room
                    // from the line of type: written out after the date,
                    // "Slot 4" was the first thing to be cut off. It is the
                    // row's one word on its widget, and says whether the
                    // widget is out as well. Hangs off the trailing corner,
                    // on either side, and is laid on after the tile's own
                    // animations, so they do not catch it.
                    .overlay(alignment: .bottomTrailing) {
                        if let slot = event.slot {
                            SlotBadge(slot: slot, showing: showing).padding([.bottom, .trailing], -5)
                        }
                    }
                VStack(alignment: .leading, spacing: 1) {
                    Text(event.displayTitle)
                        .font(Face.title(13))
                        .lineLimit(1)
                    if let reached {
                        // The one day the line under the name speaks up.
                        HStack(spacing: 3) {
                            if event.pinOrder != nil { PinMark() }
                            Image(systemName: Milestone.symbol)
                                .font(.system(size: 7, weight: .bold))
                            Text(digits: String(localized: "\(reached.label) today"), size: 10.5)
                                .font(Face.title(10.5))
                                .lineLimit(1)
                        }
                    } else {
                        HStack(spacing: 3) {
                            if event.pinOrder != nil { PinMark() }
                            if let recurrence = event.recurrence {
                                Image(systemName: "repeat")
                                    .font(.system(size: 8.5, weight: .bold))
                                    .help("Repeats \(recurrence.phrase)")
                            }
                            Text(digits: detail, size: 10.5)
                                .font(Face.text(10.5))
                                .lineLimit(1)
                        }
                        .foregroundStyle(Color.quiet)
                    }
                }
                Spacer(minLength: 6)
                if h.isWord {
                    // The end day itself: "Done", or "Today" for a repeating
                    // event. A count-up reads "Today" on its first day.
                    Text(h.value)
                        .font(Face.title(12))
                } else if finished {
                    // Short for "days ago", in the reader's own plural forms.
                    Text(digits: Counted.text("sidebar.daysAgo", h.count ?? 0, one: "%lldd ago", other: "%lldd ago"), size: 11)
                        .font(Face.text(11))
                        .foregroundStyle(Color.quiet)
                } else {
                    HStack(alignment: .center, spacing: 2) {
                        Text(figure)
                            .font(Face.numeral(25))
                            .padding(.bottom, -6)
                            .contentTransition(.numericText(value: Double(figure) ?? 0))
                            .animation(Motion.quick, value: figure)
                        Text(h.isHours ? "h" : "d")
                            .font(Face.text(11))
                            .foregroundStyle(Color.quiet)
                            .padding(.top, 5)
                    }
                }
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 46, maxHeight: 46)
            .background {
                if selected {
                    // Tinted while a key press would land here, grey otherwise.
                    shape.fill(holdsKeys ? Color.accentColor.opacity(0.24) : Color.primary.opacity(0.09))
                        .animation(Motion.hover, value: holdsKeys)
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

    /// The line under the name: the end date, or the day a count-up counts
    /// from. A stretch of the calendar is not waiting for a date: it says
    /// how much of itself is gone.
    private var detail: String {
        if event.isCountUp {
            return String(localized: "Since \(event.start.formatted(date: .abbreviated, time: .omitted))")
        }
        if event.period != nil {
            return String(localized: "\(event.shownProgress(at: now).formatted(.percent.precision(.fractionLength(0)))) gone")
        }
        return event.end.formatted(date: .abbreviated, time: .omitted)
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

    private let lookExpanded = State(initialValue: Snapshot.opensLook)
    private let medium = State(initialValue: true)

    static let width: CGFloat = 560
    static let labelWidth: CGFloat = 64

    /// True once the end day is over, for an event that does not repeat.
    private var finished: Bool { event.isFinished(at: model.now) }

    /// What VoiceOver reads for the Look row: "Look, Fill style, Spruce,
    /// medium size". A colour of one's own is read as a custom colour.
    private func lookSpoken(finished: Bool) -> String {
        let colour = Stock.all.first { $0.hex == event.colorHex.uppercased() }?.name ?? "Custom colour"
        var parts = ["Look", "\(event.style.label) style", colour]
        if !finished { parts.append(medium.wrappedValue ? "medium size" : "small size") }
        return parts.joined(separator: ", ")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                Group {
                    // A countdown that is over has no more use for a widget:
                    // in its place, the wait it was and the ways on from it.
                    if finished {
                        FinishedPanel(event: $event)
                    } else {
                        WidgetTray(event: $event, wide: medium.wrappedValue)
                    }
                    // Tighter with both the widget steps and the past runs to show.
                    VStack(alignment: .leading, spacing: event.isCountUp && event.runs != nil && event.slot != nil ? 12 : 18) {
                        if event.period != nil {
                            // The calendar sets its dates and starts it over,
                            // and it can only count down: it has an end.
                            row("Dates", alignment: .top, labelInset: 1) { PeriodNote(event: event) }
                        } else {
                            row("Counts") { KindField(event: $event, now: model.now) }
                            row(event.isCountUp ? "Since" : "Dates") { DateFields(event: $event) }
                        }
                        if event.isCountUp, let runs = event.runs {
                            row("Past runs") { RunHistory(event: $event, runs: runs, now: model.now) }
                        }
                        // Something that never ends has nothing to start over,
                        // and a finished countdown has Make it repeat above.
                        if event.period == nil, !event.isCountUp, !finished {
                            row("Repeat", alignment: .top, labelInset: 7) {
                                RepeatField(
                                    event: $event, now: model.now,
                                    stored: model.events.first { $0.id == event.id } ?? event)
                            }
                            .transition(.opacity)
                        }
                        Divider()
                        Button {
                            withAnimation(Motion.quick) { lookExpanded.wrappedValue.toggle() }
                        } label: {
                            HStack {
                                Image(systemName: lookExpanded.wrappedValue ? "chevron.down" : "chevron.forward")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(Color.quiet)
                                    .accessibilityHidden(true)
                                Text("Look").font(Face.title(13))
                                Spacer()
                                Image(systemName: event.symbol).accessibilityHidden(true)
                                Text(event.style.label)
                                if !finished { Text(medium.wrappedValue ? "· Medium" : "· Small") }
                                Circle().fill(event.surface).frame(width: 14, height: 14).hairline(Circle())
                                    .accessibilityHidden(true)
                            }
                            .font(Face.text(12))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        // One label for the row instead of the chevron, the
                        // symbol's name and the swatch read one by one.
                        .accessibilityLabel(lookSpoken(finished: finished))
                        .accessibilityValue(lookExpanded.wrappedValue ? "Expanded" : "Collapsed")
                        if lookExpanded.wrappedValue {
                            VStack(alignment: .leading, spacing: 16) {
                                if !finished {
                                    row("Preview") {
                                        Picker("Size", selection: medium.projectedValue) {
                                            Text("Small").tag(false)
                                            Text("Medium").tag(true)
                                        }
                                        .labelsHidden().pickerStyle(.segmented).frame(width: 170)
                                    }
                                }
                                row("Style", alignment: .top) { StylePicker(event: $event, now: model.now) }
                                row("Colour") { SwatchPicker(colorHex: $event.colorHex) }
                                row("Icon", alignment: .top) { IconPicker(event: $event) }
                            }
                        }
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
            .animation(Motion.quick, value: event.isCountUp)
            .animation(Motion.settle, value: finished)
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
            // The prompt is what an event with no name is called everywhere
            // else: "Untitled", or the year for one that follows the year.
            TextField("Event name", text: $event.title, prompt: Text(event.placeholderTitle))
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
                // Return ends the edit and gives the arrow keys back to the
                // list. Escape does too, and puts the old name back.
                .onSubmit { model.sidebarFocusRequests += 1 }
                .onExitCommand {
                    if let before = nameBefore.wrappedValue, before != event.title { event.title = before }
                    model.sidebarFocusRequests += 1
                }
                .onChange(of: nameFocused) { _, editing in
                    nameBefore.wrappedValue = editing ? event.title : nil
                    // A name typed after coming back to the field is a new step for Undo.
                    if !editing { model.history.endBurst() }
                    // The field's own Undo would change the text it shows
                    // and not the event, which SwiftUI does not hear of, so
                    // the name on show and the name saved would part. Without
                    // it, ⌘Z goes on to the window's Undo of the events. The
                    // editor is shared and set up again for each field.
                    if editing {
                        DispatchQueue.main.async {
                            guard nameFocused else { return }
                            (NSApp.keyWindow?.firstResponder as? NSTextView)?.allowsUndo = false
                        }
                    }
                }
                // Event > Rename, Return in the list, Rename in a row's menu.
                .onChange(of: model.renameRequests) { _, _ in nameFocused = true }
                .help("Click to rename")
                .accessibilityLabel("Event name")
            PinButton(event: event)
            Button {
                model.requestDelete(event.id)
            } label: {
                // Under the pointer it says what it does: red, on a red ground.
                Hovering { hovered in
                    Image(systemName: "trash")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(hovered ? Color.red : Color.quiet)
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

/// One enlarged preview with the way onto the desktop beneath it.
struct WidgetTray: View {
    @EnvironmentObject private var model: AppModel
    @Binding var event: CountdownEvent

    let wide: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        VStack(spacing: 0) {
            CardTile(event: event, now: model.now, wide: wide)
                .scaleEffect(1.25)
                .frame(width: wide ? 430 : 205, height: 205)
                .padding(.vertical, 18)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(event.spoken(at: model.now))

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

}

/// Gives the event one of the numbered slot widgets and says, in three steps,
/// how to get that widget onto the desktop. Only for an event still counting:
/// a finished one has its `FinishedPanel` here.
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
                Text(event.isCountUp ? "Put this count-up on your desktop" : "Put this countdown on your desktop")
                    .font(Face.title(13))
                Text(unpinnedHint)
                    .font(Face.text(11.5))
                    .foregroundStyle(Color.quiet)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if let free = model.firstFreeSlot {
                Button("Set Up Widget") { model.assign(slot: free, to: event.id) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .help("Assigns this event to Slot \(free)")
            } else {
                // Every slot is taken: ask which event to take off its widget.
                // The dots, as in the Event menu: this one asks before it acts.
                Button("Set Up Widget…") { picking.wrappedValue = true }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .popover(isPresented: picking.projectedValue, arrowEdge: .bottom) {
                        picker("Choose a slot")
                    }
                    // Event > Set Up Widget… with every slot taken.
                    .onChange(of: model.slotPickerRequests) { _, _ in
                        model.slotPickerPending = false
                        picking.wrappedValue = true
                    }
                    // Asked for with the window closed: it is open now.
                    .onAppear {
                        guard model.slotPickerPending else { return }
                        model.slotPickerPending = false
                        picking.wrappedValue = true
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
        guard let free = model.firstFreeSlot else {
            return "All four slots have an event. Choose one to give to this event instead."
        }
        return "It gets **Slot \(free)**, one of four numbered widgets. Next, you place the Slot \(free) widget from the macOS widget gallery."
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
                    // The tick takes the icon's place once the widget is out.
                    .contentTransition(.symbolEffect(.replace))
                    .accessibilityHidden(true)
                Text(placed
                    ? "Showing in your Slot \(slot) widget"
                    : "Place the Slot \(slot) widget on your desktop")
                    .font(Face.title(13))
                if placed {
                    // The widget may sit in Notification Centre, or a second copy may be wanted.
                    // "How to add it" read oddly next to "Showing".
                    Button(stepsReopened.wrappedValue ? "Hide steps" : "Show steps") {
                        withAnimation(Motion.settle) { stepsReopened.wrappedValue.toggle() }
                    }
                    .buttonStyle(.link)
                    .font(Face.text(11.5))
                    .padding(.leading, 2)
                }
                Spacer(minLength: 8)
                // Not for the first widget of all: four slots with nothing
                // to tell them apart looked like a choice that had to be made.
                if model.events.contains(where: { $0.slot != nil && $0.id != event.id }) || !model.placedSlots.isEmpty {
                    DockButton(label: "Change Slot", chevron: true, held: picking.wrappedValue) { picking.wrappedValue = true }
                        .help("Assign this event to a different slot")
                        .accessibilityLabel("Change slot")
                        .popover(isPresented: picking.projectedValue, arrowEdge: .bottom) {
                            picker("Move to slot")
                        }
                }
                // Not "Remove": next to the bin that read as removing the
                // event, and the widget itself stays where it is.
                DockButton(label: "Unassign", quiet: true) {
                    stepsReopened.wrappedValue = false
                    model.assign(slot: nil, to: event.id)
                }
                .help("Take this event off its widget. The widget stays where it is, empty.")
                .accessibilityLabel("Unassign from widget")
            }
            // The buttons are taller than the line of type they sit on.
            .padding(.vertical, -3)

            if !placed || stepsReopened.wrappedValue {
                HStack(alignment: .top, spacing: 14) {
                    step(1, "Right-click the desktop and choose **Edit Widgets**.")
                    step(2, "Search for **Dayslats** in the widget gallery.")
                    // Next up can be showing this very event, and look the same.
                    step(3, "Drag the **Slot \(slot)** widget, not Next up, onto the desktop.")
                }
                .transition(.opacity.combined(with: .offset(y: -6)))
            }
            if !placed {
                // The steps end outside the app: say what to look for back here.
                // A second widget is not the only way: one that is out
                // already can show this event instead.
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(placedHint)
                        .fixedSize(horizontal: false, vertical: true)
                        .foregroundStyle(Color.quiet)
                    Spacer(minLength: 0)
                    // Step 2 can come up empty, and that is outside the app.
                    Button("Not in the gallery?") { NSWorkspace.shared.open(EventCommands.widgetsHelp) }
                        .buttonStyle(.link)
                        .fixedSize()
                        .help("Opens the Widgets section of the Dayslats guide in your browser")
                }
                .font(Face.text(11.5))
            }
        }
    }

    private var placedHint: LocalizedStringKey {
        // A placed widget with no event takes this one and costs nothing;
        // one that is showing another event would have to give it up.
        let spare = model.placedSlots.sorted().first { model.occupant(of: $0) == nil }
        if let spare {
            return "Once the widget is placed, a green tick shows here. Or use **Change Slot**: your Slot \(spare) widget is placed and empty."
        }
        return "Once the widget is placed, a green tick shows here."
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

/// In place of the dates and the repeat, for an event that follows the
/// calendar: the stretch it is on, and that the next one begins by itself.
struct PeriodNote: View {
    let event: CountdownEvent

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(digits: Self.range(of: event), size: 12.5)
                .font(Face.title(12.5))
                .monospacedDigit()
            Text("Set by the calendar. When this one is over the next begins by itself, so it never runs out.")
                .font(Face.text(11.5))
                .foregroundStyle(Color.quiet)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// "1 Jan – 31 Dec 2026", and the days it comes to.
    static func range(of event: CountdownEvent) -> String {
        let from = event.start.formatted(.dateTime.day().month(.abbreviated))
        let to = event.end.formatted(date: .abbreviated, time: .omitted)
        return "\(from) – \(to) · " + Counted.text("span.days", event.spanDays, one: "%lld day in total", other: "%lld days in total")
    }
}

/// Which way the event counts: down to a date, or up from one.
struct KindField: View {
    @Binding var event: CountdownEvent
    let now: Date
    /// In the New Event sheet, where the two choices stand alone with no
    /// label before them, and a countdown starts at this moment.
    var brief = false
    /// The solid ground of the chosen kind.
    @Namespace private var choice

    var body: some View {
        HStack(spacing: 6) {
            Chip(label: brief ? "Count down to" : "Down to a date", selected: !event.isCountUp, slide: choice) {
                choose(up: false)
            }
            .help("Counts the days left until a date, and how much of the wait is behind you")
            Chip(label: brief ? "Count up from" : "Up from a date", selected: event.isCountUp, slide: choice) {
                choose(up: true)
            }
            .help("Counts the days since a date, and never ends")
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Counts")
    }

    private func choose(up: Bool) {
        guard up != event.isCountUp else { return }
        var next = event.counting(up: up, at: now)
        if brief, !up { next.start = Snapshot.clock }
        withAnimation(Motion.quick) { event = next }
    }
}

/// Start and end dates. Moving the start past the end pushes the end along,
/// so the span can never be empty. A count-up has only the day it counts
/// from, and beside it the milestone it is on the way to.
struct DateFields: View {
    @EnvironmentObject private var model: AppModel
    @Binding var event: CountdownEvent

    var body: some View {
        if event.isCountUp { since } else { span }
    }

    private var since: some View {
        let next = event.climb(at: model.now).next
        return HStack(spacing: 8) {
            DateButton(
                label: "Start date", date: $event.start, earliest: nil, latest: model.now, event: event,
                startsOpen: Snapshot.opensCalendar && !Snapshot.opensNew)
            Text(digits: String(localized: "Next: \(next.label) on \(CountdownEvent.shortDay(next.date, at: model.now))"), size: 12)
                .font(Face.text(12))
                .foregroundStyle(Color.quiet)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .padding(.leading, 8)
            Spacer(minLength: 0)
            DockButton(label: "Start Over…") { model.restarting = event }
                .help("Keep this run and count from a new date (⇧⌘R)")
        }
    }

    private var span: some View {
        HStack(spacing: 8) {
            DateButton(label: "Start date", date: start, earliest: nil, event: event)
            Image(systemName: "arrow.forward")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.quiet)
                .accessibilityHidden(true)
            DateButton(
                label: "End date", date: $event.end, earliest: Self.dayAfter(event.start), event: event,
                startsOpen: Snapshot.opensCalendar && !Snapshot.opensNew)
            Text(digits: total, size: 12)
                .font(Face.text(12))
                .foregroundStyle(Color.quiet)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .padding(.leading, 8)
                .contentTransition(.numericText(value: Double(event.spanDays)))
                .animation(Motion.quick, value: event.spanDays)
        }
    }

    /// The length of the wait, and for an event that has not begun, how long
    /// until it does: its card reads 0% until then, which wants a reason.
    private var total: String {
        guard let wait = event.daysUntilStart(at: model.now) else {
            return Counted.text("span.days", event.spanDays, one: "%lld day in total", other: "%lld days in total")
        }
        let starts = wait == 1
            ? String(localized: "Starts tomorrow")
            : Counted.text("span.startsIn", wait, one: "Starts in %lld day", other: "Starts in %lld days")
        // Without "days" a second time, so both fit on the line.
        let total = Counted.text("span.short", event.spanDays, one: "%lld in total", other: "%lld in total")
        return "\(starts) · \(total)"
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
            Text(digits: label, size: 12)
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
        // Also where a repeat that has no name came back by Undo, which
        // does not pass through the choice made here.
        let isCustom = event.recurrence.map { custom.wrappedValue || !Recurrence.presets.contains($0) } ?? false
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
                Text(digits: caption, size: 11.5)
                    .font(Face.text(11.5))
                    .foregroundStyle(Color.quiet)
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
        // What is in the field is not the count: empty, or less than a
        // repeat can be, on the way to a number that is. It is drawn in red
        // until it is one, so it does not pass for the count in use.
        let refused = typed.wrappedValue.map { text in
            Int(text).map { !(recurrence.least...Recurrence.longest).contains($0) } ?? true
        } ?? false
        let well = RoundedRectangle(cornerRadius: 5, style: .continuous)
        return HStack(spacing: 6) {
            Text("Every")
                .font(Face.text(12))
                .foregroundStyle(Color.quiet)
                .fixedSize()
            HStack(spacing: 0) {
                nudge("minus", "Fewer", to: recurrence.count - 1, of: recurrence)
                TextField("Count", text: count)
                    .textFieldStyle(.plain)
                    .font(Face.numeral(15))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(refused ? Color.red : Color.primary)
                    // A white well with an edge, as a text field has: on the
                    // grey of the steppers it read as a label.
                    .frame(width: 32, height: 22)
                    .background(well.fill(Color(nsColor: .textBackgroundColor)))
                    .overlay(
                        well.strokeBorder(
                            refused ? Color.red.opacity(0.8)
                                : typing ? Color.accentColor.opacity(0.85) : Color.primary.opacity(0.22),
                            lineWidth: typing || refused ? 1.5 : 1))
                    .focused($typing)
                    // Return or Escape ends the edit. In the window that gives
                    // the arrow keys back to the list.
                    .onSubmit { finishTyping() }
                    .onExitCommand { finishTyping() }
                    .onChange(of: typing) { _, on in
                        if !on { typed.wrappedValue = nil }
                        // As for the name: the field's own Undo would change
                        // the digits on show and not the event.
                        if on {
                            DispatchQueue.main.async {
                                guard typing else { return }
                                (NSApp.keyWindow?.firstResponder as? NSTextView)?.allowsUndo = false
                            }
                        }
                    }
                    // Add Event waits for a count the repeat can have.
                    .onChange(of: refused) { _, bad in if brief { model.draftRepeatRefused = bad } }
                    .onDisappear { if brief { model.draftRepeatRefused = false } }
                    .accessibilityLabel("Every how many")
                    .help(refused
                        ? String(localized: "Type a number from \(recurrence.least) to \(Recurrence.longest)")
                        : String(localized: "Type a number, or use − and +"))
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
        .foregroundStyle(Color.quiet)
        .opacity(possible ? 1 : 0.35)
        .disabled(!possible)
        .accessibilityLabel(label)
    }

    private var caption: String {
        // What is typed is not a count a repeat can have, so the one before
        // it is still in use: say so here, where the dates would be.
        if let recurrence = event.recurrence, let text = typed.wrappedValue,
            !(Int(text).map { (recurrence.least...Recurrence.longest).contains($0) } ?? false) {
            let range = String(localized: "Type a number from \(recurrence.least) to \(Recurrence.longest).")
            // Why not every day, where that is what was tried.
            return recurrence.unit == .day && Int(text) == 1
                ? String(localized: "A countdown that started over every day would have nothing to count.") + " " + range
                : range
        }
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
    /// Nor days after this one.
    let latest: Date?
    /// The event's colour, for the chosen day, and the type colour that reads on it.
    let tint: Color
    let onTint: Color
    // Written without the @State attribute: its macro needs full Xcode to compile.
    private let open: State<Bool>

    init(
        label: String, date: Binding<Date>, earliest: Date?, latest: Date? = nil, event: CountdownEvent,
        startsOpen: Bool = false
    ) {
        self.label = label
        _date = date
        self.earliest = earliest
        self.latest = latest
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
                Text(digits: date.formatted(date: .abbreviated, time: .omitted), size: 12.5)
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
            MonthCalendar(date: $date, earliest: earliest, latest: latest, tint: tint, onTint: onTint) {
                open.wrappedValue = false
            }
        }
    }
}

/// The six card styles as small drawings in the event's colour.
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
                                .frame(width: 70, height: 52)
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
                                .foregroundStyle(selected ? Color.primary : Color.quiet)
                        }
                        .contentShape(Rectangle())
                    }
                }
                .buttonStyle(Springy(scale: 0.97))
                .accessibilityLabel("\(style.label) style")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .arrowChoice(
            count: CardStyle.allCases.count, index: CardStyle.allCases.firstIndex(of: event.style)
        ) { event.style = CardStyle.allCases[$0] }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Style")
        .animation(Motion.quick, value: event.style)
        // A new colour washes over the card, its tile and these together.
        .animation(Motion.settle, value: event.colorHex)
    }
}

/// Makes a row or grid of choices one stop for the Tab key. The arrow keys
/// then move the choice, as they do in a system segmented control, and a ring
/// shows that they will. The ring is for the keyboard only.
private struct ArrowChoice: ViewModifier {
    let count: Int
    /// How many to a row, for up and down. Nil for a single row.
    let columns: Int?
    let index: Int?
    let choose: (Int) -> Void
    @FocusState private var focused: Bool
    /// The choices run right to left in Arabic or Hebrew, and the arrow keys with them.
    @Environment(\.layoutDirection) private var direction
    @Environment(\.strongEdges) private var strong

    func body(content: Content) -> some View {
        content
            .padding(5)
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(Color.accentColor.opacity(focused ? (strong ? 1 : 0.85) : 0), lineWidth: 2.5)
                    .animation(Motion.hover, value: focused))
            .padding(-5)
            // Only the keyboard brings focus here, as with a system segmented
            // control: a click on a tile inside must not ring the whole row.
            .focusable(interactions: .activate)
            .focusEffectDisabled()
            .focused($focused)
            .onKeyPress(.leftArrow) { step(direction == .rightToLeft ? 1 : -1) }
            .onKeyPress(.rightArrow) { step(direction == .rightToLeft ? -1 : 1) }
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
    func arrowChoice(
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
                SlatRow(count: 12, progress: progress)
                    .frame(height: 22)
                    .padding(.horizontal, 10)
            case .dots:
                DotGrid(columns: 7, rows: 3, progress: progress, side: 6)
            case .tally:
                // Up to thirty, which still read as squares at this size. A
                // finished event has none, and gets a few to show the style.
                let left = event.tallyCount(at: now)
                DayBoxes(count: left > 0 ? min(left, 30) : 6, alignment: .center, explains: false)
                    .frame(width: 50, height: 22)
            case .gradient:
                GeometryReader { geo in
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        // Never none of it and never all: without its
                        // divide, Fill is Numeral. The cards above are exact.
                        event.remainderTint
                            .frame(width: geo.size.width * (1 - min(max(progress, 0.12), 0.88)))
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
        .arrowChoice(
            count: Self.symbols.count, columns: 12,
            index: Self.symbols.firstIndex { $0.symbol == event.symbol }
        ) { event.symbol = Self.symbols[$0].symbol }
        .animation(Motion.quick, value: event.symbol)
        .animation(Motion.settle, value: event.colorHex)
    }
}

// MARK: New event

/// Which way it counts, then three questions, what, when and how often, with
/// the widget drawn live above them. A count-up is not asked how often. The
/// form is for writing an event of one's own; for anyone short of an idea,
/// "Need an idea?" opens the ready-made countdowns beside it, any of which
/// fills the form in one click. Nothing is saved until "Add Event".
struct NewEventSheet: View {
    @EnvironmentObject private var model: AppModel
    @Binding var event: CountdownEvent
    @FocusState private var nameFocused: Bool
    // Written without the @State attribute: its macro needs full Xcode to compile.
    /// True while the ready-made countdowns are on show beside the form.
    private let ideas = State(initialValue: Snapshot.opensIdeas)

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            if ideas.wrappedValue {
                shelf.transition(.opacity)
            }
            form
        }
        // The form is the taller of the two, and sets the height of both.
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { nameFocused = true }
    }

    /// The ready-made countdowns. A click fills the form, which can still be
    /// changed; a second click on the same one empties it again.
    private var shelf: some View {
        let chosen = model.draftReadyMade
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Ready-made countdowns")
                    .font(Face.title(13))
                Text("One click fills in the form.")
                    .font(Face.text(11.5))
                    .foregroundStyle(Color.quiet)
            }
            ReadyGallery(cardWidth: 112, chosen: chosen?.id) { ready in
                withAnimation(Motion.quick) { model.fillDraft(from: ready.id == chosen?.id ? nil : ready) }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
        .frame(maxHeight: .infinity)
        .background(Color.primary.opacity(0.045))
        .overlay(alignment: .trailing) { Rectangle().fill(Color.primary.opacity(0.08)).frame(width: 1) }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 18) {
            KindField(event: $event, now: model.now, brief: true)

            VStack(alignment: .leading, spacing: 8) {
                CardTile(event: preview, now: model.now, wide: true)
                // Said before it is added a second time, not after.
                if model.draftReadyMade?.existing(in: model.events) != nil {
                    Label("This one is already in your list. Adding it makes a second.", systemImage: "checkmark.circle.fill")
                        .font(Face.text(11.5))
                        .foregroundStyle(Color.quiet)
                        .transition(.opacity)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(event.isCountUp ? "What are you counting the days since?" : "What are you counting down to?")
                        .font(Face.title(13))
                    Spacer(minLength: 8)
                    // Off to one side: the form is for an event of one's
                    // own, and this is there for when nothing comes to mind.
                    Button {
                        withAnimation(Motion.settle) { ideas.wrappedValue.toggle() }
                    } label: {
                        Label(ideas.wrappedValue ? "Hide ideas" : "Need an idea?", systemImage: "lightbulb")
                            .font(Face.text(11.5))
                    }
                    .buttonStyle(.link)
                    .help(ideas.wrappedValue
                        ? "Hide the ready-made countdowns"
                        : "Show ready-made countdowns to start from")
                }
                TextField("Name", text: $event.title, prompt: Text(namePrompt))
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.large)
                    .focused($nameFocused)
                    .onSubmit { model.commitDraft() }
                if event.period != nil {
                    Text("Left empty, it is called after what it counts: “\(event.placeholderTitle)” for now.")
                        .font(Face.text(11.5))
                        .foregroundStyle(Color.quiet)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if event.period != nil {
                VStack(alignment: .leading, spacing: 6) {
                    Text("When is it?")
                        .font(Face.title(13))
                    PeriodNote(event: event)
                }
            } else if event.isCountUp {
                VStack(alignment: .leading, spacing: 6) {
                    Text("When did it start?")
                        .font(Face.title(13))
                    HStack(spacing: 6) {
                        DateButton(
                            label: "Start date", date: $event.start, earliest: nil, latest: model.now,
                            event: event, startsOpen: Snapshot.opensCalendar)
                        Spacer(minLength: 8)
                        ago("Today", DateComponents())
                        ago("Month ago", DateComponents(month: -1))
                        ago("Year ago", DateComponents(year: -1))
                    }
                    .animation(Motion.quick, value: event.start)
                    Text("It counts the days since then and never ends. You can change the style, colour and icon afterwards.")
                        .font(Face.text(11.5))
                        .foregroundStyle(Color.quiet)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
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
                    Text(startHint)
                        .font(Face.text(11.5))
                        .foregroundStyle(Color.quiet)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Does it repeat?")
                        .font(Face.title(13))
                    RepeatField(event: $event, now: model.now, stored: event, brief: true)
                        // A form filled in afresh forgets a repeat that was
                        // being tried out in the one before.
                        .id(event.id)
                }
            }

            if let slot = model.draftSlotOffer {
                Toggle(isOn: Binding(
                    get: { event.slot != nil }, set: { event.slot = $0 ? slot : nil })
                ) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Give it a desktop widget")
                            .font(Face.title(13))
                        Text(event.slot == nil
                            ? "No widget of its own for now. You can set one up later."
                            : model.placedSlots.contains(slot)
                                ? "Your Slot \(slot) widget is empty and will show it straight away."
                                : "It gets Slot \(slot), one of four numbered widgets. Next, you place the Slot \(slot) widget from the macOS widget gallery.")
                            .font(Face.text(11.5))
                            .foregroundStyle(Color.quiet)
                    }
                    .padding(.leading, 4)
                }
                .toggleStyle(.checkbox)
            } else {
                Text("All four slots have an event. You can give one to this event after adding it.")
                    .font(Face.text(11.5))
                    .foregroundStyle(Color.quiet)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            HStack {
                Spacer()
                Button("Cancel") { model.draft = nil }
                    .keyboardShortcut(.cancelAction)
                Button("Add Event") { model.commitDraft() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(unnamed || model.draftRepeatRefused)
                    .help(unnamed
                        ? "Give it a name first"
                        : model.draftRepeatRefused ? "Finish the number under Does it repeat? first" : "")
            }
            .controlSize(.large)
            .padding(.top, 2)
        }
        .padding(24)
        .frame(width: 392)
    }

    /// True while Add Event has nothing to call the event. A stretch of the
    /// calendar has the calendar's name for it.
    private var unnamed: Bool { !event.hasOwnTitle && event.period == nil }

    /// What the name field holds while it is empty: a few examples, or the
    /// calendar's name for a stretch of it.
    private var namePrompt: String {
        if event.period != nil { return event.placeholderTitle }
        return event.isCountUp
            ? String(localized: "New job, moving in, last cigarette…")
            : String(localized: "Trip, launch, birthday…")
    }

    /// Where the count starts from. A date everyone has is counted from the
    /// last time it came round, so its card is part filled from the start.
    private var startHint: LocalizedStringKey {
        if let ready = model.draftReadyMade, !ready.asksForDate {
            return "Counted from the last time it came round. You can change the dates, style, colour and icon afterwards."
        }
        return "The countdown starts now. You can change the start, style, colour and icon afterwards."
    }

    /// The draft as drawn in the preview, with a stand-in name while it has none.
    private var preview: CountdownEvent {
        var copy = event
        if unnamed { copy.title = copy.isCountUp ? "Your count-up" : "Your countdown" }
        return copy
    }

    /// A shortcut start for a count-up, counted back from today.
    private func ago(_ label: String, _ step: DateComponents) -> some View {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: model.now)
        let target = calendar.date(byAdding: step, to: today) ?? today
        return Chip(label: label, selected: calendar.isDate(target, inSameDayAs: event.start)) {
            event.start = target
        }
    }

    /// A shortcut date. The one matching the chosen date is drawn selected.
    private func quick(_ label: String, _ step: DateComponents) -> some View {
        let calendar = Calendar.current
        // From today, not from the start: a ready-made one starts a year back.
        let target = calendar.date(byAdding: step, to: calendar.startOfDay(for: model.now)) ?? event.end
        let selected = Calendar.current.isDate(target, inSameDayAs: event.end)
        return Chip(label: label, selected: selected) { event.end = target }
    }
}
