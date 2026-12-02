import AppKit
// Ícone novo do Bento. Uso: swift tools/bento2.swift <a|b> <saida.png>
// a = onigiri com carinha (vetor), b = balão de conversa laca com onigiri pixel dentro
let n = 1024.0
let ctx = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0,
  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
func c(_ v: UInt32, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: CGFloat((v >> 16) & 0xff)/255, green: CGFloat((v >> 8) & 0xff)/255, blue: CGFloat(v & 0xff)/255, alpha: a) }
ctx.translateBy(x: 0, y: n); ctx.scaleBy(x: 1, y: -1) // y pra baixo
let LACA: UInt32 = 0xc2412d, ARROZ: UInt32 = 0xfffaf2, NORI: UInt32 = 0x2b1d17, BOCH: UInt32 = 0xf1a08f
func fill(_ p: CGPath, _ col: UInt32) { ctx.addPath(p); ctx.setFillColor(c(col)); ctx.fillPath() }
func rr(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double) -> CGPath { CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil) }
func ell(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> CGPath { CGPath(ellipseIn: CGRect(x: x, y: y, width: w, height: h), transform: nil) }
// triângulo arredondado
func tri(_ cx: Double, _ top: Double, _ w: Double, _ h: Double, _ r: Double) -> CGPath {
  let p = CGMutablePath(); let a = CGPoint(x: cx, y: top), b = CGPoint(x: cx + w/2, y: top + h), d = CGPoint(x: cx - w/2, y: top + h)
  p.move(to: CGPoint(x: (a.x + d.x)/2, y: (a.y + d.y)/2))
  p.addArc(tangent1End: a, tangent2End: b, radius: r * 0.9); p.addArc(tangent1End: b, tangent2End: d, radius: r); p.addArc(tangent1End: d, tangent2End: a, radius: r); p.closeSubpath(); return p
}
let mode = CommandLine.arguments[1]
if mode == "a" {
  let t = tri(512, 150, 760, 700, 190)
  fill(t, ARROZ)
  ctx.saveGState(); ctx.addPath(t); ctx.clip()
  fill(rr(312, 640, 400, 260, 30), NORI)          // nori
  ctx.restoreGState()
  ctx.setStrokeColor(c(LACA)); ctx.setLineWidth(26); ctx.addPath(t); ctx.strokePath()
  fill(ell(390, 470, 46, 62), NORI); fill(ell(588, 470, 46, 62), NORI)   // olhos
  fill(ell(402, 480, 16, 18), ARROZ); fill(ell(600, 480, 16, 18), ARROZ) // brilho
  fill(ell(322, 548, 76, 40), BOCH); fill(ell(626, 548, 76, 40), BOCH)   // bochechas
  let m = CGMutablePath(); m.move(to: CGPoint(x: 486, y: 556)); m.addQuadCurve(to: CGPoint(x: 538, y: 556), control: CGPoint(x: 512, y: 590))
  ctx.setStrokeColor(c(NORI)); ctx.setLineWidth(16); ctx.setLineCap(.round); ctx.addPath(m); ctx.strokePath()
} else {
  // balão laca
  let b = CGMutablePath(); b.addPath(rr(120, 150, 784, 620, 190))
  b.move(to: CGPoint(x: 260, y: 700)); b.addLine(to: CGPoint(x: 210, y: 900)); b.addLine(to: CGPoint(x: 420, y: 740)); b.closeSubpath()
  fill(b, LACA)
  // onigiri pixel 12×11
  let px = [
    "....AAAA....",
    "...AAAAAA...",
    "..AAAAAAAA..",
    "..AEAAAAEA..",
    ".AAEAAAAEAA.",
    ".ABAAAAAABA.",
    "AAAAAMMAAAAA",
    "AAANNNNNNAAA",
    "AAANNNNNNAAA",
    "AAANNNNNNAAA",
    ".AANNNNNNAA.",
  ]
  let cell = 38.0, ox = 512 - 6 * cell, oy = 460 - 5.5 * cell
  for (j, row) in px.enumerated() { for (i, ch) in row.enumerated() {
    let col: UInt32? = ch == "A" ? ARROZ : ch == "N" ? NORI : ch == "E" ? NORI : ch == "B" ? BOCH : ch == "M" ? NORI : nil
    if let col { fill(CGPath(rect: CGRect(x: ox + Double(i) * cell, y: oy + Double(j) * cell, width: cell + 0.5, height: cell + 0.5), transform: nil), col) }
  }}
}
let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
