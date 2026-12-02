import AppKit
// Ícone estilo Terminal.app: janela grafite com ">_" e um pontinho laranja (aba esperando você).
let out = CommandLine.arguments[1]
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px) / 1024
    let body = NSRect(x: 100*s, y: 100*s, width: 824*s, height: 824*s)
    let path = NSBezierPath(roundedRect: body, xRadius: 185*s, yRadius: 185*s)
    NSColor(white: 0.86, alpha: 1).setFill(); path.fill()
    let screen = NSRect(x: 150*s, y: 150*s, width: 724*s, height: 640*s)
    NSColor(white: 0.11, alpha: 1).setFill()
    NSBezierPath(roundedRect: screen, xRadius: 70*s, yRadius: 70*s).fill()
    let font = NSFont.monospacedSystemFont(ofSize: 250*s, weight: .bold)
    let attr: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor(white: 0.96, alpha: 1)]
    (">_" as NSString).draw(at: NSPoint(x: 215*s, y: 430*s), withAttributes: attr)
    NSColor.systemOrange.setFill()
    NSBezierPath(ovalIn: NSRect(x: 735*s, y: 815*s, width: 70*s, height: 70*s)).fill()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}
for (name, px) in [("16x16",16),("16x16@2x",32),("32x32",32),("32x32@2x",64),("128x128",128),("128x128@2x",256),("256x256",256),("256x256@2x",512),("512x512",512),("512x512@2x",1024)] {
    try! draw(px).write(to: URL(fileURLWithPath: "\(out)/icon_\(name).png"))
}
