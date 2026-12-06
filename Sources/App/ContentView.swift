import AppKit
import SwiftUI

// The window is two columns under a hidden title bar: a sidebar of event
// strips, and a detail pane whose top half is a "stage" in the event's colour.

struct ContentView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        HStack(spacing: 0) {
            Sidebar()
            Divider()
            Group {
                if let id = model.selection, let binding = model.binding(for: id) {
                    Detail(event: binding)
                } else {
                    EmptyState()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .ignoresSafeArea(.container, edges: .top)
    }
}

struct EmptyState: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(spacing: 14) {
            Text("Nothing to count down to yet")
                .font(Face.title(20))
            Text("Add a deadline, a trip or a birthday and watch the days go.")
                .font(Face.text(13))
                .foregroundStyle(.secondary)
            Button("New event") { model.add() }
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
        }
        .padding(40)
    }
}

// MARK: Sidebar

struct Sidebar: View {
    @EnvironmentObject private var model: AppModel
    @FocusState private var focused: Bool

    var body: some View {
        let upcoming = model.sortedEvents.filter { !$0.isOver(at: model.now) }
        let finished = model.sortedEvents.filter { $0.isOver(at: model.now) }

        VStack(spacing: 0) {
            // Shares its row with the window's traffic lights.
            HStack {
                Spacer()
                Button {
                    model.add()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut("n")
                .help("New event (⌘N)")
                .accessibilityLabel("New event")
            }
            .padding(.horizontal, 12)
            .frame(height: 52)

            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    rows(upcoming)
                    if !finished.isEmpty {
                        Text("Finished")
                            .font(Face.text(11))
                            .foregroundStyle(.secondary)
                            .padding(.leading, 6)
                            .padding(.top, 14)
                            .padding(.bottom, 4)
                        rows(finished)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.bottom, 12)
            }
        }
        .frame(width: 250)
        .background(.regularMaterial)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(.upArrow) { model.moveSelection(by: -1); return .handled }
        .onKeyPress(.downArrow) { model.moveSelection(by: 1); return .handled }
        .onAppear { focused = true }
    }

    private func rows(_ events: [CountdownEvent]) -> some View {
        ForEach(events) { event in
            Button {
                model.select(event.id)
            } label: {
                SidebarStrip(event: event, now: model.now, selected: model.selection == event.id)
            }
            .buttonStyle(.plain)
            .contextMenu {
                Button("Delete event", role: .destructive) { model.delete(event.id) }
            }
            .accessibilityAddTraits(model.selection == event.id ? .isSelected : [])
        }
    }
}

/// A sidebar entry. The strip is the event's progress bar: the part of the
/// span still ahead is dimmed. The selected strip gets an outline.
struct SidebarStrip: View {
    let event: CountdownEvent
    let now: Date
    let selected: Bool

    var body: some View {
        let h = event.headline(at: now)
        HStack(spacing: 9) {
            Image(systemName: event.symbol)
                .font(.system(size: 12, weight: .bold))
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 0) {
                Text(event.title)
                    .font(Face.title(13))
                    .lineLimit(1)
                Text("\(event.isOver(at: now) ? "Ended" : "Ends") \(event.end.formatted(date: .abbreviated, time: .omitted))")
                    .font(Face.text(10.5))
                    .opacity(0.8)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            Text(h.value)
                .font(Face.numeral(28))
                .padding(.bottom, -6)
                .lineLimit(1)
                .contentTransition(.numericText())
        }
        .foregroundStyle(event.onSurface)
        .padding(.horizontal, 11)
        .frame(maxWidth: .infinity, minHeight: 46, maxHeight: 46)
        .background {
            GeometryReader { geo in
                ZStack(alignment: .trailing) {
                    event.surface
                    (event.surfaceIsLight ? Color.white.opacity(0.5) : Color.black.opacity(0.34))
                        .frame(width: geo.size.width * (1 - event.progress(at: now)))
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .padding(3)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary, lineWidth: selected ? 2 : 0))
        .contentShape(Rectangle())
    }
}

// MARK: Detail

struct Detail: View {
    @EnvironmentObject private var model: AppModel
    @Binding var event: CountdownEvent

    var body: some View {
        VStack(spacing: 0) {
            Stage(event: event, now: model.now)
            Controls(event: $event)
        }
    }
}

/// The top of the detail pane: the selected event at full size in its own
/// colour, with one slat for each day of its span.
struct Stage: View {
    let event: CountdownEvent
    let now: Date

    var body: some View {
        let h = event.headline(at: now)
        let percent = Int((event.progress(at: now) * 100).rounded())

        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: event.symbol)
                    .font(.system(size: 18, weight: .bold))
                Text(event.title.isEmpty ? "Untitled event" : event.title)
                    .font(Face.title(24))
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            HStack(alignment: .lastTextBaseline, spacing: 12) {
                Text(h.value)
                    .font(Face.numeral(136))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
                Text(h.unit)
                    .font(Face.text(18))
                    .opacity(0.85)
                Spacer(minLength: 0)
                Text("\(percent)% gone")
                    .font(Face.text(14))
                    .opacity(0.85)
                    .contentTransition(.numericText())
            }
            .padding(.bottom, -136 * 0.2)

            DaySlats(event: event, now: now)
                .frame(height: 36)
                .padding(.top, 16)

