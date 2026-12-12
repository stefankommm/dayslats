// Draws the banner at the top of the README, which is also the picture GitHub
// shows when the repository is shared (Settings > Social preview).
// Build and run from the repository root:
//   swiftc -parse-as-library Sources/Shared/*.swift scripts/render-social-preview.swift -o build/render-social-preview
//   build/render-social-preview docs/social-preview.png
import AppKit
import SwiftUI

/// The app icon, as scripts/make-icon.swift draws it.
struct AppIcon: View {
    var size: CGFloat

    var body: some View {
        HStack(spacing: size * 0.027) {
            ForEach(0..<9, id: \.self) { index in
                Rectangle().fill(.white.opacity(index < 6 ? 1 : 0.3))
            }
        }
        .frame(width: size * 0.635, height: size * 0.485)
        .frame(width: size, height: size)
        .background(Color(hex: "#2346E8"))
        .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
    }
}

/// A widget as the desktop shows it from macOS 26: lit from above, with the
/// top and bottom edges catching the light.
struct Widget: View {
    let event: CountdownEvent
    let now: Date
    var wide = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 27, style: .continuous)
        EventCard(event: event, now: now, wide: wide)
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
    }
}

struct Banner: View {
    let events: [String: CountdownEvent]
    let now: Date

    /// Rows of widgets, each a list of (event, wide). They run off the top,
    /// the bottom and the right edge.
    private let rows: [[(String, Bool)]] = [
        [("exam", false), ("wedding", true), ("birthday", false)],
        [("newyear", true), ("launch", false), ("trip", false)],
        [("thesis", false), ("trip", true), ("wedding", false)],
        [("launch", true), ("birthday", false), ("newyear", false)],
    ]

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(hex: "#1E1E20")
            VStack(alignment: .leading, spacing: 16) {
                ForEach(0..<rows.count, id: \.self) { index in
                    HStack(spacing: 16) {
                        ForEach(0..<rows[index].count, id: \.self) { column in
                            let item = rows[index][column]
                            Widget(event: events[item.0]!, now: now, wide: item.1)
                        }
                    }
                    .offset(x: index.isMultiple(of: 2) ? 44 : 0)
                }
            }
            .scaleEffect(1.2, anchor: .topLeading)
            .offset(x: 592, y: -128)

            VStack(alignment: .leading, spacing: 0) {
                AppIcon(size: 132)
                Text("Dayslats")
                    .font(Face.title(92))
                    .padding(.top, 34)
                Text("Not long now.")
                    .font(Face.title(34))
                    .padding(.top, 2)
                Text("Countdowns for macOS, in a window,\nthe menu bar and desktop widgets.")
                    .font(Face.text(24))
                    .lineSpacing(5)
                    .opacity(0.62)
                    .padding(.top, 22)
            }
            .foregroundStyle(.white)
            .padding(.leading, 76)
            .frame(height: 640)
        }
        .frame(width: 1280, height: 640, alignment: .topLeading)
        .clipped()
    }
}

@main
struct RenderSocialPreview {
    @MainActor
    static func main() {
        let args = CommandLine.arguments
        guard args.count > 1 else { fatalError("usage: render-social-preview out.png") }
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
            "newyear": make("New Year", "sparkles", "#2346E8", .bar, left: 27, span: 365),
            "thesis": make("Thesis deadline", "graduationcap.fill", "#F27B21", .dots, left: 42, span: 120),
            "trip": make("Trip to Lisbon", "airplane", "#12735F", .gradient, left: 9, span: 60),
            "launch": make("Product launch", "flag.checkered", "#F5B700", .ring, left: 3, span: 30),
            "birthday": make("Birthday", "gift.fill", "#17171C", .number, left: 118, span: 365),
            "wedding": make("Wedding", "heart.fill", "#D43A8C", .bar, left: 64, span: 200),
            "exam": make("Exam week", "book.fill", "#6B3FA0", .ring, left: 12, span: 45),
        ]
        // Noon, so that every card counts whole days whatever the time of the build.
        let now = cal.date(byAdding: .hour, value: 12, to: today)!
        let renderer = ImageRenderer(content: Banner(events: events, now: now))
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { fatalError("could not render") }
        try! png.write(to: URL(fileURLWithPath: args[1]))
    }
}
