import AppKit
import SwiftUI
import WidgetKit

final class AppModel: ObservableObject {
    @Published var events: [CountdownEvent] {
        didSet {
            guard events != oldValue else { return }
            guard !isApplyingExternalUpdate else { return }
            history.record(from: oldValue, to: events)
            guard !Snapshot.isDemo else { return }
            scheduleSave()
        }
    }
    @Published var selection: CountdownEvent.ID? {
        didSet {
            // Kept for the next launch, which opens on the same event.
            guard selection != oldValue, !Snapshot.isolatesPreferences else { return }
            UserDefaults.standard.set(selection?.uuidString, forKey: Self.selectionKey)
        }
    }
    private static let selectionKey = "selectedEvent"
    @Published var now = Date()
    /// The event being set up in the "New Event" sheet. Nothing is saved until it is added.
    @Published var draft: CountdownEvent?
    /// The event whose deletion is waiting for confirmation.
    @Published var pendingDelete: CountdownEvent.ID?
    /// Its name, kept so the dialog still reads right while it closes.
    private(set) var pendingDeleteTitle = ""
    /// The event last deleted, kept so its studio still shows it while it fades out.
    private var lastDeleted: CountdownEvent?
    /// Slots whose widget is out on the desktop or in Notification Centre.
    @Published var placedSlots: Set<Int> = []
    /// Bumped to hand keyboard focus back to the sidebar.
    @Published var sidebarFocusRequests = 0
    /// Counted up to open the slot picker from the Event menu when every slot is taken.
    @Published var slotPickerRequests = 0
    /// Set with it, for a window that the request itself had to open: its
    /// studio is not there yet to hear the count change.
    var slotPickerPending = false
    /// What is typed for a custom repeat in the New Event sheet is not a
    /// count it can have: Add Event waits for one.
    @Published var draftRepeatRefused = false
    /// Bumped to put the cursor in the selected event's name.
    @Published var renameRequests = 0
    /// View > Hide Sidebar.
    @Published var sidebarHidden = false
    /// Something went wrong with the events file that the user should hear
    /// of: shown once, as an alert.
    @Published var problem: StoreProblem?
    /// A quiet, dismissible problem strip along the foot of the window.
    @Published var notice: Notice?
    /// Set for as long as changes are not reaching the disk, and shown in the
    /// window all that time: an alert, once dismissed, is forgotten.
    @Published private(set) var notSaving: NotSaving?

    enum StoreProblem: Equatable {
        /// The file could not be read. A copy was put next to it, unless that failed too.
        case unreadable(copy: URL?)
        case notSaved(String)
    }

    enum Notice: Equatable {
        /// One or more entries in events.json could not be decoded and were skipped.
        case skippedEvents(count: Int)
        /// A `dayslats://add` link had missing or invalid parameters.
        case invalidLink(String)
        /// An outside edit left events.json unreadable while the app was running.
        case unreadableUpdate
    }

    enum NotSaving: Equatable {
        /// The events file can be neither read nor copied aside, so it is
        /// left as it is.
        case fileKept
        /// The last write failed. The next change, or leaving the app, tries again.
        case failed
    }

    /// Edit > Undo. Told of every change to `events`.
    private(set) lazy var history = EventHistory(
        read: { [unowned self] in self.events },
        write: { [unowned self] old, current in self.restore(old, replacing: current) })
    /// A "New Event" asked for while the window was closed; it opens with the window.
    private var newEventWaitingForWindow = false

    /// The slot the sheet offers the draft, fixed for as long as the sheet is up.
    private(set) var draftSlotOffer: Int?

    private var lastDraft = CountdownEvent()
    private var pendingSave: DispatchWorkItem?
    /// True from a change until it is on disk. A failed write leaves it set,
    /// so leaving or quitting the app tries again.
    private var unsaved = false
    /// False while the events file is one that could not be read and could
    /// not be copied aside: writing would destroy the only copy.
    private var canSave = true
    /// True from a failed write until one works: the failure is said once.
    private var saveFailed = false

    /// Events as of the last disk read or save, used as the 3-way merge base
    /// when an outside edit arrives while in-app edits are unsaved.
    private var lastSyncedEvents: [CountdownEvent] = []
    /// Raw file bytes last read from or written to disk, so the watcher ignores
    /// our own saves and duplicate notifications.
    private var lastSeenFileData: Data?
    /// Raw file bytes for which a skipped-events banner has already been shown.
    private var lastReportedSkippedData: Data?
    /// True while applying a disk merge to `events`, so `didSet` neither records
    /// a spurious Undo step nor schedules a write-back.
    private var isApplyingExternalUpdate = false
    private var fileWatcher: FileWatcher?
    private var pendingExternalRetry: DispatchWorkItem?
    /// Count of widget timeline reloads triggered by this model (checked by tests).
    private(set) var widgetReloadCount = 0
    /// True while changes wait to be written to disk.
    var hasUnsavedChanges: Bool { unsaved }

