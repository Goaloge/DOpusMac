import AppKit

/// Optionen der Suchen-Anfrage des Textanzeigers (Screenshot des Nutzers)
extension Requester {
    static let optNames = ["Keine Groß- und Kleinschreibung", "Fragezeichen als Joker zulassen", "Nur ganze (ungebrochene) Worte finden"]
    static func optRect(_ k: Int) -> (Int, Int, Int, Int) { (15, 41 + k * 13, 23, 11) }
    mutating func optsPress(_ px: Int, _ py: Int) {
        guard var o = opts else { return }
        for k in 0..<3 { let (bx, by, bw, bh) = Requester.optRect(k); let rx = px - x, ry = py - y
            if rx >= bx, rx < bx + 200, ry >= by, ry < by + bh { o[k].toggle() }; _ = bw }
        opts = o
    }
}

extension Renderer {
    func drawSearchOpts(_ r: Requester) {
        guard let o = r.opts else { return }
        for k in 0..<3 {
            let (bx, by, bw, bh) = Requester.optRect(k)
            box(r.x + bx, r.y + by, bw, bh, bg: Pen.grey, raised: true)
            if o[k] { for (i, dy) in [5, 6, 7, 6, 5, 4, 3, 2, 1].enumerated() { fill(r.x + bx + 7 + i, r.y + by + dy, 2, 1, Pen.black) } }
            text(Requester.optNames[k], r.x + 46, r.y + by + 2, fg: Pen.black)
        }
    }
}

extension Renderer {
    /// Fortschrittsfenster „Search...“ nach Screenshot: Titel, Balken 0 %–100 %, Zähler, Abbrechen
    func drawSearchProgress(_ r: Requester, _ frac: Double) {
        let x = r.x, y = r.y, w = r.w, h = r.h
        fill(x, y, w, h, Pen.blue)
        fill(x + 2, y + 10, w - 4, h - 12, Pen.black)
        fill(x + 3, y + 10, w - 6, h - 13, Pen.grey)
        text(r.title, x + 4, y + 1, fg: Pen.white)
        fill(x + w - 42, y, 2, 9, Pen.black); fill(x + w - 20, y, 2, 9, Pen.black)
        for (bx, by, bw, bh) in [(x + w - 37, y + 2, 13, 5), (x + w - 15, y + 2, 9, 5)] {
            fill(bx, by, bw, bh, Pen.white)
            fill(bx, by, bw, 1, Pen.black); fill(bx, by + bh - 1, bw, 1, Pen.black)
            fill(bx, by, 1, bh, Pen.black); fill(bx + bw - 1, by, 1, bh, Pen.black)
        }
        // Gruppenrahmen (eingedrückt) mit Balken
        let gx = x + 24, gy = y + 16, gw = w - 48, gh = 35
        fill(gx, gy, gw, 1, Pen.black); fill(gx, gy, 2, gh, Pen.black)
        fill(gx + 2, gy + gh - 1, gw - 2, 1, Pen.white); fill(gx + gw - 2, gy + 1, 2, gh - 1, Pen.white)
        text("0%", gx + 8, gy + 4, fg: Pen.black)
        text("100%", gx + gw - 8 - 4 * L.font, gy + 4, fg: Pen.black)
        let bx = gx + 8 + 3 * L.font, bw = gw - 16 - 8 * L.font
        fill(bx, gy + 3, bw, 1, Pen.black); fill(bx, gy + 3, 2, 10, Pen.black)
        fill(bx + 2, gy + 12, bw - 2, 1, Pen.white); fill(bx + bw - 2, gy + 4, 2, 9, Pen.white)
        let fw = Int(Double(bw - 6) * max(0, min(1, frac)))
        fill(bx + 3, gy + 4, fw, 8, Pen.blue)
        fill(bx + 3 + fw, gy + 4, bw - 6 - fw, 8, Pen.grey)
        for (i, ln) in r.lines.prefix(1).enumerated() { _ = i; textCentered(ln, gx, gy + 18, gw, 10, fg: Pen.black) }
        // Button
        let b = x + r.btnX(0), by = y + r.btnY, bww = r.btnWidths[0]
        let down = r.pressed == 0 && r.hot == 0
        box(b, by, bww, 12, bg: Pen.grey, raised: !down)
        textCentered("Abbrechen", b, by + (down ? 1 : 0), bww, 12, fg: Pen.black)
    }
}
