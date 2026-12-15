// Draws the Year in slats widget in its two sizes, for the README. Nothing is
// put on screen: the picture is rendered straight to a file.
// Build and run from the repository root:
//   swiftc -parse-as-library Sources/Shared/*.swift scripts/render-year-in-slats.swift -o build/render-year-in-slats
//   build/render-year-in-slats docs/year-in-slats-light.png
//   build/render-year-in-slats docs/year-in-slats-dark.png --dark
import AppKit
import SwiftUI

/// The medium and the large widget side by side, each on the plain ground
/// the desktop gives a widget that has no colour of its own, set on a matching
/// light or dark canvas so the labels underneath always stay legible.
struct Sheet: View {
    let events: [CountdownEvent]
    let now: Date
    let dark: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 22) {
            widget("Medium", large: false, height: 164)
            widget("Large", large: true, height: 344)
        }
        .padding(20)
        .background(dark ? Color(white: 0.11) : Color.white)
        .environment(\.colorScheme, dark ? .dark : .light)
    }

    private func widget(_ name: String, large: Bool, height: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 27, style: .continuous)
        return VStack(spacing: 10) {
            YearInSlatsView(events: events, now: now, large: large)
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
struct RenderYearInSlats {
    @MainActor
    static func main() {
        let args = CommandLine.arguments
        guard args.count > 1 else { fatalError("usage: render-year-in-slats out.png [--dark]") }
        let cal = Calendar.current
        // The same day as the window pictures, so that the pictures agree
        // with each other: 10 February 2027.
        let now = cal.date(from: DateComponents(year: 2027, month: 2, day: 10, hour: 10))!
        let today = cal.startOfDay(for: now)

        func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
            cal.date(from: DateComponents(year: year, month: month, day: day))!
        }

        func make(
            _ title: String, _ symbol: String, _ hex: String,
            end: Date, span: Int = 30, repeats: Recurrence? = nil
        ) -> CountdownEvent {
            var e = CountdownEvent()
            e.title = title
            e.symbol = symbol
            e.colorHex = hex
            e.end = end
            e.start = cal.date(byAdding: .day, value: -span, to: end)!
            e.recurrence = repeats
            return e
        }

        func countUp(_ title: String, _ symbol: String, _ hex: String, started: Date) -> CountdownEvent {
            var e = CountdownEvent()
            e.title = title
            e.symbol = symbol
            e.colorHex = hex
            e.start = started
            e.end = started
            e.countsUp = true
            return e
        }

        // Mirrors the demo events in DayslatsApp plus a few dates across the
        // rest of the year so the 365-day slat grid shows one-offs, monthly
        // repeats, a yearly repeat, a count-up start date, and both Ink & Fog.
        let events = [
            make("Product launch", "flag.checkered", "#F5B700", end: cal.date(byAdding: .day, value: 3, to: today)!),
            make("Trip to Lisbon", "airplane", "#12735F", end: cal.date(byAdding: .day, value: 9, to: today)!, span: 60),
            make("Rent", "banknote.fill", "#D43A8C", end: date(2026, 12, 1), span: 30, repeats: .monthly),
            make("Thesis deadline", "graduationcap.fill", "#F27B21", end: cal.date(byAdding: .day, value: 42, to: today)!, span: 120),
            make("Dentist", "cross.case.fill", "#E3E6EA", end: date(2027, 5, 5), span: 30),
            make("Birthday", "gift.fill", "#17171C", end: date(2027, 6, 8), span: 365, repeats: .yearly),
            make("Summer holiday", "sun.max.fill", "#2346E8", end: date(2027, 7, 24), span: 90),
            make("Conference", "music.note", "#6B3FA0", end: date(2027, 10, 14), span: 60),
            make("Christmas", "sparkles", "#E23D28", end: date(2027, 12, 25), span: 60, repeats: .yearly),
            countUp("Running", "figure.run", "#E23D28", started: date(2027, 1, 18)),
        ]

        let renderer = ImageRenderer(content: Sheet(events: events, now: now, dark: args.contains("--dark")))
        renderer.scale = 2
        guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
        else { fatalError("could not render") }
        try! png.write(to: URL(fileURLWithPath: args[1]))
    }
}
