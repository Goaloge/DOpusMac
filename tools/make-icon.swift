// Erzeugt das App-Icon (1024x1024 PNG) frei nachgezeichnet nach dem Boxcover von Directory Opus 4:
// graue Schachtel, orange Festplatte mit Arm, gelber „OPUS“-Schriftzug, grünes Bedienfeld mit rotem Knopf.
// Aufruf: swift tools/make-icon.swift out.png
import AppKit

let S: CGFloat = 1024
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(S), pixelsHigh: Int(S), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
let gc = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = gc
let ctx = gc.cgContext
ctx.translateBy(x: 0, y: S); ctx.scaleBy(x: S / 100, y: -S / 100)   // Raster 100x100, y nach unten
gc.shouldAntialias = true

func col(_ h: UInt32, _ a: CGFloat = 1) -> CGColor { CGColor(red: CGFloat((h >> 16) & 255) / 255, green: CGFloat((h >> 8) & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a) }
func fillPath(_ p: CGPath, _ c: CGColor) { ctx.addPath(p); ctx.setFillColor(c); ctx.fillPath() }
func ellipse(_ r: CGRect, _ c: CGColor) { fillPath(CGPath(ellipseIn: r, transform: nil), c) }
func poly(_ pts: [(CGFloat, CGFloat)], _ c: CGColor) {
    let p = CGMutablePath(); p.move(to: CGPoint(x: pts[0].0, y: pts[0].1))
    for q in pts.dropFirst() { p.addLine(to: CGPoint(x: q.0, y: q.1)) }
    p.closeSubpath(); fillPath(p, c)
}

let box = CGRect(x: 6, y: 6, width: 88, height: 88)
let boxPath = CGPath(roundedRect: box, cornerWidth: 19.5, cornerHeight: 19.5, transform: nil)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -1.2), blur: 3, color: col(0x000000, 0.45))
fillPath(boxPath, col(0xC9C9CB))
ctx.restoreGState()
ctx.addPath(boxPath); ctx.clip()
// Schachtel: hellgrau mit dunklerer Fußzone
ctx.setFillColor(col(0xD2D2D4)); ctx.fill(box)
poly([(6, 6), (60, 6), (6, 50)], col(0xE2E2E4))
// grünes Dreieck links unten im Hintergrund
poly([(6, 60), (30, 74), (6, 82)], col(0x1E6B43))
// Festplatte: orange Ellipse, Spiegelscheibe, Arm
ctx.saveGState()
ctx.translateBy(x: 50, y: 46); ctx.rotate(by: -0.17)
ellipse(CGRect(x: -40, y: -27, width: 80, height: 54), col(0xF07F20))
ellipse(CGRect(x: -36, y: -23, width: 72, height: 46), col(0xF58E2C))
ellipse(CGRect(x: -3, y: -8, width: 40, height: 22), col(0xE9E9EB))      // Plattenkopf (grau/weiß)
ellipse(CGRect(x: 5, y: -2, width: 24, height: 12), col(0xB9B9BC))
ctx.restoreGState()
// Arm der Festplatte
poly([(14, 62), (18, 58), (54, 60), (74, 50), (78, 54), (58, 68), (20, 68)], col(0xDCDCDE))
ellipse(CGRect(x: 12, y: 59, width: 7, height: 7), col(0xA8A8AC))
// Gelber Schriftzug OPUS (fett, leicht geneigt, dunkle Kontur)
func letter(_ s: String, x: CGFloat, y: CGFloat, size: CGFloat) {
    ctx.saveGState()
    ctx.translateBy(x: x, y: y)
    ctx.scaleBy(x: 1, y: -1)
    let font = NSFont(name: "Arial-Black", size: size) ?? NSFont.systemFont(ofSize: size, weight: .black)
    let a: [NSAttributedString.Key: Any] = [.font: font, .strokeColor: NSColor(cgColor: col(0x2A2A2A))!, .strokeWidth: -8.0, .foregroundColor: NSColor(cgColor: col(0xFFF000))!]
    NSAttributedString(string: s, attributes: a).draw(at: .zero)
    ctx.restoreGState()
}
ctx.saveGState()
ctx.translateBy(x: 0, y: 0); ctx.concatenate(CGAffineTransform(a: 1, b: 0, c: -0.16, d: 1, tx: 0, ty: 0))
letter("OPUS", x: 32, y: 40, size: 19)
ctx.restoreGState()
// Grünes Bedienfeld unten mit weißem Taster und rotem Knopf
let panel = CGRect(x: 6, y: 74, width: 88, height: 20)
ctx.setFillColor(col(0x216E47)); ctx.fill(panel)
ctx.setFillColor(col(0x144A30)); ctx.fill(CGRect(x: 6, y: 74, width: 88, height: 1.2))
let key = CGPath(roundedRect: CGRect(x: 22, y: 77, width: 14, height: 11), cornerWidth: 1.5, cornerHeight: 1.5, transform: nil)
fillPath(key, col(0xF2F2F2))
let plate = CGPath(roundedRect: CGRect(x: 52, y: 76, width: 30, height: 15), cornerWidth: 2, cornerHeight: 2, transform: nil)
fillPath(plate, col(0xBDBDC0))
ellipse(CGRect(x: 59, y: 77, width: 16, height: 13), col(0xD6261B))
ellipse(CGRect(x: 63, y: 80, width: 8, height: 7), col(0xF2D2CE))
// Kleine blaue Diskette oben links
ctx.saveGState(); ctx.translateBy(x: 11, y: 12); ctx.rotate(by: 0.25); ctx.scaleBy(x: 0.8, y: 0.8)
fillPath(CGPath(roundedRect: CGRect(x: 0, y: 0, width: 17, height: 17), cornerWidth: 1.2, cornerHeight: 1.2, transform: nil), col(0x2B4FA8))
ctx.setFillColor(col(0xE6E6E8)); ctx.fill(CGRect(x: 3, y: 0, width: 11, height: 7))
ctx.setFillColor(col(0xF0D020)); ctx.fill(CGRect(x: 2, y: 10, width: 13, height: 5))
ctx.restoreGState()
ctx.resetClip()
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
