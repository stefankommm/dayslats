// Draws the Time ahead widget in its two sizes, for the README. Nothing is
// put on screen: the picture is rendered straight to a file.
// Build and run from the repository root:
//   swiftc -parse-as-library Sources/Shared/*.swift scripts/render-time-ahead.swift -o build/render-time-ahead
//   build/render-time-ahead docs/time-ahead-widget-light.png
//   build/render-time-ahead docs/time-ahead-widget-dark.png --dark
import AppKit
import SwiftUI

/// The medium and the large widget side by side, each on the plain ground
/// the desktop gives a widget that has no colour of its own. The page behind
/// is clear; only the names under the widgets change colour.
struct Sheet: View {
    let events: [CountdownEvent]
    let now: Date
    let dark: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 22) {
            widget("Medium", count: 4, height: 164)
            widget("Large", count: events.count, height: 344)
        }
        .padding(20)
        .environment(\.colorScheme, dark ? .dark : .light)
    }

    private func widget(_ name: String, count: Int, height: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 27, style: .continuous)
        return VStack(spacing: 10) {
            TimeAheadChart(
                events: Array(events.prefix(count)), now: now, horizon: .weeks, metrics: .widget, fits: true
            ) { _, lane in lane }
                .padding(16)
                .frame(width: 344, height: height)
                .background(dark ? Color(white: 0.17) : Color(white: 0.955))
                .clipShape(shape)
                .overlay { shape.strokeBorder(Color.primary.opacity(0.1), lineWidth: 1) }
                .shadow(color: .black.opacity(0.18), radius: 9, y: 5)
            Text(name)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(dark ? Color.white.opacity(0.72) : Color.black.opacity(0.62))
        }
    }
}

@main
struct RenderTimeAhead {
    @MainActor
    static func main() {
        let args = CommandLine.arguments
        guard args.count > 1 else { fatalError("usage: render-time-ahead out.png [--dark]") }
        let cal = Calendar.current
        // The same day as the window pictures, so that the pictures agree
        // with each other and every name fits its date.
        let now = cal.date(from: DateComponents(year: 2027, month: 2, day: 10, hour: 10))!
        let today = cal.startOfDay(for: now)
        func make(
            _ title: String, _ symbol: String, _ hex: String, left: Int, span: Int, repeats: Recurrence? = nil
        ) -> CountdownEvent {
            var e = CountdownEvent()
            e.title = title; e.symbol = symbol; e.colorHex = hex; e.recurrence = repeats
            e.end = cal.date(byAdding: .day, value: left, to: today)!
            e.start = cal.date(byAdding: .day, value: -span, to: e.end)!
            return e
        }
        // Soonest first, so the medium widget's four are the large one's first four.
        let events = [
            make("Product launch", "flag.checkered", "#F5B700", left: 3, span: 30),
            make("Team review", "briefcase.fill", "#E3E6EA", left: 5, span: 7, repeats: .weekly),
            make("Trip to Lisbon", "airplane", "#12735F", left: 9, span: 60),
            make("Rent", "banknote.fill", "#D43A8C", left: 18, span: 30, repeats: .monthly),
            make("Conference talk", "music.note", "#6B3FA0", left: 16, span: 2),
            make("Moving house", "house.fill", "#F27B21", left: 24, span: 10),
            make("Spring break", "sun.max.fill", "#2346E8", left: 27, span: 60),
            make("Thesis deadline", "graduationcap.fill", "#E23D28", left: 42, span: 120),
            make("Birthday", "gift.fill", "#17171C", left: 118, span: 365, repeats: .yearly),
        ]
        let renderer = ImageRenderer(content: Sheet(events: events, now: now, dark: args.contains("--dark")))
        renderer.scale = 2
        guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
        else { fatalError("could not render") }
        try! png.write(to: URL(fileURLWithPath: args[1]))
    }
}