    private var timer: Timer?
    private var placementWatch: Timer?

    init() {
        var loaded: [CountdownEvent] = []
        var found: StoreProblem?
        var initialNotice: Notice?
        if Snapshot.isDemo {
            loaded = Snapshot.demoEvents
            if Snapshot.showsProblem {
                found = .unreadable(
                    copy: EventStore.fileURL.deletingLastPathComponent()
                        .appendingPathComponent("events-unreadable-2026-12-14T031500.json"))
            }
        } else {
            do {
                if let (result, data) = try EventStore.readDetailed() {
                    loaded = result.events
                    lastSyncedEvents = result.events
                    lastSeenFileData = data
                    if result.skipped > 0 {
                        initialNotice = .skippedEvents(count: result.skipped)
                        lastReportedSkippedData = data
                    }
                    // Write back only to fill missing IDs (and never drop skipped entries on read).
                    if result.filledMissingIDs && result.skipped == 0 {
                        unsaved = true
                    }
                } else {
                    // No file yet: the first launch.
                    loaded = [EventStore.sample]
                    lastSyncedEvents = []
                    unsaved = true
                }
            } catch {
                // Not taken for an empty list. A save would write over a file
                // that may still be mended: only once a copy of it is safely
                // next to it.
                let copy = EventStore.keepUnreadableFile()
                canSave = copy != nil
                found = .unreadable(copy: copy)
            }
        }
        events = loaded
        problem = found
        notice = initialNotice
        if !canSave { notSaving = .fileKept }
        let sorted = EventStore.sorted(loaded, at: Date())
        // The event that was open last time, if it is still there.
        let last = Snapshot.isolatesPreferences ? nil : UserDefaults.standard.string(forKey: Self.selectionKey)
            .flatMap { id in sorted.first { $0.id.uuidString == id } }
        selection = (Snapshot.selectIndex.flatMap { sorted.indices.contains($0) ? sorted[$0] : nil }
            ?? last ?? sorted.first)?.id
        newEventWaitingForWindow = Snapshot.opensNew
        if !Snapshot.isHeadlessTest {
            let center = NotificationCenter.default
            center.addObserver(
                forName: NSApplication.didChangeOcclusionStateNotification, object: nil, queue: .main
            ) { [weak self] _ in self?.syncClock() }
            center.addObserver(
                forName: NSApplication.willTerminateNotification, object: nil, queue: .main
            ) { [weak self] _ in self?.saveNow() }
            center.addObserver(
                forName: NSApplication.didResignActiveNotification, object: nil, queue: .main
            ) { [weak self] _ in self?.saveNow() }
            // Coming back to the app, say after dragging a widget out or after sleep.
            center.addObserver(
                forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
            ) { [weak self] _ in self?.refresh() }
            refreshPlacements()
            restartWidgetsAfterUpdate()
            Preferences.shared.applyAtLaunch()
            Snapshot.scheduleIfRequested()
        }
        if !Snapshot.isDemo {
            let watcher = FileWatcher(url: EventStore.fileURL) { [weak self] in
                self?.handleExternalFileChange(allowRetry: true)
            }
            watcher.start()
            fileWatcher = watcher
        }
        if unsaved {
            // The first launch's sample event, or generated UUIDs for events missing ids.
            saveNow()
        } else if !Snapshot.isDemo, !loaded.isEmpty {
            // A widget that last found no events is not asking again by itself.
            reloadWidgets()
        }
        if let initialURL = Snapshot.initialURL {
            open(initialURL)
        }
    }

    deinit {
        pendingSave?.cancel()
        pendingExternalRetry?.cancel()
        fileWatcher?.stop()
    }

