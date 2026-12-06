// Draws the card styles sheet used in the README.
// Build and run from the repository root:
//   swiftc -parse-as-library Sources/Shared/*.swift scripts/render-cards.swift -o build/render-cards
//   build/render-cards docs/cards-light.png
//   build/render-cards docs/cards-dark.png --dark
import AppKit
import SwiftUI

struct Sheet: View {
    let events: [CountdownEvent]
    let now: Date
    let dark: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(events) { event in
                HStack(spacing: 16) {
                    card(event, wide: false).frame(width: 170, height: 170)
                    card(event, wide: true).frame(width: 364, height: 170)
                }
            }
            VStack(spacing: 6) {
                ForEach(events) { EventStrip(event: $0, now: now) }
            }
            .frame(width: 364)
            .padding(.top, 12)
        }
        .padding(28)
        .background(dark ? Color(hex: "#1E1E20") : Color(hex: "#F2F2F4"))
    }

    private func card(_ event: CountdownEvent, wide: Bool) -> some View {
        EventCard(event: event, now: now, wide: wide)
            .padding(16)
            .background(EventSurface(event: event, now: now))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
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
