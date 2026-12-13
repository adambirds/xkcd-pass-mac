// Draws the XKCDPass app icon (four stacked word tiles ending in two
// digits, the shape of a passphrase) and writes a 1024px PNG.
// Usage: swift scripts/make-icon.swift <output.png> [dev]
// "dev" adds a yellow DEV band, for local builds ("XKCDPass Dev").
import AppKit

let size: CGFloat = 1024
let out = CommandLine.arguments.dropFirst().first ?? "icon.png"
let dev = CommandLine.arguments.dropFirst(2).first == "dev"

let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()
let ctx = NSGraphicsContext.current!.cgContext

// Rounded base: deep indigo to teal.
let inset: CGFloat = 100
let base = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
let basePath = CGPath(roundedRect: base, cornerWidth: 185, cornerHeight: 185, transform: nil)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 30, color: NSColor.black.withAlphaComponent(0.35).cgColor)
ctx.addPath(basePath)
ctx.setFillColor(NSColor.black.cgColor)
ctx.fillPath()
ctx.restoreGState()
ctx.saveGState()
ctx.addPath(basePath)
ctx.clip()
let colours = [
    NSColor(red: 0.18, green: 0.16, blue: 0.48, alpha: 1).cgColor,
    NSColor(red: 0.05, green: 0.42, blue: 0.50, alpha: 1).cgColor,
]
let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colours as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: size), end: CGPoint(x: size, y: 0), options: [])

// Word tiles, alternating white and mint, like the app colours words.
let rows: [(CGFloat, NSColor)] = [
    (520, .white),
    (420, NSColor(red: 0.55, green: 0.95, blue: 0.85, alpha: 1)),
    (580, .white),
    (360, NSColor(red: 0.55, green: 0.95, blue: 0.85, alpha: 1)),
]
let tileHeight: CGFloat = 96, gap: CGFloat = 40, left: CGFloat = 212
var y = size / 2 + (tileHeight * 2 + gap * 1.5) - tileHeight
for (width, colour) in rows {
    let rect = CGRect(x: left, y: y, width: width, height: tileHeight)
    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 48, cornerHeight: 48, transform: nil))
    ctx.setFillColor(colour.cgColor)
    ctx.fillPath()
    y -= tileHeight + gap
}
// Two orange digit tiles after the last word.
y += tileHeight + gap
for i in 0..<2 {
    let rect = CGRect(x: left + 360 + 36 + CGFloat(i) * 116, y: y, width: 96, height: tileHeight)
    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 30, cornerHeight: 30, transform: nil))
    ctx.setFillColor(NSColor(red: 1, green: 0.62, blue: 0.2, alpha: 1).cgColor)
    ctx.fillPath()
}

if dev {
    let band = CGRect(x: 0, y: inset, width: size, height: 150)
    ctx.setFillColor(NSColor(red: 0.98, green: 0.85, blue: 0.1, alpha: 1).cgColor)
    ctx.fill(band)
    let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 110, weight: .heavy),
        .foregroundColor: NSColor.black,
    ]
    let text = NSAttributedString(string: "DEV", attributes: attrs)
    let ts = text.size()
    text.draw(at: NSPoint(x: (size - ts.width) / 2, y: band.midY - ts.height / 2))
}
ctx.restoreGState()
image.unlockFocus()

let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print(out)