    private func reloadWidgets() {
        widgetReloadCount += 1
        guard !Snapshot.isolatesPreferences else { return }
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Replacing the app leaves the old copy's widget process running, and the
    /// system discards what that process draws because its version no longer
    /// matches the app on disk: placed widgets freeze, and one that is added
    /// or resized stays blank. So the first launch of a new copy stops the old
    /// process; the system starts the new one when it next needs a widget.
    private func restartWidgetsAfterUpdate() {
        guard !Snapshot.isolatesPreferences, let executable = Bundle.main.executableURL,
              let modified = try? executable.resourceValues(forKeys: [.contentModificationDateKey])
                  .contentModificationDate
        else { return }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        let stamp = "\(version) \(modified.timeIntervalSince1970)"
        let key = "widgetsRestartedFor"
        guard UserDefaults.standard.string(forKey: key) != stamp else { return }
        let pkill = Process()
        pkill.executableURL = URL(fileURLWithPath: "/usr/bin/pkill")
        pkill.arguments = ["-U", String(getuid()), "-x", "DayslatsWidget"]
        // No widget process running is fine: there is nothing stale to stop.
        guard (try? pkill.run()) != nil else { return }
        pkill.waitUntilExit()
        UserDefaults.standard.set(stamp, forKey: key)
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func refresh() {
        now = Date()
        refreshPlacements()
    }

    /// Runs the minute clock only while the window can be seen. Closed,
    /// minimised, hidden or covered by other windows, there is nothing to
    /// redraw, and the app sleeps until it is looked at again.
    private func syncClock() {
        let onShow = mainWindowIsOpen && NSApplication.shared.occlusionState.contains(.visible)
        if onShow, timer == nil {
            refresh()
            // Only the time: which widgets are placed is asked on coming into
            // view and on coming back to the app, not every minute.
            // The placements too: a widget dragged out beside the open
            // window gets its tick without a click on the app.
            let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in self?.now = Date() }
            // While a slot waits for its widget, look for it every few
            // seconds: dragged out beside the open window, it gets its tick
            // without a click on the app.
            // After ten minutes in view it stops looking; coming back to the
            // app or to the window asks again.
            var looks = 0
            let watch = Timer(timeInterval: 4, repeats: true) { [weak self] _ in
                looks += 1
                guard looks <= 150 else { return }
                guard let self, self.events.contains(where: { event in
                    event.slot.map { !self.placedSlots.contains($0) } ?? false
                }) else { return }
                self.refreshPlacements()
            }
            watch.tolerance = 1
            RunLoop.main.add(watch, forMode: .common)
            placementWatch = watch
            // Lets macOS fire it together with other timers instead of waking for this one.
            timer.tolerance = 5
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        } else if !onShow, timer != nil {
            timer?.invalidate()
            timer = nil
            placementWatch?.invalidate()
            placementWatch = nil
        }
    }

    /// Asks WidgetKit which slot widgets the user has placed.
    func refreshPlacements() {
        if Snapshot.isDemo || Snapshot.path != nil {
            placedSlots = Snapshot.placedSlots
            return
        }
        guard !Snapshot.isHeadlessTest, !EventStore.usesCustomFile else { return }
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
        syncClock()
        guard newEventWaitingForWindow else { return }
        newEventWaitingForWindow = false
        DispatchQueue.main.async { [weak self] in self?.beginDraft() }
    }

    func windowClosed() {
        mainWindowIsOpen = false
        syncClock()
    }

    /// True from the window appearing until it is closed. Minimising it or
    /// hiding the app leaves it open: bringing it back does not make it
    /// "appear" again.
    private var mainWindowIsOpen = false

    /// Typing a name or dragging in the colour picker changes the events many
    /// times a second, so writes to disk and widget reloads wait for a pause:
    /// long enough that a name typed with ordinary pauses is one reload, not
    /// one per word. Leaving the app saves at once, so a widget on the desktop
    /// is never behind when it is looked at.
    private func scheduleSave() {
        unsaved = true
        pendingSave?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        pendingSave = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }

    func saveNow() {
        pendingSave?.cancel()
        pendingSave = nil
        guard unsaved, canSave else { return }
        switch EventStore.saveReturningData(events) {
        case .failure(let error):
            // `unsaved` stays set, so the next change, leaving the app or
            // quitting it tries again. Said once, not after every try.
            if !saveFailed { problem = .notSaved(error.localizedDescription) }
            saveFailed = true
            notSaving = .failed
            return
        case .success(let data):
            lastSeenFileData = data
            lastSyncedEvents = events
            fileWatcher?.refreshFileWatch()
            saveFailed = false
            notSaving = nil
            unsaved = false
            reloadWidgets()
        }
    }

    /// Reads outside changes to `events.json` and merges them into the model.
    ///
    /// Merge rule: outside changes win for every event the app has not touched
    /// since the last save; unsaved in-app edits (additions, changes or
    /// deletions) win for events the app has touched.
    func handleExternalFileChange(allowRetry: Bool) {
        guard !Snapshot.isDemo else { return }
        pendingExternalRetry?.cancel()
        pendingExternalRetry = nil

        let rawData: Data
        do {
            rawData = try Data(contentsOf: EventStore.fileURL)
        } catch {
            return
        }

        // Ignore our own saves and duplicate/metadata-only watcher notifications.
        if rawData == lastSeenFileData { return }

        let result: EventStore.ReadResult
        do {
            result = try EventStore.decode(rawData)
        } catch {
            // An outside writer may have truncated the file and not finished writing yet.
            if allowRetry {
                let work = DispatchWorkItem { [weak self] in
                    self?.handleExternalFileChange(allowRetry: false)
                }
                pendingExternalRetry = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
                return
            }
            lastSeenFileData = rawData
            if notice != .unreadableUpdate { notice = .unreadableUpdate }
            return
        }

        lastSeenFileData = rawData

        if notSaving == .fileKept {
            canSave = true
            notSaving = nil
            if case .unreadable = problem { problem = nil }
        }

        if result.skipped > 0 {
            if lastReportedSkippedData != rawData {
                lastReportedSkippedData = rawData
                notice = .skippedEvents(count: result.skipped)
            }
        } else {
            lastReportedSkippedData = nil
            if case .skippedEvents = notice { notice = nil }
            if case .unreadableUpdate = notice { notice = nil }
        }

        let hadUnsavedLocalEdits = unsaved
        let previousEvents = events
        let merged = hadUnsavedLocalEdits
            ? EventStore.merge(base: lastSyncedEvents, local: events, disk: result.events)
            : result.events
        lastSyncedEvents = result.events

        if merged != previousEvents {
            isApplyingExternalUpdate = true
            withAnimation(Motion.settle) {
                events = merged
                reconcileSelection(previous: previousEvents, current: merged)
            }
            isApplyingExternalUpdate = false
            if let id = pendingDelete, !merged.contains(where: { $0.id == id }) {
                pendingDelete = nil
            }
            if !hadUnsavedLocalEdits {
                history.forget()
            }
        }

        if hadUnsavedLocalEdits {
            // Pending debounced save will persist the merged list. Reload widgets
            // now so the outside change already on disk shows up right away.
            reloadWidgets()
        } else if result.filledMissingIDs && result.skipped == 0 {
            unsaved = true
            saveNow()
        } else {
            reloadWidgets()
        }
    }

    private func reconcileSelection(previous: [CountdownEvent], current: [CountdownEvent]) {
        if let id = selection, current.contains(where: { $0.id == id }) { return }
        let oldIDs = Set(previous.map(\.id))
        if let added = current.first(where: { !oldIDs.contains($0.id) }) {
            selection = added.id
        } else {
            selection = sortedEvents.first?.id
        }
    }

    /// Tries again to copy aside an events file that could be neither read
    /// nor copied: the disk may have been full, or the folder locked. Saving
    /// starts once a copy of whatever is there is safe, or the file is gone.
    ///
    /// A file that could not be read for want of permission can be read once
    /// that is put right, and then it is the list: saved over, the events in
    /// it would be left only in a copy named as unreadable. What was changed
    /// in the window meanwhile was never saved, as the strip said.
    func retryKeepingFile() {
        guard notSaving == .fileKept else { return }
        // Nil both for a file that still cannot be read and for none at all.
        if let (result, data) = try? EventStore.readDetailed() {
            let stored = result.events
            lastSeenFileData = data
            lastSyncedEvents = stored
            if result.skipped > 0 {
                lastReportedSkippedData = data
                notice = .skippedEvents(count: result.skipped)
            } else {
                lastReportedSkippedData = nil
                if case .skippedEvents = notice { notice = nil }
                if case .unreadableUpdate = notice { notice = nil }
            }
            isApplyingExternalUpdate = true
            withAnimation(Motion.settle) {
                events = stored
                if !stored.contains(where: { $0.id == selection }) { selection = sortedEvents.first?.id }
            }
            isApplyingExternalUpdate = false
            pendingDelete = nil
            // Undo would put back the list the window had, over the file's.
            history.forget()
            pendingSave?.cancel()
            unsaved = false
            canSave = true
            notSaving = nil
            if result.filledMissingIDs && result.skipped == 0 {
                unsaved = true
                saveNow()
            } else {
                reloadWidgets()
            }
            return
        }
        if FileManager.default.fileExists(atPath: EventStore.fileURL.path),
            EventStore.keepUnreadableFile() == nil {
            // Still no copy: the strip stays, and says so the only way it can.
            NSSound.beep()
            return
        }
        canSave = true
        notSaving = nil
        saveNow()
    }

    // MARK: Undo

    /// The window's undo manager: Edit > Undo.
    func use(_ undoManager: UndoManager?) { history.undoManager = undoManager }

    /// Undo or redo putting a list of events back.
    private func restore(_ old: [CountdownEvent], replacing current: [CountdownEvent]) {
        withAnimation(Motion.settle) {
            events = old
            // Shows what came back or changed, rather than leaving it off screen.
            if let id = EventHistory.eventToShow(in: old, replacing: current, selection: selection) {
                selection = id
            }
            if let id = selection, !old.contains(where: { $0.id == id }) { selection = sortedEvents.first?.id }
        }
        // A delete dialog for an event that is no longer there has nothing to ask.
        if let id = pendingDelete, !old.contains(where: { $0.id == id }) { pendingDelete = nil }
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
        // Not from a date popover, the colour panel, the New Event sheet or Settings.
        guard key?.canBecomeMain == true, key?.isSettings != true, draft == nil, let id = selection
        else { return }
        requestDelete(id)
    }

    /// Handles `dayslats://event/<id>` (widget clicks) and
    /// `dayslats://add?title=…&date=YYYY-MM-DD…` (adding a countdown from a
    /// script or agent). Never activates the app, so `open -g` keeps focus where
    /// the user is working.
    func open(_ link: URL) {
        if AddLink.isAddURL(link) {
            openAddLink(link)
            return
        }
        guard let id = CountdownEvent.id(from: link), events.contains(where: { $0.id == id }) else { return }
        draft = nil
        pendingDelete = nil
        select(id)
        sidebarFocusRequests += 1
    }

    @discardableResult
    func openAddLink(_ link: URL) -> Bool {
        let used = Set(events.map { $0.colorHex.uppercased() })
        let palette = Stock.all.map(\.hex)
        let defaultColor = palette.first { !used.contains($0) } ?? palette[events.count % palette.count]
        let outcome = AddLink.parse(
            link,
            defaultColorHex: defaultColor,
            defaultStyle: Preferences.shared.newEventStyle,
            validSymbol: { NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil },
            now: Date()
        )
        switch outcome {
        case .invalid(let message):
            notice = .invalidLink(message)
            return false
        case .event(let event):
            draft = nil
            pendingDelete = nil
            if case .invalidLink = notice { notice = nil }
            withAnimation(Motion.settle) {
                events.append(event)
                selection = event.id
            }
            sidebarFocusRequests += 1
            if !Snapshot.isDemo {
                saveNow()
            }
            return true
        }
    }

    func select(_ id: CountdownEvent.ID?) {
        withAnimation(Motion.settle) { selection = id }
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
        event.style = Preferences.shared.newEventStyle
        // Counted from this moment, so a new countdown starts with nothing used up.
        event.end = Calendar.current.date(byAdding: .month, value: 1, to: event.start) ?? event.end
        event.start = Date()
        if Snapshot.customRepeat { event.recurrence = Recurrence(every: 2, unit: .week) }
        draftSlotOffer = firstFreeSlot
        draftRepeatRefused = false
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
        guard !event.title.isEmpty, !draftRepeatRefused else { return }
        lastDraft = event
        draft = nil
        if let slot = event.slot, occupant(of: slot) != nil { event.slot = firstFreeSlot }
        // The new row slides into its place in the list as the sheet leaves.
        withAnimation(Motion.settle) {
            events.append(event)
            selection = event.id
        }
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
        copy.title = String(localized: "\(copy.displayTitle) copy")
        copy.slot = nil
        // The new row slides into its place in the list.
        withAnimation(Motion.settle) {
            events.append(copy)
            selection = copy.id
        }
    }

    func delete(_ id: CountdownEvent.ID) {
        lastDeleted = events.first { $0.id == id }
        withAnimation(Motion.settle) {
            events.removeAll { $0.id == id }
            if selection == id { selection = sortedEvents.first?.id }
        }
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
            get: {
                let gone = self.lastDeleted.flatMap { $0.id == id ? $0 : nil }
                let event = self.events.first { $0.id == id } ?? gone ?? CountdownEvent()
                return event.resolved(at: self.now)
            },
            set: { updated in
                guard let index = self.events.firstIndex(where: { $0.id == id }) else { return }
                self.events[index] = self.events[index].saving(updated, at: self.now)
            })
    }
}

