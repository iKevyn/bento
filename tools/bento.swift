import AppKit
// Logo do Bento: caixa de laca vermelha com 3 potes (arroz com cursor, salmão, alga), fundo transparente, 1024×1024.
// Uso: swift tools/bento.swift <saida.png>
let n = 1024
let ctx = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0,
  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
func c(_ v: UInt32) -> CGColor {
  CGColor(srgbRed: CGFloat((v >> 16) & 0xff) / 255, green: CGFloat((v >> 8) & 0xff) / 255, blue: CGFloat(v & 0xff) / 255, alpha: 1)
}
// coordenadas no espaço do mock (120×120) com y pra baixo
let s = 1024.0 / 120.0
func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double, _ col: UInt32) {
  let rect = CGRect(x: x * s, y: Double(n) - (y + h) * s, width: w * s, height: h * s)
  ctx.addPath(CGPath(roundedRect: rect, cornerWidth: r * s, cornerHeight: r * s, transform: nil))
  ctx.setFillColor(c(col)); ctx.fillPath()
}
box(14, 18, 92, 84, 22, 0xc2412d)   // laca
box(22, 26, 76, 68, 15, 0x2b1d17)   // fundo da caixa
box(28, 32, 34, 56, 10, 0xfffaf2)   // arroz
box(66, 32, 26, 26, 9, 0xf1b9a8)    // salmão
box(66, 62, 26, 26, 9, 0x9cc48a)    // alga
box(38, 51, 10, 17, 2, 0xc2412d)    // cursor ▍
let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
