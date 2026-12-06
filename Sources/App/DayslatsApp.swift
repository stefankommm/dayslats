import AppKit
import SwiftUI
import WidgetKit

final class AppModel: ObservableObject {
    @Published var events: [CountdownEvent] {
        didSet {
            guard events != oldValue, Snapshot.path == nil else { return }
            EventStore.save(events)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
    @Published var selection: CountdownEvent.ID?
    @Published var now = Date()

    private var timer: Timer?

    init() {
        var loaded = Snapshot.path == nil ? EventStore.load() : Snapshot.demoEvents
        if Snapshot.path == nil, loaded.isEmpty, !FileManager.default.fileExists(atPath: EventStore.fileURL.path) {
            loaded = [EventStore.sample]
            EventStore.save(loaded)
        }
        events = loaded
        selection = EventStore.sorted(loaded, at: Date()).first?.id
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.now = Date()
        }
        Snapshot.scheduleIfRequested()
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

    var nextEvent: CountdownEvent? { sortedEvents.first { !$0.isOver(at: now) } }

    func add() {
        let event = CountdownEvent()
        events.append(event)
        selection = event.id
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
            get: { self.events.first { $0.id == id } ?? CountdownEvent() },
            set: { updated in
                if let index = self.events.firstIndex(where: { $0.id == id }) {
                    self.events[index] = updated
                }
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
                .frame(minWidth: 900, minHeight: 660)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1000, height: 840)

        MenuBarExtra {
            MenuContent().environmentObject(model)
        } label: {
            if let next = model.nextEvent {
                Image(systemName: next.symbol)
                Text(next.shortLabel(at: model.now))
            } else {
                Image(systemName: "hourglass")
            }
        }
    }
}

struct MenuContent: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ForEach(model.sortedEvents) { event in
            let h = event.headline(at: model.now)
            Button {
                model.select(event.id)
                showWindow()
            } label: {
                Label("\(event.title): \(h.value) \(h.unit)", systemImage: event.symbol)
            }
        }
        if model.events.isEmpty {
            Text("No events yet")
        }
        Divider()
        Button("Open Dayslats") { showWindow() }
        Button("New Event") {
            model.add()
            showWindow()
        }
        Divider()
        Button("Quit Dayslats") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    private func showWindow() {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}

/// Development aid: `Dayslats --snapshot out.png [--dark]` opens the window with
/// demo events, writes a picture of it and quits. Nothing is saved in this mode.
enum Snapshot {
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
            make("Exam week", "book.fill", "#6B3FA0", .bar, left: -6, span: 20),
        ]
        events[3].slot = 1
        return events
    }

    static func scheduleIfRequested() {
        guard let path else { return }
        if CommandLine.arguments.contains("--dark") {
            DispatchQueue.main.async { NSApp.appearance = NSAppearance(named: .darkAqua) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            guard let view = NSApp.windows
                .first(where: { $0.isVisible && $0.frame.width > 400 })?.contentView,
                let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)
            else { exit(1) }
            view.cacheDisplay(in: view.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?
                .write(to: URL(fileURLWithPath: path))
            exit(0)
        }
    }
}