@main
struct DayslatsEntryPoint {
    static func main() {
        if Snapshot.isHeadlessTest {
            HeadlessTest.run()
            return
        }
        DayslatsApp.main()
    }
}

struct DayslatsApp: App {
    @StateObject private var model = AppModel()

    init() { Snapshot.stayBehind() }

    var body: some Scene {
        Window("Dayslats", id: "main") {
            ContentView()
                .environmentObject(model)
                .frame(minWidth: 860, minHeight: 640)
                // A click on a widget.
                .onOpenURL { model.open($0) }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 880, height: 780)
        .commands { EventCommands(model: model) }

        // Brings the Settings… item (⌘,) to the app menu with it.
        Settings { SettingsView() }
    }
}

extension NSWindow {
    /// True for the window SwiftUI makes for the `Settings` scene.
    var isSettings: Bool { identifier?.rawValue.contains("Settings") == true }
}

/// File > New Event (⌘N), an Event menu for the selected event, View > Hide
/// Sidebar, the app menu's About item with the credits, and a Help menu that
/// leads to the project instead of to a help book the app does not have.
struct EventCommands: Commands {
    @ObservedObject var model: AppModel
    @Environment(\.openWindow) private var openWindow

    static let help = URL(string: "https://github.com/stefankommm/dayslats#using-dayslats")!
    /// What to do with the copy kept of an events file that could not be read.
    static let restoreHelp = URL(
        string: "https://github.com/stefankommm/dayslats#if-dayslats-could-not-read-your-events")!
    /// Where the steps to place a widget are, and what to do when the widget
    /// gallery has no Dayslats in it.
    static let widgetsHelp = URL(string: "https://github.com/stefankommm/dayslats#if-dayslats-is-missing-from-the-widget-gallery")!

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Event…") {
                model.newEvent { openWindow(id: "main") }
            }
            .keyboardShortcut("n")
        }
        CommandGroup(replacing: .sidebar) {
            Button(model.sidebarHidden ? "Show Sidebar" : "Hide Sidebar") {
                withAnimation(Motion.settle) { model.sidebarHidden.toggle() }
            }
            .keyboardShortcut("s", modifiers: [.command, .control])
        }
        CommandMenu("Event") {
            let event = model.selectedEvent
            // Not while the New Event sheet or the delete dialog is up.
            let idle = event == nil || model.draft != nil || model.pendingDelete != nil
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
                // With every slot taken it asks which to give up, as the
                // window's button does, and says so with its dots.
                Button(model.firstFreeSlot == nil ? "Set Up Widget…" : "Set Up Widget") {
                    guard let event else { return }
                    if let free = model.firstFreeSlot {
                        model.assign(slot: free, to: event.id)
                    } else {
                        openWindow(id: "main")
                        model.slotPickerPending = true
                        model.slotPickerRequests += 1
                    }
                }
                .disabled(idle)
            }
            Divider()
            Button("Delete Event…") { model.deleteCommand() }
                .keyboardShortcut(.delete)
                .disabled(idle)
        }
        CommandGroup(replacing: .appInfo) {
            Button("About Dayslats") { About.show() }
        }
        CommandGroup(replacing: .help) {
            Button("Dayslats Help") { NSWorkspace.shared.open(Self.help) }
                .keyboardShortcut("?")
            Divider()
            Button("Dayslats on GitHub") { NSWorkspace.shared.open(About.repository) }
            Button("Report an Issue") { NSWorkspace.shared.open(About.issues) }
        }
    }
}

