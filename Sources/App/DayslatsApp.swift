import AppKit
import SwiftUI
import WidgetKit

final class AppModel: ObservableObject {
    @Published var events: [CountdownEvent] {
        didSet {
            guard events != oldValue else { return }
            registerUndo(from: oldValue)
            guard !Snapshot.isDemo else { return }
            scheduleSave()
        }
    }
    @Published var selection: CountdownEvent.ID?
    @Published var now = Date()
    /// The event being set up in the "New Event" sheet. Nothing is saved until it is added.
    @Published var draft: CountdownEvent?
    /// The event whose deletion is waiting for confirmation.
    @Published var pendingDelete: CountdownEvent.ID?
    /// Its name, kept so the dialog still reads right while it closes.
    private(set) var pendingDeleteTitle = ""
    /// Slots whose widget is out on the desktop or in Notification Centre.
    @Published var placedSlots: Set<Int> = []
    /// Bumped to hand keyboard focus back to the sidebar.
    @Published var sidebarFocusRequests = 0
    /// Bumped to put the cursor in the selected event's name.
    @Published var renameRequests = 0
    /// View > Hide Sidebar.
    @Published var sidebarHidden = false
    /// Something went wrong with the events file that the user should hear of.
    @Published var problem: StoreProblem?
    /// The window's undo manager, handed over by the window: Edit > Undo.
    weak var undoManager: UndoManager?

    enum StoreProblem: Equatable {
        /// The file could not be read. A copy was put next to it, unless that failed too.
        case unreadable(copy: URL?)
        case notSaved(String)
    }

    /// False while a file that could not be read has no copy: saving would
    /// destroy the only one.
    private var mayOverwriteFile = true
    private var saveFailed = false
    /// The last edit that can take more of the same into its undo step: a
    /// name being typed, a colour being dragged.
    private var lastEdit: (key: String, at: Date)?
    /// A "New Event" asked for while the window was closed; it opens with the window.
    private var newEventWaitingForWindow = false

    /// The slot the sheet offers the draft, fixed for as long as the sheet is up.
    private(set) var draftSlotOffer: Int?

    private var lastDraft = CountdownEvent()
    private var pendingSave: DispatchWorkItem?

    private var timer: Timer?