            HStack {
                Text(event.start.formatted(date: .abbreviated, time: .omitted))
                Spacer()
                Text(event.end.formatted(date: .abbreviated, time: .omitted))
            }
            .font(Face.text(12))
            .opacity(0.85)
            .padding(.top, 8)
        }
        .foregroundStyle(event.onSurface)
        .tint(event.onSurface)
        .padding(.horizontal, 32)
        .padding(.top, 30)
        .padding(.bottom, 22)
        .frame(height: 290)
        .background(event.surface)
        .animation(.smooth(duration: 0.35), value: event.colorHex)
    }
}

/// One slat per day of the event's span (thinned out when the span is long).
struct DaySlats: View {
    let event: CountdownEvent
    let now: Date

    var body: some View {
        let days = Calendar.current.dateComponents([.day], from: event.start, to: event.end).day ?? 0
        let count = max(2, min(150, days))
        let filled = Int((event.progress(at: now) * Double(count)).rounded(.down))
        HStack(spacing: count > 90 ? 1.5 : 2.5) {
            ForEach(0..<count, id: \.self) { index in
                Rectangle().opacity(index < filled ? 1 : 0.28)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("\(Int((event.progress(at: now) * 100).rounded())) percent of the time has passed")
    }
}

// MARK: Controls

/// The editor: a standard macOS grouped form, as in System Settings.
struct Controls: View {
    @EnvironmentObject private var model: AppModel
    @Binding var event: CountdownEvent
    // Written without the @State attribute: its macro needs full Xcode to compile.
    private let confirmingDelete = State(initialValue: false)

    private static let symbols: [(symbol: String, name: String)] = [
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
        Form {
            Section {
                TextField("Name", text: $event.title, prompt: Text("Event name"))
                DatePicker("Starts", selection: $event.start, displayedComponents: .date)
                DatePicker("Ends", selection: $event.end, displayedComponents: .date)
            } footer: {
                Text(spanSummary)
                    .foregroundStyle(event.end > event.start ? Color.secondary : Color.red)
            }

            Section("Appearance") {
                Picker("Style", selection: $event.style) {
                    ForEach(CardStyle.allCases) { style in
                        Text(style.label).tag(style)
                    }
                }
                .pickerStyle(.segmented)
                LabeledContent("Colour") {
                    SwatchPicker(colorHex: $event.colorHex)
                }
                Picker("Icon", selection: $event.symbol) {
                    ForEach(Self.symbols, id: \.symbol) { item in
                        Label(item.name, systemImage: item.symbol).tag(item.symbol)
                    }
                }
            }

            Section {
                Picker("Slot", selection: slotBinding) {
                    Text("None").tag(Int?.none)
                    ForEach(1...CountdownEvent.slotCount, id: \.self) { slot in
                        Text("Slot \(slot)").tag(Int?.some(slot))
                    }
                }
                LabeledContent("Preview") {
                    HStack(spacing: 12) {
                        CardTile(event: event, now: model.now)
                        CardTile(event: event, now: model.now, wide: true)
                    }
                    .padding(.vertical, 6)
                }
            } header: {
                Text("Widget")
            } footer: {
                Text("A slot widget shows whichever event you put in that slot.")
            }

            Section {
                HStack {
                    Spacer()
                    Button("Delete Event…", role: .destructive) {
                        confirmingDelete.wrappedValue = true
                    }
                    .confirmationDialog(
                        "Delete “\(event.title)”?", isPresented: confirmingDelete.projectedValue
                    ) {
                        Button("Delete Event", role: .destructive) { model.delete(event.id) }
                    } message: {
                        Text("This removes it from Dayslats and from any widget showing it.")
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var spanSummary: String {
        guard event.end > event.start else { return "Set the end after the start." }
        let days = Calendar.current.dateComponents([.day], from: event.start, to: event.end).day ?? 0
        if days < 1 { return "Less than a day from start to end." }
        return days == 1 ? "1 day from start to end." : "\(days) days from start to end."
    }

    private var slotBinding: Binding<Int?> {
        Binding(get: { event.slot }, set: { model.assign(slot: $0, to: event.id) })
    }
}

/// A card at widget size on its coloured surface.
struct CardTile: View {
    let event: CountdownEvent
    let now: Date
    var wide = false

    var body: some View {
        EventCard(event: event, now: now, wide: wide)
            .padding(16)
            .frame(width: wide ? 344 : 164, height: 164)
            .background(EventSurface(event: event, now: now))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// Preset colours as a row of dots, like the accent colours in System Settings.
struct SwatchPicker: View {
    @Binding var colorHex: String

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Stock.all, id: \.hex) { stock in
                let selected = colorHex.uppercased() == stock.hex
                Button {
                    colorHex = stock.hex
                } label: {
                    Circle()
                        .fill(Color(hex: stock.hex))
                        .frame(width: 18, height: 18)
                        .overlay(Circle().strokeBorder(.primary.opacity(0.15)))
                        .padding(3)
                        .overlay(Circle().strokeBorder(Color.primary, lineWidth: selected ? 2 : 0))
                }
                .buttonStyle(.plain)
                .help(stock.name)
                .accessibilityLabel(stock.name)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            ColorPicker("Custom colour", selection: custom, supportsOpacity: false)
                .labelsHidden()
                .help("Custom colour")
                .padding(.leading, 4)
        }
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
