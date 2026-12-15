import Foundation

/// Edit > Undo for the events. Every change to the list is a step: an edit, a
/// delete, a repeat turned on, a widget given to another event from the studio,
/// the menu or the shelf. Changes are saved as they are made, so undo is the
/// way back.
///
/// It is told of each change after the fact and keeps the list as it was. So
/// it only hears of what was written: a repeating event rolling over to its
/// next round writes nothing and is no step, and nor is the list being read
/// at launch.
final class EventHistory {
    /// The window's undo manager, handed over by the window.
    weak var undoManager: UndoManager?
    /// The events as they stand.
    private let read: () -> [CountdownEvent]
    /// Puts a list back. Given the list it replaces too, to show what changed.
    private let write: (_ events: [CountdownEvent], _ replacing: [CountdownEvent]) -> Void
    /// The last edit that can take more of the same into its step: a name
    /// being typed, a colour being dragged. With the events as they were
    /// before it, and the step's own target, so the step can be taken back.
    private var lastEdit: (key: String, at: Date, from: [CountdownEvent], step: Step)?

    /// What a step is registered on: one for each, so that one can be taken
    /// off Undo without the others.
    private final class Step {}

    /// How long after one edit the next of its kind still belongs to it.
    static let burst: TimeInterval = 1.5

    init(
        read: @escaping () -> [CountdownEvent],
        write: @escaping (_ events: [CountdownEvent], _ replacing: [CountdownEvent]) -> Void
    ) {
        self.read = read
        self.write = write
    }

    /// Call after the events changed from `old`.
    func record(from old: [CountdownEvent], to new: [CountdownEvent], at now: Date = Date()) {
        guard old != new, let undoManager, !undoManager.isUndoing, !undoManager.isRedoing else { return }
        let (name, key) = Self.describe(from: old, to: new)
        if let key, let last = lastEdit, last.key == key {
            // Back where the step began, as when Escape puts a name back or a
            // colour is dragged back to where it was: Undo would change
            // nothing, so the step is taken off it.
            if new == last.from {
                undoManager.removeAllActions(withTarget: last.step)
                lastEdit = nil
                return
            }
            // More of the same within a moment is one step, not one per keystroke.
            if now.timeIntervalSince(last.at) < Self.burst {
                lastEdit?.at = now
                return
            }
        }
        let step = Step()
        lastEdit = key.map { ($0, now, old, step) }
        // The action holds on to its target, so the target lives as long as it.
        undoManager.registerUndo(withTarget: step) { [weak self] _ in
            withExtendedLifetime(step) { self?.restore(old, named: name) }
        }
        undoManager.setActionName(name)
    }

    /// Forgets the burst in hand, so the next edit starts a step of its own.
    func endBurst() { lastEdit = nil }

    /// Clears Undo and Redo of every step, for a list that has been replaced
    /// by one read from the file.
    func forget() {
        lastEdit = nil
        undoManager?.removeAllActions()
    }

    private func restore(_ old: [CountdownEvent], named name: String) {
        let current = read()
        undoManager?.registerUndo(withTarget: self) { $0.restore(current, named: name) }
        undoManager?.setActionName(name)
        lastEdit = nil
        write(old, current)
    }

    /// The name of a change for the Edit menu, and for the kinds of change
    /// that come in bursts, a key that is the same all through one burst.
    static func describe(
        from old: [CountdownEvent], to new: [CountdownEvent]
    ) -> (name: String, key: String?) {
        if new.count > old.count { return (String(localized: "Add Event"), nil) }
        // Only clearing the finished countdowns takes more than one at a time.
        if new.count < old.count - 1 { return (String(localized: "Clear Finished"), nil) }
        if new.count < old.count { return (String(localized: "Delete Event"), nil) }
        let before = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let changed = new.filter { before[$0.id] != $0 }
        // A slot handed from one event to another changes them both.
        guard changed.count == 1, let now = changed.first, let was = before[now.id] else {
            return (String(localized: "Change Widget"), nil)
        }
        if was.title != now.title { return (String(localized: "Rename"), "title:\(now.id)") }
        if was.colorHex != now.colorHex { return (String(localized: "Change Colour"), "colour:\(now.id)") }
        // Before the repeat, which counting up takes away in the same change.
        if was.isCountUp != now.isCountUp {
            return (now.isCountUp ? String(localized: "Count Up") : String(localized: "Count Down"), nil)
        }
        if was.runs != now.runs {
            // Starting over at the limit replaces the oldest run.
            let removed = (now.runs?.count ?? 0) < (was.runs?.count ?? 0)
            return (removed ? String(localized: "Remove Run") : String(localized: "Start Over"), nil)
        }
        // The count of a custom repeat is typed, a digit at a time.
        if was.recurrence != now.recurrence { return (String(localized: "Change Repeat"), "repeat:\(now.id)") }
        if was.pinOrder != now.pinOrder {
            return (now.pinOrder == nil ? String(localized: "Unpin from the Wall") : String(localized: "Pin to the Wall"), nil)
        }
        if was.slot != now.slot {
            // The Event menu's own words for the two ends of it.
            if was.slot == nil { return (String(localized: "Set Up Widget"), nil) }
            if now.slot == nil { return (String(localized: "Unassign from Widget"), nil) }
            return (String(localized: "Change Widget"), nil)
        }
        if was.style != now.style { return (String(localized: "Change Style"), nil) }
        if was.symbol != now.symbol { return (String(localized: "Change Icon"), nil) }
        return (String(localized: "Change Dates"), nil)
    }

    /// The event to show once `old` has been put back over `current`: one
    /// that came back, else one that changed, the selected one for choice.
    /// Nil to leave the selection alone.
    static func eventToShow(
        in old: [CountdownEvent], replacing current: [CountdownEvent], selection: UUID?
    ) -> UUID? {
        let had = Dictionary(current.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        if let back = old.first(where: { had[$0.id] == nil }) { return back.id }
        let changed = old.filter { had[$0.id] != $0 }
        return (changed.first { $0.id == selection } ?? changed.first)?.id
    }
}
