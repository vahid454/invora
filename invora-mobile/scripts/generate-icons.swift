import AppKit
import Foundation

// Code-native Invora monogram. All generated assets stay in this mobile project.
let folder = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("assets/images")
let pine = NSColor(srgbRed: 18/255, green: 63/255, blue: 49/255, alpha: 1)
let lime = NSColor(srgbRed: 201/255, green: 220/255, blue: 84/255, alpha: 1)
func render(_ name: String, background: Bool, mark: Bool) throws {
    let size = NSSize(width: 1024, height: 1024)
    let image = NSImage(size: size)
    image.lockFocus()
    if background { pine.setFill(); NSBezierPath(rect: NSRect(origin: .zero, size: size)).fill() }
    if mark {
        NSColor.white.setFill()
        NSBezierPath(roundedRect: NSRect(x: 370, y: 230, width: 164, height: 390), xRadius: 65, yRadius: 65).fill()
        let curve = NSBezierPath()
        curve.move(to: NSPoint(x: 452, y: 230)); curve.curve(to: NSPoint(x: 702, y: 350), controlPoint1: NSPoint(x: 580, y: 220), controlPoint2: NSPoint(x: 662, y: 270))
        NSColor.white.setStroke()
        curve.lineWidth = 100; curve.lineCapStyle = .round; curve.stroke()
        lime.setFill(); NSBezierPath(ovalIn: NSRect(x: 370, y: 685, width: 164, height: 164)).fill()
    }
    image.unlockFocus()
    guard let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff), let png = bitmap.representation(using: .png, properties: [:]) else { throw NSError(domain: "InvoraIcons", code: 1) }
    try png.write(to: folder.appendingPathComponent(name))
}
try render("invora-icon.png", background: true, mark: true)
try render("invora-foreground.png", background: false, mark: true)
try render("invora-monochrome.png", background: false, mark: true)
print("Invora branded icons generated.")