    init() {
        var loaded: [CountdownEvent] = []
        var found: StoreProblem?
        if Snapshot.isDemo {
            loaded = Snapshot.demoEvents
            if Snapshot.showsProblem {
                found = .unreadable(
                    copy: EventStore.fileURL.deletingLastPathComponent()
                        .appendingPathComponent("events-unreadable-2026-12-14T031500Z.json"))
            }
        } else {
            switch EventStore.read() {
            case .events(let saved):
                loaded = saved
            case .missing:
                loaded = [EventStore.sample]
                EventStore.save(loaded)
            case .unreadable:
                // Not taken for an empty list: the next save would write over
                // the events that are in there.
                let copy = EventStore.setAsideUnreadableFile()
                mayOverwriteFile = copy != nil
                found = .unreadable(copy: copy)
            }
        }
        events = loaded
        problem = found
        let sorted = EventStore.sorted(loaded, at: Date())
        selection = (Snapshot.selectIndex.flatMap { sorted.indices.contains($0) ? sorted[$0] : nil } ?? sorted.first)?.id
        newEventWaitingForWindow = Snapshot.opensNew
        let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        let center = NotificationCenter.default
        center.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.saveNow() }
        // Coming back to the app, say after dragging a widget out or after sleep.
        center.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.refresh() }
        refreshPlacements()
        Snapshot.scheduleIfRequested()
    }

    private func refresh() {
        now = Date()
        refreshPlacements()
    }

    /// Asks WidgetKit which slot widgets the user has placed.
    func refreshPlacements() {
        if Snapshot.isDemo {
            placedSlots = Snapshot.placedSlots
            return
        }
        WidgetCenter.shared.getCurrentConfigurations { [weak self] result in
            // On a failed query, keep what was known rather than forget placed widgets.
            guard let kinds = (try? result.get())?.map(\.kind) else { return }
            let prefix = "local.dayslats.slot"
            let slots = Set(kinds.compactMap { $0.hasPrefix(prefix) ? Int($0.dropFirst(prefix.count)) : nil })
            DispatchQueue.main.async {
                if self?.placedSlots != slots { self?.placedSlots = slots }
            }
        }
    }

    /// The window is up. A sheet has nothing to attach to before that.
    func windowAppeared() {
        mainWindowIsOpen = true
        guard newEventWaitingForWindow else { return }
        newEventWaitingForWindow = false
        DispatchQueue.main.async { [weak self] in self?.beginDraft() }
    }

    func windowClosed() { mainWindowIsOpen = false }

    /// True from the window appearing until it is closed. Minimising it or
    /// hiding the app leaves it open: bringing it back does not make it
    /// "appear" again.
    private var mainWindowIsOpen = false

    /// Typing a name or dragging in the colour picker changes the events many
    /// times a second, so writes to disk and widget reloads wait for a pause.
    private func scheduleSave() {
        pendingSave?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        pendingSave = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    private func saveNow() {
        guard pendingSave != nil else { return }
        pendingSave?.cancel()
        pendingSave = nil
        guard mayOverwriteFile else { return }
        if let error = EventStore.save(events) {
            // Said once, not after every edit, until a save works again.
            if !saveFailed { problem = .notSaved(error.localizedDescription) }
            saveFailed = true
            return
        }
        saveFailed = false
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: Undo

    /// Every change to the events can be undone: an edit, a delete, a widget
    /// given to another event. Changes are saved as they are made, so undo is
    /// the way back.
    private func registerUndo(from old: [CountdownEvent]) {
        guard let undoManager, !undoManager.isUndoing, !undoManager.isRedoing else { return }
        let (name, key) = Self.describe(from: old, to: events)
        let now = Date()
        // More of the same within a moment is one step, not one per keystroke.
        if let key, let last = lastEdit, last.key == key, now.timeIntervalSince(last.at) < 1.5 {
            lastEdit = (key, now)
            return
        }
        lastEdit = key.map { ($0, now) }
        undoManager.registerUndo(withTarget: self) { $0.restore(old, named: name) }
        undoManager.setActionName(name)
    }

    private func restore(_ old: [CountdownEvent], named name: String) {
        let current = events
        undoManager?.registerUndo(withTarget: self) { $0.restore(current, named: name) }
        undoManager?.setActionName(name)
        lastEdit = nil
        events = old
        // Shows what came back or changed, rather than leaving it off screen.
        let had = Dictionary(current.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        if let back = old.first(where: { had[$0.id] == nil }) {
            selection = back.id
        } else if let changed = old.first(where: { had[$0.id] != $0 && $0.id == selection })
            ?? old.first(where: { had[$0.id] != $0 }) {
            selection = changed.id
        }
        if let id = selection, !old.contains(where: { $0.id == id }) { selection = sortedEvents.first?.id }
    }

    /// The name of a change for the Edit menu, and for the kinds of change
    /// that come in bursts, a key that is the same all through one burst.
    private static func describe(
        from old: [CountdownEvent], to new: [CountdownEvent]
    ) -> (name: String, key: String?) {
        if new.count > old.count { return ("Add Event", nil) }
        if new.count < old.count { return ("Delete Event", nil) }
        let before = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let changed = new.filter { before[$0.id] != $0 }
        guard changed.count == 1, let now = changed.first, let was = before[now.id] else {
            return ("Change Widget", nil)
        }
        if was.title != now.title { return ("Rename", "title:\(now.id)") }
        if was.colorHex != now.colorHex { return ("Change Colour", "colour:\(now.id)") }
        if was.recurrence != now.recurrence { return ("Change Repeat", "repeat:\(now.id)") }
        if was.slot != now.slot { return ("Change Widget", nil) }
        if was.style != now.style { return ("Change Style", nil) }
        if was.symbol != now.symbol { return ("Change Icon", nil) }
        return ("Change Dates", nil)
    }

    func requestDelete(_ id: CountdownEvent.ID) {
        guard let event = events.first(where: { $0.id == id }) else { return }
        pendingDeleteTitle = event.displayTitle
        pendingDelete = id
    }

    /// Starts a new event from a menu: brings the window up first, because
    /// the sheet has nothing to attach to while the window is closed.
    func newEvent(openingWindow open: () -> Void) {
        let wasOpen = mainWindowIsOpen
        newEventWaitingForWindow = !wasOpen
        open()
        NSApp.activate(ignoringOtherApps: true)
        if wasOpen { beginDraft() }
    }

    /// ⌘⌫. In a text field it stays what it always is, delete to the start of
    /// the line; anywhere else in the window it asks to delete the event.
    /// Chosen from the menu with the pointer it always means the event: the
    /// menu item says "Delete Event", and must not eat the name instead.
    func deleteCommand() {
        let key = NSApp.keyWindow
        if NSApp.currentEvent?.type == .keyDown,
            let text = key?.firstResponder as? NSText, text.isEditable {
            text.doCommand(by: #selector(NSText.deleteToBeginningOfLine(_:)))
            return
        }
        // Not from a date popover, the colour panel or the New Event sheet.
        guard key?.canBecomeMain == true, draft == nil, let id = selection else { return }
        requestDelete(id)
    }

    func select(_ id: CountdownEvent.ID?) {
        withAnimation(.snappy(duration: 0.3)) { selection = id }
    }

    /// Moves the selection up or down the sidebar order.
    func moveSelection(by offset: Int) {
        let ids = sortedEvents.map(\.id)
        guard !ids.isEmpty else { return }
        let current = selection.flatMap { ids.firstIndex(of: $0) } ?? -1
        select(ids[min(ids.count - 1, max(0, current + offset))])
    }

    var sortedEvents: [CountdownEvent] { EventStore.sorted(events, at: now) }

    /// Opens the "New Event" sheet with a fresh draft in a colour not yet in use.
    func beginDraft() {
        guard draft == nil else { return }
        var event = CountdownEvent()
        event.title = ""
        let used = Set(events.map { $0.colorHex.uppercased() })
        let palette = Stock.all.map(\.hex)
        event.colorHex = palette.first { !used.contains($0) } ?? palette[events.count % palette.count]
        // Counted from this moment, so a new countdown starts with nothing used up.
        event.end = Calendar.current.date(byAdding: .month, value: 1, to: event.start) ?? event.end
        event.start = Date()
        if Snapshot.customRepeat { event.recurrence = Recurrence(every: 2, unit: .week) }
        draftSlotOffer = firstFreeSlot
        // The box starts ticked for the first widget of all, and where an
        // empty widget is already out to show the event. Otherwise it is left
        // to the user: there are only four slots, and ticking it every time
        // used them up on events nobody meant to put on the desktop.
        let first = !events.contains { $0.slot != nil }
        event.slot = draftSlotOffer.flatMap { first || placedSlots.contains($0) ? $0 : nil }
        lastDraft = event
        draft = event
    }

    func commitDraft() {
        guard var event = draft else { return }
        event.title = event.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !event.title.isEmpty else { return }
        lastDraft = event
        draft = nil
        if let slot = event.slot, occupant(of: slot) != nil { event.slot = firstFreeSlot }
        events.append(event)
        selection = event.id
    }

    /// Falls back to the last draft so the sheet keeps its content while closing.
    var draftBinding: Binding<CountdownEvent> {
        Binding(
            get: { self.draft ?? self.lastDraft },
            set: { if self.draft != nil { self.draft = $0; self.lastDraft = $0 } })
    }

    // MARK: Widget slots

    func occupant(of slot: Int) -> CountdownEvent? { events.first { $0.slot == slot } }

    /// A slot no event is using, preferring one whose widget is already placed.
    var firstFreeSlot: Int? {
        let free = (1...CountdownEvent.slotCount).filter { occupant(of: $0) == nil }
        return free.first { placedSlots.contains($0) } ?? free.first
    }

    var selectedEvent: CountdownEvent? { selection.flatMap { id in events.first { $0.id == id } } }

    /// A second event like this one, without its widget.
    func duplicate(_ id: CountdownEvent.ID) {
        guard var copy = events.first(where: { $0.id == id }) else { return }
        copy.id = UUID()
        copy.title = "\(copy.displayTitle) copy"
        copy.slot = nil
        events.append(copy)
        selection = copy.id
    }

    /// A click on a widget: shows the event the widget was showing.
    func open(_ link: URL) {
        guard let id = CountdownEvent.id(from: link), events.contains(where: { $0.id == id }) else { return }
        draft = nil
        pendingDelete = nil
        select(id)
        sidebarFocusRequests += 1
    }

    func delete(_ id: CountdownEvent.ID) {
        events.removeAll { $0.id == id }
        if selection == id { selection = sortedEvents.first?.id }
    }

    /// Gives a slot to one event and takes it away from whichever event had it.
    func assign(slot: Int?, to id: CountdownEvent.ID) {
        var copy = events
        for index in copy.indices {
            if copy[index].id == id {
                copy[index].slot = slot
            } else if slot != nil, copy[index].slot == slot {
                copy[index].slot = nil
            }
        }
        events = copy
    }

    func binding(for id: CountdownEvent.ID) -> Binding<CountdownEvent>? {
        guard events.contains(where: { $0.id == id }) else { return nil }
        return Binding(
            get: { (self.events.first { $0.id == id } ?? CountdownEvent()).resolved(at: self.now) },
            set: { updated in
                guard let index = self.events.firstIndex(where: { $0.id == id }) else { return }
                self.events[index] = self.events[index].saving(updated, at: self.now)
            })
    }
}

@main
struct DayslatsApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        Window("Dayslats", id: "main") {
            ContentView()
                .environmentObject(model)
                .frame(minWidth: 860, minHeight: 640)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 880, height: 780)
        .commands { EventCommands(model: model) }
    }
}

/// File > New Event (⌘N), an Event menu for the selected event, View > Hide
/// Sidebar and a Help item that leads somewhere.
struct EventCommands: Commands {
    @ObservedObject var model: AppModel
    @Environment(\.openWindow) private var openWindow

    static let help = URL(string: "https://github.com/stefankommm/dayslats#using-dayslats")!

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Event…") {
                model.newEvent { openWindow(id: "main") }
            }
            .keyboardShortcut("n")
        }
        CommandGroup(replacing: .sidebar) {
            Button(model.sidebarHidden ? "Show Sidebar" : "Hide Sidebar") {
                withAnimation(.snappy(duration: 0.25)) { model.sidebarHidden.toggle() }
            }
            .keyboardShortcut("s", modifiers: [.command, .control])
        }
        CommandMenu("Event") {
            let event = model.selectedEvent
            let idle = event == nil || model.draft != nil
            Button("Rename") { model.renameRequests += 1 }
                .disabled(idle)
            Button("Duplicate") { if let event { model.duplicate(event.id) } }
                .keyboardShortcut("d")
                .disabled(idle)
            Divider()
            if let event, event.slot != nil {
                Button("Unassign from Widget") { model.assign(slot: nil, to: event.id) }
                    .disabled(idle)
            } else {
                // With every slot taken, the window's button asks which to give up.
                Button("Set Up Widget") {
                    if let event, let free = model.firstFreeSlot { model.assign(slot: free, to: event.id) }
                }
                .disabled(idle || model.firstFreeSlot == nil)
            }
            Divider()
            Button("Delete Event…") { model.deleteCommand() }
                .keyboardShortcut(.delete)
                .disabled(idle)
        }
        CommandGroup(replacing: .help) {
            Button("Dayslats Help") { NSWorkspace.shared.open(Self.help) }
        }
    }
}