/// Development aid: `Dayslats --snapshot out.png [--dark]` opens the window with
/// demo events, writes a picture of it and quits. `Dayslats --demo` opens the
/// same demo events and stays open. Add `--select=N` to select the Nth event,
/// `--new` to show the New Event sheet, `--calendar` to open the end date's
/// calendar, `--slots` to open the slot picker, `--taken=N` to fill the first N
/// slots, `--placed` to act as if the Slot 1 widget were on the desktop
/// (`--placed=1,3` for the widgets of other slots), `--due` to make the
/// repeating demo event due today, `--custom` to have it repeat every two
/// weeks, `--problem` to show the alert for an unreadable events file or
/// `--focus` to draw the list as holding the keyboard, `--empty` to show the
/// window with no events. `--contrast` outlines
/// the controls as Increase Contrast does. `--settings` pictures the Settings
/// window and `--about` the About panel instead of the main window. A
/// popover is a window of its own: add `--screen` to take the picture off the
/// screen, with the popover in it. Nothing is saved in either mode.
enum Snapshot {
    /// `--headless-test` runs `AppModel` on `RunLoop.main` with no window or
    /// Dock presence, for automated tests against a temporary events file.
    static let isHeadlessTest = CommandLine.arguments.contains("--headless-test")

    /// `--from-file` lets `--snapshot` render a real temporary events file
    /// (requires `DAYSLATS_EVENTS_FILE` or `DAYSLATS_EVENTS`).
    static let usesEventsFile = CommandLine.arguments.contains("--from-file") && EventStore.usesCustomFile

