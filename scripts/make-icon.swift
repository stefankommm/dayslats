// Draws the app icon to a 1024x1024 PNG. Usage: swift make-icon.swift out.png
import AppKit

let size = 1024.0
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()

let inset = 100.0
let tile = NSRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
let tilePath = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)
NSColor(srgbRed: 0x23 / 255.0, green: 0x46 / 255.0, blue: 0xE8 / 255.0, alpha: 1).setFill()
tilePath.fill()

// A row of day slats: the ones already passed are solid, the rest dimmed.
let count = 9
let filled = 6
let margin = 150.0
let gap = 22.0
let slatWidth = (tile.width - margin * 2 - gap * Double(count - 1)) / Double(count)
let slatHeight = 400.0
for index in 0..<count {
    let rect = NSRect(
        x: tile.minX + margin + Double(index) * (slatWidth + gap),
        y: tile.midY - slatHeight / 2, width: slatWidth, height: slatHeight)
    NSColor.white.withAlphaComponent(index < filled ? 1 : 0.3).setFill()
    NSBezierPath(rect: rect).fill()
}

image.unlockFocus()

guard let tiff = image.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiff),
      let png = bitmap.representation(using: .png, properties: [:])
else { fatalError("could not render icon") }
try! png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