/// Development aid: `Dayslats --snapshot out.png [--dark]` opens the window with
/// demo events, writes a picture of it and quits. `Dayslats --demo` opens the
/// same demo events and stays open. Add `--select=N` to select the Nth event,
/// `--new` to show the New Event sheet, `--calendar` to open the end date's
/// calendar, `--slots` to open the slot picker, `--taken=N` to fill the first N
/// slots, `--placed` to act as if the Slot 1 widget were on the desktop,
/// `--due` to make the repeating demo event due today, `--custom` to have it
/// repeat every two weeks, `--problem` to show the alert for an unreadable
/// events file or `--focus` to draw the list as holding the keyboard. A
/// popover is a window of its own: add `--screen` to take the picture off the
/// screen, with the popover in it. Nothing is saved in either mode.
enum Snapshot {
    static let isDemo = path != nil || CommandLine.arguments.contains("--demo")

    /// `--calendar` opens the end date's calendar, to picture it.
    static let opensCalendar = isDemo && CommandLine.arguments.contains("--calendar")

    /// `--new` opens the New Event sheet.
    static let opensNew = isDemo && CommandLine.arguments.contains("--new")

    /// `--custom` gives the repeating demo event, and the draft in the New
    /// Event sheet, a custom repeat.
    static let customRepeat = isDemo && CommandLine.arguments.contains("--custom")

