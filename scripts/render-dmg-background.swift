// Draws the picture behind the icons in the installer disk image. The whole
// window is one card in the app's own style, with a row of slats running from
// the app to the Applications folder.
// Build and run from the repository root (build.sh does this for you):
//   swiftc -parse-as-library Sources/Shared/*.swift scripts/render-dmg-background.swift -o build/render-dmg-background
//   build/render-dmg-background build/dmg-background.png build/dmg-background@2x.png
import AppKit
import SwiftUI

/// The measurements shared with scripts/dmg-settings.py. Change one, change both.
enum Layout {
    /// What Finder shows of the picture when the window opens. People who
    /// keep the path bar, the status bar or hidden files on see a little less,
    /// and Finder may resize the window, so the colour runs on well past it.
    static let window = CGSize(width: 640, height: 368)
    static let canvas = CGSize(width: 960, height: 640)
    static let iconSize: CGFloat = 112
    /// Centres of the two icons, measured from the top left of the window.
    static let app = CGPoint(x: 170, y: 196)
    static let applications = CGPoint(x: 470, y: 196)
}

struct Background: View {
    // Vermilion is mid-toned: Finder labels the icons in black or in white
    // depending on the system appearance, and both read on it.
    private let surface = Color(hex: "#E23D28")

    var body: some View {
        ZStack(alignment: .topLeading) {
            surface
            sheen
            headline
                .padding(.horizontal, 24)
                .padding(.top, 22)
                .frame(width: Layout.window.width)
            slats
        }
        .frame(width: Layout.canvas.width, height: Layout.canvas.height)
    }

    /// The numeral row of a wide event card. It sits above the icons, where
    /// no Finder bar can cover it.
    private var headline: some View {
        HStack(alignment: .lastTextBaseline, spacing: 7) {
            Text("1").font(Face.numeral(68))
            Text("drag left").font(Face.text(13)).opacity(0.85)
            Spacer()
            Text("Not long now.").font(Face.text(13)).opacity(0.85)
        }
        .padding(.bottom, -68 * 0.2)
        .foregroundStyle(.white)
    }

    /// The way from one icon to the other, drawn as time is on a card: the
    /// slats already covered are solid, the ones still ahead are dimmed.
    private var slats: some View {
        let gap: CGFloat = 26
        let left = Layout.app.x + Layout.iconSize / 2 + gap
        let right = Layout.applications.x - Layout.iconSize / 2 - gap
        let count = 20
        let filled = 13
        return HStack(spacing: 3) {
            ForEach(0..<count, id: \.self) { index in
                Rectangle().opacity(index < filled ? 1 : 0.28)
            }
        }
        .foregroundStyle(.white)
        .frame(width: right - left, height: 40)
        .offset(x: left, y: Layout.app.y - 20)
    }

    /// The light from above that the widget previews carry in the app's
    /// window. It fades out over the height of the window and stays level below.
    private var sheen: some View {
        let fold = Layout.window.height / Layout.canvas.height
        return LinearGradient(
            stops: [
                .init(color: .white.opacity(0.16), location: 0),
                .init(color: .white.opacity(0.10), location: fold / 2),
                .init(color: .white.opacity(0.05), location: fold),
                .init(color: .white.opacity(0.05), location: 1),
            ], startPoint: .top, endPoint: .bottom)
    }
}

@main
struct RenderDMGBackground {
    @MainActor
    static func main() {
        let args = CommandLine.arguments
        guard args.count == 3 else { fatalError("usage: render-dmg-background out.png out@2x.png") }
        for (path, scale) in [(args[1], 1.0), (args[2], 2.0)] {
            let renderer = ImageRenderer(content: Background())
            renderer.scale = scale
            guard let image = renderer.cgImage,
                  let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
            else { fatalError("could not render") }
            try! png.write(to: URL(fileURLWithPath: path))
        }
    }
}
