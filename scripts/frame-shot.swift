// Frames a window picture for the README: round corners, a hairline, a soft
// shadow and coloured traffic lights, on a clear ground. A bare picture of a
// light window has no edge of its own and melts into a white page.
// `Dayslats --snapshot` writes the bare pictures; frame each one once.
// Build and run from the repository root:
//   swiftc scripts/frame-shot.swift -o build/frame-shot
//   build/frame-shot bare.png docs/window-light.png
//   build/frame-shot bare-dark.png docs/window-dark.png --dark
import AppKit

let args = CommandLine.arguments
guard args.count >= 3 else { fatalError("usage: frame-shot in.png out.png [--dark]") }
let dark = args.contains("--dark")

guard let source = NSImage(contentsOfFile: args[1]),
      let shot = source.cgImage(forProposedRect: nil, context: nil, hints: nil)
else { fatalError("cannot read \(args[1])") }

// The pictures are taken at two pixels a point.
let margin: CGFloat = 96, radius: CGFloat = 36
let width = CGFloat(shot.width), height = CGFloat(shot.height)
let canvas = CGSize(width: width + margin * 2, height: height + margin * 2)

guard let context = CGContext(
    data: nil, width: Int(canvas.width), height: Int(canvas.height), bitsPerComponent: 8,
    bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
else { fatalError("cannot draw") }

// Slightly above centre, so the shadow has room to fall.
let frame = CGRect(x: margin, y: margin + 14, width: width, height: height)
let outline = CGPath(roundedRect: frame, cornerWidth: radius, cornerHeight: radius, transform: nil)

context.saveGState()
context.setShadow(
    offset: CGSize(width: 0, height: -22), blur: 60,
    color: CGColor(gray: 0, alpha: dark ? 0.55 : 0.26))
context.setFillColor(dark ? CGColor(gray: 0.12, alpha: 1) : CGColor(gray: 1, alpha: 1))
context.addPath(outline)
context.fillPath()
context.restoreGState()

context.saveGState()
context.addPath(outline)
context.clip()
context.draw(shot, in: frame)

// The window is not the key window while it is pictured, so its lights are grey.
let lights: [(CGFloat, CGColor)] = [
    (32, CGColor(srgbRed: 1.00, green: 0.37, blue: 0.34, alpha: 1)),
    (78, CGColor(srgbRed: 1.00, green: 0.74, blue: 0.18, alpha: 1)),
    (124, CGColor(srgbRed: 0.16, green: 0.78, blue: 0.25, alpha: 1)),
]
if !args.contains("--no-lights") {
    for (x, colour) in lights {
        context.setFillColor(colour)
        context.fillEllipse(in: CGRect(x: frame.minX + x - 13, y: frame.maxY - 32 - 13, width: 26, height: 26))
    }
}
context.restoreGState()

context.addPath(CGPath(
    roundedRect: frame.insetBy(dx: 1, dy: 1), cornerWidth: radius - 1, cornerHeight: radius - 1, transform: nil))
context.setStrokeColor(dark ? CGColor(gray: 1, alpha: 0.22) : CGColor(gray: 0, alpha: 0.16))
context.setLineWidth(2)
context.strokePath()

guard let image = context.makeImage(),
      let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
else { fatalError("cannot write") }
try! png.write(to: URL(fileURLWithPath: args[2]))