    /// `--problem` shows the alert for an events file that could not be read.
    static let showsProblem = isDemo && CommandLine.arguments.contains("--problem")

    /// `--focus` pictures the window as the one in front, keys going to the list.
    static let showsFocus = isDemo && CommandLine.arguments.contains("--focus")

    /// `--slots` opens the slot picker, to picture it.
    static let opensSlots = isDemo && CommandLine.arguments.contains("--slots")

    /// `--taken=N` gives the first N slots to demo events instead of only Slot 1.
    static let takenSlots: Int = {
        CommandLine.arguments.first { $0.hasPrefix("--taken=") }.flatMap { Int($0.dropFirst(8)) } ?? 1
    }()

    /// `--placed` pretends the Slot 1 widget is already on the desktop.
    static let placedSlots: Set<Int> = CommandLine.arguments.contains("--placed") ? [1] : []

    static let selectIndex: Int? = {
        // One word, "--select=3": AppKit takes a bare "3" for a file to open.
        CommandLine.arguments.first { $0.hasPrefix("--select=") }.flatMap { Int($0.dropFirst(9)) }
    }()

    static let path: String? = {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: "--snapshot"), index + 1 < args.count else { return nil }
        return args[index + 1]
    }()

    static var demoEvents: [CountdownEvent] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        func make(_ title: String, _ symbol: String, _ hex: String, _ style: CardStyle, left: Int, span: Int) -> CountdownEvent {
            var e = CountdownEvent()
            e.title = title; e.symbol = symbol; e.colorHex = hex; e.style = style
            e.end = cal.date(byAdding: .day, value: left, to: today)!
            e.start = cal.date(byAdding: .day, value: -span, to: e.end)!
            return e
        }
        var events = [
            make("Product launch", "flag.checkered", "#F5B700", .ring, left: 3, span: 30),
            make("Trip to Lisbon", "airplane", "#12735F", .gradient, left: 9, span: 60),
            make("New Year 2027", "sparkles", "#2346E8", .bar, left: 27, span: 365),
            make("Thesis deadline", "graduationcap.fill", "#F27B21", .dots, left: 42, span: 120),
            make("Birthday", "gift.fill", "#17171C", .number, left: 118, span: 365),
            make("Exam week", "book.fill", "#6B3FA0", .bar, left: -6, span: 4),
        ]
        events[4].recurrence = .yearly
        // Due on the first of the month and already past: it shows as the
        // round that ends on the first of next month.
        // `--due` makes it due today instead, to picture the end day.
        let first = CommandLine.arguments.contains("--due")
            ? today : cal.date(from: cal.dateComponents([.year, .month], from: today))!
        var rent = make("Rent", "banknote.fill", "#D43A8C", .gradient, left: 0, span: 0)
        rent.end = first
        rent.start = cal.date(byAdding: .month, value: -1, to: first)!
        // `--custom` has it repeat every two weeks, to picture a custom repeat.
        rent.recurrence = customRepeat ? Recurrence(every: 2, unit: .week) : .monthly
        events.append(rent)
        // Thesis deadline first, as in the README's pictures.
        for (slot, index) in [3, 1, 2, 4].prefix(takenSlots).enumerated() { events[index].slot = slot + 1 }
        return events
    }

    /// The main window's content with any open popover or sheet drawn over it,
    /// since each is a window of its own.
    private static func picture() -> NSBitmapImageRep? {
        guard let main = NSApp.windows.first(where: { $0.isVisible && $0.frame.width > 400 }),
            let content = main.contentView
        else { return nil }
        // The frame view, so the window's three buttons are in the picture.
        var layers = [(view: content.superview ?? content, frame: main.frame)]
        for window in NSApp.windows
        where window.isVisible && ("\(type(of: window))".contains("Popover") || window === main.attachedSheet) {
            if let view = window.contentView?.superview { layers.append((view, window.frame)) }
        }
        let canvas = layers[0].frame
        let scale = main.backingScaleFactor
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(canvas.width * scale), pixelsHigh: Int(canvas.height * scale),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return nil }
        // Sized before the context is made, so that drawing is in points.
        rep.size = canvas.size
        guard let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        for (index, layer) in layers.enumerated() {
            guard let piece = layer.view.bitmapImageRepForCachingDisplay(in: layer.view.bounds) else { continue }
            layer.view.cacheDisplay(in: layer.view.bounds, to: piece)
            if index > 0 {
                let shadow = NSShadow()
                shadow.shadowBlurRadius = 18
                shadow.shadowOffset = NSSize(width: 0, height: -6)
                shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
                shadow.set()
            }
            piece.draw(in: layer.frame.offsetBy(dx: -canvas.minX, dy: -canvas.minY))
        }
        NSGraphicsContext.restoreGraphicsState()
        return rep
    }

    /// `--screen` takes the picture off the screen instead, the only way to get
    /// a popover with its real shape and shadow. The window has to be in front.
    private static func photograph(to path: String) -> Bool {
        guard let main = NSApp.windows.first(where: { $0.isVisible && $0.frame.width > 400 }),
            let screen = NSScreen.screens.first
        else { return false }
        let frame = main.frame
        let capture = Process()
        capture.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        capture.arguments = [
            "-x", "-R",
            "\(Int(frame.minX)),\(Int(screen.frame.height - frame.maxY)),\(Int(frame.width)),\(Int(frame.height))",
            path,
        ]
        try? capture.run()
        capture.waitUntilExit()
        return capture.terminationStatus == 0
    }

    static func scheduleIfRequested() {
        if isDemo, CommandLine.arguments.contains("--dark") {
            DispatchQueue.main.async { NSApp.appearance = NSAppearance(named: .darkAqua) }
        }
        guard let path else { return }
        if CommandLine.arguments.contains("--screen") {
            DispatchQueue.main.async { NSApp.activate(ignoringOtherApps: true) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            if CommandLine.arguments.contains("--screen") { exit(photograph(to: path) ? 0 : 1) }
            guard let picture = picture() else { exit(1) }
            try? picture.representation(using: .png, properties: [:])?
                .write(to: URL(fileURLWithPath: path))
            exit(0)
        }
    }
}
