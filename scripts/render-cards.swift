// Draws the five card styles in a row, for the README.
// Build and run from the repository root:
//   swiftc -parse-as-library Sources/Shared/*.swift scripts/render-cards.swift -o build/render-cards
//   build/render-cards docs/cards-light.png
//   build/render-cards docs/cards-dark.png --dark
// Add `--up` to draw events that count up, `--milestone` to draw them on the
// day each reaches a milestone, `--wide` for the medium widget and `--list`
// for the rows of the All events widget. `--runs` compares current runs to
// past ones on medium cards. Nothing is put on screen: the
// picture is drawn straight into a file.
import AppKit
import SwiftUI

/// The five styles side by side, each on a widget as the desktop shows it from
/// macOS 26: lit from above, with the top and bottom edges catching the light.
/// The ground is clear, so the sheet sits on a light page or a dark one; only
/// the names under the cards change colour.
struct Sheet: View {
    let events: [CountdownEvent]
    let now: Date
    let dark: Bool
    var wide = false
    var list = false

    var body: some View {
        if list { strips } else { cards }
    }

    /// The rows of the All events widget, on a ground like the widget's own.
    private var strips: some View {
        VStack(spacing: 6) {
            ForEach(events) { EventStrip(event: $0, now: now) }
        }
        .padding(14)
        .frame(width: 344)
        .background(dark ? Color(white: 0.16) : Color(white: 0.93))
        .clipShape(RoundedRectangle(cornerRadius: 27, style: .continuous))
        .padding(20)
    }

    private var cards: some View {
        HStack(alignment: .top, spacing: 18) {
            ForEach(events) { event in
                VStack(spacing: 10) {
                    card(event)
                    Text(event.style.label)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(dark ? Color.white.opacity(0.72) : Color.black.opacity(0.62))
                }
            }
        }
        .padding(20)
    }

    private func card(_ event: CountdownEvent) -> some View {
        let shape = RoundedRectangle(cornerRadius: 27, style: .continuous)
        return EventCard(event: event, now: now, wide: wide)
            .padding(16)
            .frame(width: wide ? 344 : 164, height: 164)
            .background(EventSurface(event: event, now: now))
            .overlay {
                LinearGradient(
                    stops: [
                        .init(color: .white.opacity(0.16), location: 0),
                        .init(color: .white.opacity(0.10), location: 0.5),
                        .init(color: .white.opacity(0.05), location: 1),
                    ], startPoint: .top, endPoint: .bottom)
            }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(0.42), location: 0),
                            .init(color: .white.opacity(0.06), location: 0.07),
                            .init(color: .white.opacity(0), location: 0.5),
                            .init(color: .white.opacity(0.06), location: 0.93),
                            .init(color: .white.opacity(0.34), location: 1),
                        ], startPoint: .top, endPoint: .bottom),
                    lineWidth: 1.5
                ).blendMode(.plusLighter)
            }
            .shadow(color: .black.opacity(0.18), radius: 9, y: 5)
    }
}

@main
struct RenderCards {
    @MainActor
    static func main() {
        let args = CommandLine.arguments
        guard args.count > 1 else {
            fatalError("usage: render-cards out.png [--dark] [--up] [--milestone] [--wide] [--list] [--runs]")
        }
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        func make(_ title: String, _ symbol: String, _ hex: String, _ style: CardStyle, left: Int, span: Int) -> CountdownEvent {
            var e = CountdownEvent()
            e.title = title; e.symbol = symbol; e.colorHex = hex; e.style = style
            e.end = cal.date(byAdding: .day, value: left, to: today)!
            e.start = cal.date(byAdding: .day, value: -span, to: e.end)!
            return e
        }
        /// An event that has been counting up for so many days.
        func since(_ title: String, _ symbol: String, _ hex: String, _ style: CardStyle, days: Int) -> CountdownEvent {
            var e = make(title, symbol, hex, style, left: 0, span: days)
            e.end = e.start
            e.countsUp = true
            return e
        }
        // The same five, part of the way to a milestone or on the day of one:
        // 100 days, 200 days, two years, 30 days, and a first anniversary.
        let reached = args.contains("--milestone")
        let anniversary = cal.dateComponents(
            [.day], from: cal.date(byAdding: .year, value: -1, to: today)!, to: today).day!
        let twoYears = cal.dateComponents(
            [.day], from: cal.date(byAdding: .year, value: -2, to: today)!, to: today).day!
        let counting = [
            since("Smoke-free", "leaf.fill", "#E3E6EA", .bar, days: reached ? 100 : 64),
            since("New job", "briefcase.fill", "#6B3FA0", .dots, days: reached ? 200 : 128),
            since("Together", "heart.fill", "#E23D28", .gradient, days: reached ? twoYears : 612),
            since("Running streak", "figure.run", "#12735F", .ring, days: reached ? 30 : 23),
            since("In the new flat", "house.fill", "#17171C", .number, days: reached ? anniversary : 341),
        ]
        let countdowns = [
            make("New Year 2027", "sparkles", "#2346E8", .bar, left: 27, span: 365),
            make("Thesis deadline", "graduationcap.fill", "#F27B21", .dots, left: 42, span: 120),
            make("Trip to Lisbon", "airplane", "#12735F", .gradient, left: 9, span: 60),
            make("Product launch", "flag.checkered", "#F5B700", .ring, left: 3, span: 30),
            make("Birthday", "gift.fill", "#17171C", .number, left: 118, span: 365),
        ]
        let runs = args.contains("--runs")
        var events = args.contains("--up") || reached ? counting : countdowns
        if runs {
            func again(_ event: CountdownEvent, after days: Int) -> CountdownEvent {
                var copy = event
                copy.start = cal.date(byAdding: .day, value: -days, to: event.start)!
                copy.startOver(on: event.start, at: today)
                return copy
            }
            events = [
                again(since("Smoke-free", "leaf.fill", "#12735F", .bar, days: 128), after: 104),
                again(since("Last outage", "bolt.fill", "#2346E8", .dots, days: 74), after: 128),
                again(since("Running streak", "figure.run", "#17171C", .ring, days: 23), after: 18),
            ]
        }
        let renderer = ImageRenderer(content: Sheet(
            events: events, now: Date(), dark: args.contains("--dark"),
            wide: runs || args.contains("--wide"), list: args.contains("--list")))
        renderer.scale = 2
        guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
        else { fatalError("could not render") }
        try! png.write(to: URL(fileURLWithPath: args[1]))
    }
}