    static let isDemo = (!usesEventsFile && path != nil) || CommandLine.arguments.contains("--demo")

    /// True when the run must not touch real UserDefaults or the installed widget process.
    static let isolatesPreferences = isDemo || isHeadlessTest || EventStore.usesCustomFile

    /// `--open-url=<dayslats://...>` delivers a URL right after launch, for
    /// picturing or testing URL handling without invoking `open`.
    static let initialURL: URL? = {
        CommandLine.arguments.first { $0.hasPrefix("--open-url=") }
            .flatMap { URL(string: String($0.dropFirst(11))) }
    }()

    /// `--calendar` opens the end date's calendar, to picture it.
    static let opensCalendar = isDemo && CommandLine.arguments.contains("--calendar")

    /// `--new` opens the New Event sheet.
    static let opensNew = isDemo && CommandLine.arguments.contains("--new")

    /// `--custom` gives the repeating demo event, and the draft in the New
    /// Event sheet, a custom repeat.
    static let customRepeat = isDemo && CommandLine.arguments.contains("--custom")

    /// `--contrast` outlines the controls as Increase Contrast does.
    static let contrast = isDemo && CommandLine.arguments.contains("--contrast")

    /// `--problem` shows the alert for an events file that could not be read.
    static let showsProblem = isDemo && CommandLine.arguments.contains("--problem")

