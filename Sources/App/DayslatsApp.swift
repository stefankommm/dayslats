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
    @Published var selection: CountdownEvent.ID?
    var showsTimeAhead: Bool { selection == nil && !events.isEmpty }
    @Published var now = Snapshot.clock
    /// The event being set up in the "New Event" sheet. Nothing is saved until it is added.
    @Published var draft: CountdownEvent?
    /// The count-up in the Start Over sheet, including when opened from a different row.
    @Published var restarting: CountdownEvent?
    /// The event whose deletion is waiting for confirmation.
    @Published var pendingDelete: CountdownEvent.ID?
    /// Its name, kept so the dialog still reads right while it closes.
    private(set) var pendingDeleteTitle = ""
    /// True while the Finished group in the sidebar is folded away. Kept for
    /// the next launch.
    @Published var finishedCollapsed = Snapshot.isolatesPreferences
        ? Snapshot.foldsFinished : UserDefaults.standard.bool(forKey: AppModel.collapsedKey) {
        didSet {
            guard finishedCollapsed != oldValue, !Snapshot.isolatesPreferences else { return }
            UserDefaults.standard.set(finishedCollapsed, forKey: Self.collapsedKey)
        }
    }
    private static let collapsedKey = "finishedCollapsed"
    /// True while "Clear Finished…" is waiting for confirmation.
    @Published var pendingClear = false
    /// How many it asked about, kept so the dialog still reads right while it closes.
    private(set) var pendingClearCount = 0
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
    /// The entries of the file that could not be read, as they were in it.
    /// Every save writes them back after the events, so none is lost.
    private var skippedEntries: [Data] = []
    /// True while the file holds an outside change that could not be read:
    /// a save keeps a copy of it before writing over it.
    private var diskUnreadable = false
    /// Raw file bytes for which a skipped-events banner has already been shown.
    private var lastReportedSkippedData: Data?
    /// True while applying a disk merge to `events`, so `didSet` neither records
    /// a spurious Undo step nor schedules a write-back.
    private var isApplyingExternalUpdate = false
    private var fileWatcher: FileWatcher?
    /// For the headless tests: the watcher's reports are let go, to stand
    /// for an outside write it has not reported yet.
    var watcherMuted = false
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
                    skippedEntries = result.skippedEntries
                    if result.skipped > 0 {
                        initialNotice = .skippedEvents(count: result.skipped)
                        lastReportedSkippedData = data
                    }
                    // Written back only to keep the ids given to events that
                    // had none, or the next read gives them others. Entries
                    // that could not be read go back as they were.
                    if result.filledMissingIDs {
                        unsaved = true
                    }
                } else {
                    // No file yet: the first launch. One ready-made countdown
                    // is in the list already, to show what a list looks like.
                    loaded = [ReadyMade.newYear.event(at: Date())]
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
        // Launch on Home. Only an explicit snapshot selection opens the studio.
        if let index = Snapshot.selectIndex, Snapshot.aheadHorizon == nil {
            let sorted = EventStore.sorted(loaded, at: Snapshot.clock)
            if sorted.indices.contains(index) { selection = sorted[index].id }
        }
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
                guard let self, !self.watcherMuted else { return }
                self.handleExternalFileChange(allowRetry: true)
            }
            watcher.start()
            fileWatcher = watcher
        }
        if unsaved {
            // The first launch's example event, or ids given to events that had none.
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
        now = Snapshot.clock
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
            let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in self?.now = Snapshot.clock }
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
        if Snapshot.opensStartOver, let event = selectedEvent, event.isCountUp {
            DispatchQueue.main.async { self.restarting = event }
        }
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
        // A change made outside that the watcher has not reported yet is
        // taken in first, not written over. One that cannot be read is
        // copied aside before the save replaces it, or not replaced at all.
        if !Snapshot.isDemo, let onDisk = try? Data(contentsOf: EventStore.fileURL),
            onDisk != lastSeenFileData || diskUnreadable {
            if (try? EventStore.decode(onDisk)) != nil {
                handleExternalFileChange(allowRetry: false)
                pendingSave?.cancel()
                pendingSave = nil
            } else if EventStore.keepUnreadableFile() == nil {
                // Neither read nor copied aside, so not written over. The
                // window says that changes are not being saved, and Retry
                // tries again; quitting is not left to lose them unsaid.
                // The strip says so for as long as it lasts; the launch alert
                // ("the list starts empty") would not be true here, and the
                // banner offering to save over the file no longer is.
                canSave = false
                notSaving = .fileKept
                if case .unreadableUpdate = notice { notice = nil }
                return
            }
        }
        switch EventStore.saveReturningData(events, keeping: skippedEntries) {
        case .failure(let error):
            // `unsaved` stays set, so the next change, leaving the app or
            // quitting it tries again. Said once, not after every try.
            if !saveFailed { problem = .notSaved(error.localizedDescription) }
            saveFailed = true
            notSaving = .failed
            return
        case .success(let data):
            lastSeenFileData = data
            diskUnreadable = false
            // What the save left out, as the copy of an event in the list.
            let kept = EventStore.kept(skippedEntries, besides: events)
            if kept.count != skippedEntries.count {
                skippedEntries = kept
                if case .skippedEvents = notice { notice = kept.isEmpty ? nil : .skippedEvents(count: kept.count) }
            }
            // The file is whole again: the word that it was not goes, or
            // makes way for the entries still kept unread in it.
            if case .unreadableUpdate = notice {
                notice = skippedEntries.isEmpty ? nil : .skippedEvents(count: skippedEntries.count)
            }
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
            diskUnreadable = true
            if notice != .unreadableUpdate { notice = .unreadableUpdate }
            return
        }

        lastSeenFileData = rawData
        diskUnreadable = false
        // The file's own: what could not be read in it is what it holds now.
        skippedEntries = result.skippedEntries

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
            // Undo would put back a list from before the outside change and
            // the next save would delete what it added, so the steps before
            // it go, with unsaved changes of the window's own or without.
            history.forget()
        }

        if hadUnsavedLocalEdits {
            // The save waiting will write the merged list; one is set up if
            // none is waiting. Reload widgets now so the outside change
            // already on disk shows up right away.
            if pendingSave == nil { scheduleSave() }
            reloadWidgets()
        } else if result.filledMissingIDs {
            unsaved = true
            saveNow()
        } else {
            reloadWidgets()
        }
    }

    private func reconcileSelection(previous: [CountdownEvent], current: [CountdownEvent]) {
        guard selection != nil else { return }
        if let id = selection, current.contains(where: { $0.id == id }) { return }
        let oldIDs = Set(previous.map(\.id))
        if let added = current.first(where: { !oldIDs.contains($0.id) }) {
            selection = added.id
        } else {
            selection = nil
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
            diskUnreadable = false
            skippedEntries = result.skippedEntries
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
                if let selection = self.selection, !stored.contains(where: { $0.id == selection }) { self.selection = nil }
            }
            isApplyingExternalUpdate = false
            pendingDelete = nil
            // Undo would put back the list the window had, over the file's.
            history.forget()
            pendingSave?.cancel()
            unsaved = false
            canSave = true
            notSaving = nil
            if result.filledMissingIDs {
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
            if let id = selection, !old.contains(where: { $0.id == id }) { self.selection = nil }
            revealSelection()
        }
        // A delete dialog for an event that is no longer there has nothing to ask.
        if let id = pendingDelete, !old.contains(where: { $0.id == id }) { pendingDelete = nil }
    }

    func requestDelete(_ id: CountdownEvent.ID) {
        guard let event = events.first(where: { $0.id == id }) else { return }
        // As it stands now: this year is called after the year it is on.
        pendingDeleteTitle = event.resolved(at: now).displayTitle
        pendingDelete = id
    }

    func startOver(_ event: CountdownEvent, on date: Date) {
        restarting = nil
        guard let index = events.firstIndex(where: { $0.id == event.id }) else { return }
        withAnimation(Motion.settle) {
            events[index].startOver(on: date, at: now)
            selection = event.id
        }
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
        // A click on the Time ahead widget, off its lanes.
        if link == TimeAhead.link {
            draft = nil
            restarting = nil
            pendingDelete = nil
            pendingClear = false
            showTimeAhead()
            sidebarFocusRequests += 1
            return
        }
        if AddLink.isAddURL(link) {
            openAddLink(link)
            return
        }
        guard let id = CountdownEvent.id(from: link), events.contains(where: { $0.id == id }) else { return }
        draft = nil
        restarting = nil
        pendingDelete = nil
        pendingClear = false
        select(id)
        revealSelection()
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
            now: Snapshot.clock
        )
        switch outcome {
        case .invalid(let message):
            notice = .invalidLink(message)
            return false
        case .event(var event):
            // Asked to be pinned: after the pins there are, as from the menu.
            let pins = event.pinOrder != nil
            event.pinOrder = nil
            // A New Event sheet that is open stays open, with what was typed
            // in it: the link's event is added behind it. A question asked
            // about another event is put away, as for a widget click.
            restarting = nil
            pendingDelete = nil
            pendingClear = false
            if case .invalidLink = notice { notice = nil }
            withAnimation(Motion.settle) {
                events = pins ? EventStore.pinning(event.id, in: events + [event]) : events + [event]
                selection = event.id
            }
            if draft == nil { sidebarFocusRequests += 1 }
            if !Snapshot.isDemo {
                saveNow()
            }
            return true
        }
    }

    func select(_ id: CountdownEvent.ID?) {
        withAnimation(Motion.settle) { selection = id }
    }

    /// Shows the time ahead in the main pane. Nothing to draw with no events.
    func showTimeAhead() {
        guard !events.isEmpty, !showsTimeAhead else { return }
        withAnimation(Motion.settle) {
            selection = nil
        }
    }

    /// Moves the selection up or down the sidebar order. The time ahead is
    /// the entry above the first event, and the Finished group is passed by
    /// while it is folded away.
    func moveSelection(by offset: Int) {
        let ids = sortedEvents.filter { !finishedCollapsed || !$0.isFinished(at: now) }.map(\.id)
        guard !ids.isEmpty else { return }
        if showsTimeAhead, offset < 0 { return }
        let current = selection.flatMap { ids.firstIndex(of: $0) } ?? -1
        if current == 0, offset < 0 { return showTimeAhead() }
        select(ids[min(ids.count - 1, max(0, current + offset))])
    }

    var sortedEvents: [CountdownEvent] { EventStore.sorted(events, at: now) }

    /// A new event with nothing filled in, in a colour not yet in use.
    private func blankEvent() -> CountdownEvent {
        var event = CountdownEvent()
        event.title = ""
        let used = Set(events.map { $0.colorHex.uppercased() })
        let palette = Stock.all.map(\.hex)
        event.colorHex = palette.first { !used.contains($0) } ?? palette[events.count % palette.count]
        event.style = Preferences.shared.newEventStyle
        // Counted from this moment, so a new countdown starts with nothing used up.
        event.end = Calendar.current.date(byAdding: .month, value: 1, to: event.start) ?? event.end
        event.start = Snapshot.clock
        return event
    }

    /// The slot a new event starts with. One is given for the first widget
    /// of all, and where an empty widget is already out to show the event.
    /// Otherwise it is left to the user: there are only four slots, and
    /// giving one every time used them up on events nobody meant to put on
    /// the desktop.
    private func slotForNewEvent(offered: Int?) -> Int? {
        let first = !events.contains { $0.slot != nil }
        return offered.flatMap { first || placedSlots.contains($0) ? $0 : nil }
    }

    /// Opens the "New Event" sheet with a fresh draft, or with one filled in
    /// from a ready-made countdown.
    func beginDraft(from ready: ReadyMade? = nil) {
        guard draft == nil else { return }
        var event = blankEvent()
        if Snapshot.customRepeat { event.recurrence = Recurrence(every: 2, unit: .week) }
        if Snapshot.countsUp { event = event.counting(up: true, at: Snapshot.clock) }
        draftSlotOffer = firstFreeSlot
        draftRepeatRefused = false
        event.slot = slotForNewEvent(offered: draftSlotOffer)
        if let ready = ready ?? Snapshot.readyMade { event = ready.event(at: now, from: event) }
        lastDraft = event
        draft = event
    }

    /// Fills the sheet's form from a ready-made countdown, or empties it
    /// again. The tick for a widget stays as it was set, and so does the way
    /// an emptied form counts; a ready-made one counts its own way.
    func fillDraft(from ready: ReadyMade?) {
        guard let current = draft else { return }
        // A new event to the form: nothing of the one before lingers in it.
        var event = blankEvent()
        event.slot = current.slot
        if let ready {
            event = ready.event(at: now, from: event)
        } else if current.isCountUp {
            event = event.counting(up: true, at: now)
        }
        draftRepeatRefused = false
        lastDraft = event
        draft = event
    }

    /// The ready-made countdown the draft was filled from, if it still has
    /// that one's name.
    var draftReadyMade: ReadyMade? { draft.flatMap { event in ReadyMade.all.first { $0.matches(event) } } }

    /// A click on a ready-made countdown in the main pane. One whose date is
    /// known is added there and then; a starter opens the form to ask for
    /// its date; one the list already has is shown, not added again.
    func use(_ ready: ReadyMade) {
        if let have = ready.existing(in: events) {
            select(have.id)
            return
        }
        guard !ready.asksForDate else {
            beginDraft(from: ready)
            return
        }
        var event = ready.event(at: now)
        event.slot = slotForNewEvent(offered: firstFreeSlot)
        withAnimation(Motion.settle) {
            events.append(event)
            selection = event.id
        }
    }

    func commitDraft() {
        guard var event = draft else { return }
        event.title = event.title.trimmingCharacters(in: .whitespacesAndNewlines)
        // A stretch of the calendar needs no name: it has the calendar's.
        guard event.hasOwnTitle || event.period != nil, !draftRepeatRefused else { return }
        // A count-up has no end. The field has to hold a date all the same,
        // and the start is the one an older Dayslats makes most sense of.
        if event.isCountUp { event.end = event.start }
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

    /// The event in a slot, as it stands now: its name can be the year's.
    func occupant(of slot: Int) -> CountdownEvent? { events.first { $0.slot == slot }?.resolved(at: now) }

    /// Pins an event to the Wall widget after the ones pinned already, or
    /// takes its pin away. The others keep their places.
    func setPinned(_ pinned: Bool, for id: CountdownEvent.ID) {
        guard let index = events.firstIndex(where: { $0.id == id }) else { return }
        if pinned {
            events = EventStore.pinning(id, in: events)
        } else {
            events[index].pinOrder = nil
        }
    }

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
        // A stretch of the calendar with no name of its own keeps none: a
        // name would stop it being called after the year it is on.
        if copy.hasOwnTitle || copy.period == nil { copy.title = String(localized: "\(copy.displayTitle) copy") }
        copy.slot = nil
        copy.pinOrder = nil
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
            if selection == id { self.selection = nil }
        }
    }

    /// The countdowns that are over, as the Finished group lists them.
    var finishedEvents: [CountdownEvent] { sortedEvents.filter { $0.isFinished(at: now) } }

    func requestClearFinished() {
        pendingClearCount = finishedEvents.count
        pendingClear = pendingClearCount > 0
    }

    /// Deletes every finished countdown at once: one step for Edit > Undo.
    func clearFinished() {
        let gone = Set(finishedEvents.map(\.id))
        guard !gone.isEmpty else { return }
        lastDeleted = events.first { $0.id == selection && gone.contains($0.id) }
        withAnimation(Motion.settle) {
            events.removeAll { gone.contains($0.id) }
            if let id = selection, gone.contains(id) { self.selection = nil }
        }
    }

    /// Counts again from today, as a new countdown: for as many days as the
    /// finished one ran, or to the day given. The finished one stays in
    /// Finished as it was, and hands its widget and its place on the Wall to
    /// the new one, which has more use for them.
    func countAgain(_ id: CountdownEvent.ID, until end: Date? = nil) {
        guard let index = events.firstIndex(where: { $0.id == id }) else { return }
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        var copy = events
        var next = copy[index]
        next.id = UUID()
        next.start = now
        next.end = end ?? cal.date(byAdding: .day, value: max(1, next.spanDays), to: today) ?? cal.dayAfter(today)
        copy[index].slot = nil
        copy[index].pinOrder = nil
        copy.append(next)
        // One change to the list, so one step for Edit > Undo.
        withAnimation(Motion.settle) {
            events = copy
            selection = next.id
        }
    }

    /// Opens the Finished group when the selected event is in it and out of
    /// sight: a click on its widget or an Undo led there.
    private func revealSelection() {
        guard finishedCollapsed, let event = selectedEvent?.resolved(at: now), event.isFinished(at: now)
        else { return }
        finishedCollapsed = false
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
            .disabled(model.restarting != nil)
        }
        CommandGroup(replacing: .sidebar) {
            Button(model.sidebarHidden ? "Show Sidebar" : "Hide Sidebar") {
                withAnimation(Motion.settle) { model.sidebarHidden.toggle() }
            }
            .keyboardShortcut("s", modifiers: [.command, .control])
            Button("Home") {
                openWindow(id: "main")
                model.showTimeAhead()
            }
            .keyboardShortcut("t")
            .disabled(model.events.isEmpty || model.draft != nil || model.pendingDelete != nil)
        }
        CommandMenu("Event") {
            let event = model.selectedEvent
            // Not while a sheet or the delete dialog is up.
            let idle = event == nil || model.draft != nil || model.restarting != nil || model.pendingDelete != nil
            Button("Rename") { model.renameRequests += 1 }
                .disabled(idle)
            Button("Duplicate") { if let event { model.duplicate(event.id) } }
                .keyboardShortcut("d")
                .disabled(idle)
            if let event, event.isCountUp {
                Button("Start Over…") {
                    openWindow(id: "main")
                    model.restarting = event
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(idle)
            }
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

/// Development aid: `Dayslats --snapshot out.png [--dark]` opens the window
/// with demo events, writes a picture of it and quits. `Dayslats --demo` opens
/// the same demo events and stays open. Add `--select=N` to select the Nth
/// event, `--new` to show the New Event sheet, `--calendar` to open the end
/// date's calendar, `--slots` to open the slot picker, `--taken=N` to fill the
/// first N slots, `--unpinned` to leave the Wall to fill itself, `--placed` to
/// act as if the Slot 1 widget were on the desktop (`--placed=1,3` for the
/// widgets of other slots), `--due` to make the repeating demo event due today,
/// `--custom` to have it repeat every two weeks, `--up` to open the New Event
/// sheet on a count-up, `--since=N` to put the newer demo count-up N days in
/// (100 is a milestone day, 365 an anniversary, 0 its first day),
/// `--start-over` to open Start Over for the selected count-up, `--problem` to
/// show the alert for an unreadable events file or `--focus` to draw the list
/// as holding the keyboard, `--empty` to show the window with no events,
/// `--first` to show it as the first launch does, `--today=2027-02-10` to set
/// the day it is, `--time` to fill the list with the countdowns of time itself,
/// and `--ready=ID` to fill the New Event sheet from a ready-made countdown
/// (`--ready=year`, `--ready=new-job`; the ids are in `ReadyMade.all`),
/// `--ideas` to open the sheet with the ready-made countdowns beside the form.
/// `--ahead` shows the time ahead in place of an event, `--ahead=months` or
/// `--ahead=year` at the other horizons; `--few` leaves two events and `--many`
/// makes twelve. With `DAYSLATS_EVENTS_FILE` set, `--from-file` pictures the
/// events in that file instead of the demo ones, and
/// `--open-url=dayslats://add?…` opens a link as the app starts. `--folded`
/// folds the Finished group away and `--clear` asks whether to clear it.
/// `--look` opens Look, and `--height=N` makes the window N points tall.
/// `--contrast` outlines the controls as Increase Contrast does. `--settings`
/// pictures the Settings window and `--about` the About panel instead of the
/// main window. A popover is a window of its own: add `--screen` to take the
/// picture off the screen, with the popover in it. Nothing is saved in either
/// mode.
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

    /// `--look` opens Look, to picture the style, colour and icon.
    static let opensLook = isDemo && CommandLine.arguments.contains("--look")

    /// `--calendar` opens the end date's calendar, to picture it.
    static let opensCalendar = isDemo && CommandLine.arguments.contains("--calendar")

    /// `--new` opens the New Event sheet.
    static let opensNew = isDemo && CommandLine.arguments.contains("--new")

    /// `--today=2027-02-10` sets the demo's clock to ten in the morning of
    /// that day, so a picture comes out the same whenever it is taken, and
    /// on a day when this year, this quarter and this month do not all end
    /// together, as they do all through December.
    static let pinnedDay: Date? = {
        guard isDemo || usesEventsFile,
            let text = CommandLine.arguments.first(where: { $0.hasPrefix("--today=") })?.dropFirst(8)
        else { return nil }
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 10))
    }()

    /// The time as the app sees it: the real one, or the demo's set day.
    static var clock: Date { pinnedDay ?? Date() }

    /// `--first` shows the window as the first launch does: one example
    /// event in the list, and the ready-made countdowns in the main pane.
    static let firstLaunch = isDemo && CommandLine.arguments.contains("--first")

    /// `--ideas` opens the New Event sheet with the ready-made countdowns on show.
    static let opensIdeas = isDemo && CommandLine.arguments.contains("--ideas")

    /// `--ready=year` fills the New Event sheet from that ready-made countdown.
    static let readyMade: ReadyMade? = {
        guard isDemo, let id = CommandLine.arguments.first(where: { $0.hasPrefix("--ready=") })?.dropFirst(8)
        else { return nil }
        return ReadyMade.all.first { $0.id == id }
    }()

    /// `--start-over` opens the Start Over sheet for the selected count-up.
    static let opensStartOver = isDemo && CommandLine.arguments.contains("--start-over")

    /// `--custom` gives the repeating demo event, and the draft in the New
    /// Event sheet, a custom repeat.
    static let customRepeat = isDemo && CommandLine.arguments.contains("--custom")

    /// `--up` has the draft in the New Event sheet count up.
    static let countsUp = isDemo && CommandLine.arguments.contains("--up")

    /// `--since=N` puts the newer demo count-up N days in, to picture a
    /// milestone day or the first day. 128 without it.
    static let daysSince: Int = {
        CommandLine.arguments.first { $0.hasPrefix("--since=") }.flatMap { Int($0.dropFirst(8)) } ?? 128
    }()

    /// `--ahead` shows the time ahead, at four weeks unless `--ahead=months`
    /// or `--ahead=year` names another horizon.
    static let aheadHorizon: Horizon? = {
        guard isDemo else { return nil }
        if CommandLine.arguments.contains("--ahead") { return .weeks }
        return CommandLine.arguments.first { $0.hasPrefix("--ahead=") }
            .flatMap { Horizon(rawValue: String($0.dropFirst(8))) }
    }()

    /// `--contrast` outlines the controls as Increase Contrast does.
    static let contrast = isDemo && CommandLine.arguments.contains("--contrast")
    /// `--folded` folds the Finished group away.
    static let foldsFinished = isDemo && CommandLine.arguments.contains("--folded")
    /// `--clear` asks whether to clear the finished countdowns.
    static let asksToClear = isDemo && CommandLine.arguments.contains("--clear")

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

    /// `--height=N` makes the window N points tall, to picture a long pane
    /// such as Look whole.
    static let windowHeight: CGFloat? = {
        guard isDemo || usesEventsFile else { return nil }
        return CommandLine.arguments.first { $0.hasPrefix("--height=") }
            .flatMap { Double($0.dropFirst(9)) }.map { CGFloat($0) }
    }()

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
        if firstLaunch { return [ReadyMade.newYear.event(at: clock)] }
        // `--time` pictures the countdowns of time itself, This year in
        // Slot 1, with two dated ones for company.
        if CommandLine.arguments.contains("--time") {
            var events = ReadyMade.all
                .filter { $0.group == .time || ["christmas", "valentine"].contains($0.id) }
                .map { $0.event(at: clock) }
            events[0].slot = 1
            return events
        }
        let cal = Calendar.current
        let today = cal.startOfDay(for: clock)
        // New Year on the day it falls on, counted from the one before.
        let year = cal.component(.year, from: today)
        let newYear = cal.dateComponents(
            [.day], from: today, to: cal.date(from: DateComponents(year: year + 1, month: 1, day: 1))!).day!
        func make(_ title: String, _ symbol: String, _ hex: String, _ style: CardStyle, left: Int, span: Int) -> CountdownEvent {
            var e = CountdownEvent()
            e.title = title; e.symbol = symbol; e.colorHex = hex; e.style = style
            e.end = cal.date(byAdding: .day, value: left, to: today)!
            e.start = cal.date(byAdding: .day, value: -span, to: e.end)!
            return e
        }
        // `--few` pictures the time ahead with two events.
        if CommandLine.arguments.contains("--few") {
            return [
                make("Product launch", "flag.checkered", "#F5B700", .ring, left: 3, span: 30),
                make("Trip to Lisbon", "airplane", "#12735F", .gradient, left: 9, span: 60),
            ]
        }
        var events = [
            make("Product launch", "flag.checkered", "#F5B700", .ring, left: 3, span: 30),
            make("Trip to Lisbon", "airplane", "#12735F", .gradient, left: 9, span: 60),
            make("New Year \(year + 1)", "sparkles", "#2346E8", .bar, left: newYear, span: 365),
            make("Thesis deadline", "graduationcap.fill", "#F27B21", .dots, left: 42, span: 120),
            make("Birthday", "gift.fill", "#17171C", .number, left: 118, span: 365),
            make("Exam week", "book.fill", "#6B3FA0", .bar, left: -6, span: 4),
        ]
        events[4].recurrence = .yearly
        // Thesis deadline and Trip to Lisbon are pinned to the Wall;
        // `--unpinned` leaves the Wall to fill itself.
        if !CommandLine.arguments.contains("--unpinned") {
            events[3].pinOrder = 1
            events[1].pinOrder = 2
        }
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
        // Two that count up, after the rest so that the slots below and the
        // pictures made with `--select` keep their events.
        func since(_ title: String, _ symbol: String, _ hex: String, _ style: CardStyle, days: Int) -> CountdownEvent {
            var e = make(title, symbol, hex, style, left: 0, span: days)
            e.end = e.start
            e.countsUp = true
            return e
        }
        events.append(since("Together", "heart.fill", "#E23D28", .ring, days: 612))
        let runs = [18, 46, 27, 85, 39, 61, 104]
        var smokeFree = since("Smoke-free", "leaf.fill", "#12735F", .bar, days: daysSince + runs.reduce(0, +))
        for days in runs {
            smokeFree.startOver(on: cal.date(byAdding: .day, value: days, to: smokeFree.start)!, at: today)
        }
        events.append(smokeFree)
        // Thesis deadline first, as in the README's pictures.
        for (slot, index) in [3, 1, 2, 4].prefix(takenSlots).enumerated() { events[index].slot = slot + 1 }
        // `--many` pictures the time ahead with twelve events to come: some
        // not begun, one a day long, one every week, one past any horizon.
        if CommandLine.arguments.contains("--many") {
            var sync = make("Team review", "briefcase.fill", "#E3E6EA", .bar, left: 5, span: 7)
            sync.recurrence = .weekly
            events += [
                make("Dentist", "heart.fill", "#E23D28", .number, left: 1, span: 12),
                sync,
                make("Conference talk", "music.note", "#6B3FA0", .bar, left: 16, span: 2),
                make("Moving house", "house.fill", "#F27B21", .dots, left: 24, span: 10),
                make("Marathon", "figure.run", "#2346E8", .ring, left: 75, span: 140),
                make("Visa renewal", "calendar", "#12735F", .gradient, left: 410, span: 500),
            ]
        }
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
        if let height = windowHeight {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                guard let window = subject else { return }
                var frame = window.frame
                frame.origin.y -= height - frame.height
                frame.size.height = height
                window.setFrame(frame, display: true)
            }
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
/// `DISMISS_NOTICE`, `MUTE_WATCHER`, `UNMUTE_WATCHER`, `QUIT`) and writes one JSON line per state snapshot to stdout.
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
            let countsUp: Bool
            let period: String?
            let pinOrder: Int?
            let runs: Int
        }
        let tag: String
        let events: [EventInfo]
        let selection: String?
        let notice: String?
        let notSaving: String?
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
        } else if command == "MUTE_WATCHER" || command == "UNMUTE_WATCHER" {
            model.watcherMuted = command == "MUTE_WATCHER"
            emit(tag: "WATCHER", model: model)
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
                    repeatPhrase: $0.recurrence?.phrase,
                    countsUp: $0.isCountUp,
                    period: $0.period?.rawValue,
                    pinOrder: $0.pinOrder,
                    runs: $0.runs?.count ?? 0
                )
            },
            selection: model.selection?.uuidString,
            notice: noticeText,
            notSaving: model.notSaving.map { $0 == .fileKept ? "fileKept" : "failed" },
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
