// Draws the five card styles in a row, for the README.
// Build and run from the repository root:
//   swiftc -parse-as-library Sources/Shared/*.swift scripts/render-cards.swift -o build/render-cards
//   build/render-cards docs/cards-light.png
//   build/render-cards docs/cards-dark.png --dark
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

    var body: some View {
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
        return EventCard(event: event, now: now, wide: false)
            .padding(16)
            .frame(width: 164, height: 164)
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
        guard args.count > 1 else { fatalError("usage: render-cards out.png [--dark]") }
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        func make(_ title: String, _ symbol: String, _ hex: String, _ style: CardStyle, left: Int, span: Int) -> CountdownEvent {
            var e = CountdownEvent()
            e.title = title; e.symbol = symbol; e.colorHex = hex; e.style = style
            e.end = cal.date(byAdding: .day, value: left, to: today)!
            e.start = cal.date(byAdding: .day, value: -span, to: e.end)!
            return e
        }
        let events = [
            make("New Year 2027", "sparkles", "#2346E8", .bar, left: 27, span: 365),
            make("Thesis deadline", "graduationcap.fill", "#F27B21", .dots, left: 42, span: 120),
            make("Trip to Lisbon", "airplane", "#12735F", .gradient, left: 9, span: 60),
            make("Product launch", "flag.checkered", "#F5B700", .ring, left: 3, span: 30),
            make("Birthday", "gift.fill", "#17171C", .number, left: 118, span: 365),
        ]
        let renderer = ImageRenderer(content: Sheet(events: events, now: Date(), dark: args.contains("--dark")))
        renderer.scale = 2
        guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
        else { fatalError("could not render") }
        try! png.write(to: URL(fileURLWithPath: args[1]))
    }
}