    /// `--focus` pictures the window as the one in front, keys going to the list.
    static let showsFocus = isDemo && CommandLine.arguments.contains("--focus")

    /// `--settings` opens the Settings window, to picture it.
    static let opensSettings = isDemo && CommandLine.arguments.contains("--settings")

    /// `--about` opens the About panel, to picture it.
    static let opensAbout = isDemo && CommandLine.arguments.contains("--about")

    /// The window to take the picture of: the main one, unless Settings or
    /// the About panel was asked for.
    private static var subject: NSWindow? {
        let visible = NSApp.windows.filter(\.isVisible)
        if opensSettings { return visible.first(where: \.isSettings) }
        if opensAbout { return visible.first { $0 is NSPanel } }
        return visible.first { $0.frame.width > 400 }
    }

    /// `--slots` opens the slot picker, to picture it.
    static let opensSlots = isDemo && CommandLine.arguments.contains("--slots")

    /// `--taken=N` gives the first N slots to demo events instead of only Slot 1.
    static let takenSlots: Int = {
        CommandLine.arguments.first { $0.hasPrefix("--taken=") }.flatMap { Int($0.dropFirst(8)) } ?? 1
    }()

    /// `--placed` pretends the Slot 1 widget is already on the desktop, and
    /// `--placed=1,3` the widgets of those slots.
    static let placedSlots: Set<Int> = {
        if CommandLine.arguments.contains("--placed") { return [1] }
        let list = CommandLine.arguments.first { $0.hasPrefix("--placed=") }?.dropFirst(9) ?? ""
        return Set(list.split(separator: ",").compactMap { Int($0) })
    }()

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
        // `--empty` pictures the window with no events at all.
        if CommandLine.arguments.contains("--empty") { return [] }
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
        guard let main = subject, let content = main.contentView else { return nil }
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
        guard let main = subject, let screen = NSScreen.screens.first else { return false }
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

    /// The picture is drawn from the views, not taken off the screen, so
    /// nothing has to be seen while it is made: every window, sheet and
    /// popover is see-through from the moment it exists, and the app stays out
    /// of the Dock and behind whatever is in front.
    /// Called before the app has launched. An app comes to the front as it
    /// launches, and one that only later turns out to be taking a picture
    /// has by then had the keyboard for a second. Out of the Dock from the
    /// very start, it never comes forward at all.
    static func stayBehind() {
        guard path != nil, !CommandLine.arguments.contains("--screen") else { return }
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    private static func hideWindows() {
        NSApplication.shared.setActivationPolicy(.accessory)
        let hide: (Notification) -> Void = { note in
            guard let window = note.object as? NSWindow, window.alphaValue != 0 else { return }
            window.alphaValue = 0
            window.ignoresMouseEvents = true
        }
        for name in [
            NSWindow.didUpdateNotification, NSWindow.didBecomeKeyNotification,
            NSWindow.didBecomeMainNotification, NSWindow.didChangeOcclusionStateNotification,
            NSWindow.didResizeNotification, NSWindow.didMoveNotification,
        ] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil, using: hide)
        }
    }

    static func scheduleIfRequested() {
        if (isDemo || path != nil), CommandLine.arguments.contains("--dark") {
            DispatchQueue.main.async { NSApp.appearance = NSAppearance(named: .darkAqua) }
        }
        guard let path else { return }
        if CommandLine.arguments.contains("--screen") {
            DispatchQueue.main.async { NSApp.activate(ignoringOtherApps: true) }
        } else {
            hideWindows()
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

/// Headless, windowless test driver (`--headless-test`). Requires
/// `DAYSLATS_EVENTS_FILE` (or `DAYSLATS_EVENTS`) so it can never touch the
/// user's real events file, creates no window and never takes focus.
///
/// Reads line commands from stdin (`STATE`, `WAIT <ms>`, `EDIT <index> <title>`,
/// `ADD_LOCAL <title>`, `DELETE_LOCAL <index>`, `SAVE`, `URL <url>`,
/// `DISMISS_NOTICE`, `QUIT`) and writes one JSON line per state snapshot to stdout.
enum HeadlessTest {
    private struct SnapshotLine: Encodable {
        struct EventInfo: Encodable {
            let id: String
            let title: String
            let symbol: String
            let style: String
            let colorHex: String
            let start: String
            let end: String
            let slot: Int?
            let repeatPhrase: String?
        }
        let tag: String
        let events: [EventInfo]
        let selection: String?
        let notice: String?
        let unsaved: Bool
        let widgetReloads: Int
    }

    static func run() {
        guard EventStore.usesCustomFile else {
            FileHandle.standardError.write(
                Data("error: --headless-test requires DAYSLATS_EVENTS_FILE to be set\n".utf8))
            exit(2)
        }
        // Keep stderr/stdout unbuffered for line-by-line test scripts.
        setbuf(stdout, nil)
        let model = AppModel()
        emit(tag: "READY", model: model)

        let reader = Thread {
            while let line = readLine(strippingNewline: true) {
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.isEmpty { continue }
                let done = DispatchSemaphore(value: 0)
                DispatchQueue.main.async {
                    handle(command: trimmed, model: model) {
                        done.signal()
                    }
                }
                done.wait()
            }
            DispatchQueue.main.async {
                model.saveNow()
                emit(tag: "BYE", model: model)
                exit(0)
            }
        }
        reader.start()
        RunLoop.main.run()
    }

    private static func handle(command: String, model: AppModel, done: @escaping () -> Void) {
        if command == "STATE" {
            emit(tag: "STATE", model: model)
            done()
        } else if command == "SAVE" {
            model.saveNow()
            emit(tag: "SAVED", model: model)
            done()
        } else if command == "DISMISS_NOTICE" {
            model.notice = nil
            emit(tag: "DISMISSED", model: model)
            done()
        } else if command == "QUIT" {
            emit(tag: "BYE", model: model)
            exit(0)
        } else if command.hasPrefix("WAIT ") {
            let ms = Int(command.dropFirst(5).trimmingCharacters(in: .whitespaces)) ?? 200
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(ms)) {
                emit(tag: "STATE", model: model)
                done()
            }
        } else if command.hasPrefix("EDIT ") {
            let rest = command.dropFirst(5)
            let parts = rest.split(separator: " ", maxSplits: 1)
            if parts.count == 2, let idx = Int(parts[0]), model.events.indices.contains(idx) {
                model.events[idx].title = String(parts[1])
            }
            emit(tag: "EDITED", model: model)
            done()
        } else if command.hasPrefix("ADD_LOCAL ") {
            var event = CountdownEvent()
            event.title = String(command.dropFirst(10))
            model.events.append(event)
            model.selection = event.id
            emit(tag: "ADDED", model: model)
            done()
        } else if command.hasPrefix("DELETE_LOCAL ") {
            if let idx = Int(command.dropFirst(13).trimmingCharacters(in: .whitespaces)),
               model.events.indices.contains(idx) {
                model.delete(model.events[idx].id)
            }
            emit(tag: "DELETED", model: model)
            done()
        } else if command.hasPrefix("URL ") {
            let raw = String(command.dropFirst(4))
            if let url = URL(string: raw) {
                model.open(url)
            } else {
                model.notice = .invalidLink("Malformed URL.")
            }
            emit(tag: "URL", model: model)
            done()
        } else {
            emit(tag: "UNKNOWN", model: model)
            done()
        }
    }

    private static func emit(tag: String, model: AppModel) {
        let iso = ISO8601DateFormatter()
        let noticeText: String? = model.notice.map {
            switch $0 {
            case .skippedEvents(let count): return "skipped:\(count)"
            case .invalidLink(let msg): return "invalidLink:\(msg)"
            case .unreadableUpdate: return "unreadableUpdate"
            }
        }
        let payload = SnapshotLine(
            tag: tag,
            events: model.events.map {
                .init(
                    id: $0.id.uuidString,
                    title: $0.title,
                    symbol: $0.symbol,
                    style: $0.style.rawValue,
                    colorHex: $0.colorHex,
                    start: iso.string(from: $0.start),
                    end: iso.string(from: $0.end),
                    slot: $0.slot,
                    repeatPhrase: $0.recurrence?.phrase
                )
            },
            selection: model.selection?.uuidString,
            notice: noticeText,
            unsaved: model.hasUnsavedChanges,
            widgetReloads: model.widgetReloadCount
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        if let data = try? encoder.encode(payload), let text = String(data: data, encoding: .utf8) {
            print(text)
        }
    }
}
