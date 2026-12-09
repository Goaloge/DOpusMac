import AppKit

/// Zeichnet das Hauptfenster in logischen Pixeln (Ursprung oben links, y nach unten).
/// Formen nach Pixelmessung an echten DOpus-4.16-Screenshots (siehe SPEC.md, Abschnitt 16).
struct Renderer {
    let ctx: CGContext

    // MARK: Primitive

    func fill(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ pen: Int) {
        guard w > 0, h > 0 else { return }
        ctx.setFillColor(Pen.colors[pen])
        ctx.fill(CGRect(x: x, y: y, width: w, height: h))
    }

    /// Amiga-Hires-Bevel: senkrechte Kanten 2 px breit, waagrechte 1 px hoch.
    /// Angehoben: weiß oben/links, schwarz unten/rechts. Eingedrückt: vertauscht.
    func bevel(_ x: Int, _ y: Int, _ w: Int, _ h: Int, raised: Bool = true) {
        let hi = raised ? Pen.white : Pen.black
        let lo = raised ? Pen.black : Pen.white
        let e = L.edgeW
        fill(x, y, w - e, 1, hi)               // oben
        fill(x, y, e, h - 1, hi)               // links
        fill(x, y + h - 1, w, 1, lo)           // unten
        fill(x + w - e, y, e, h, lo)           // rechts
    }

    func box(_ x: Int, _ y: Int, _ w: Int, _ h: Int, bg: Int, raised: Bool = true) {
        fill(x, y, w, h, bg)
        bevel(x, y, w, h, raised: raised)
    }

    static func textWidth(_ s: String) -> Int { s.count * L.font }

    func text(_ s: String, _ x: Int, _ y: Int, fg: Int, bg: Int? = nil) {
        if let bg { fill(x, y, Renderer.textWidth(s), L.font, bg) }
        ctx.setFillColor(Pen.colors[fg])
        var cx = x
        for ch in s.unicodeScalars {
            let code = Int(ch.value)
            let glyph = topaz8[code < 256 ? code : 63]
            for row in 0..<8 {
                let bits = glyph[row]
                if bits == 0 { continue }
                for col in 0..<8 where (bits >> UInt8(col)) & 1 == 1 {
                    ctx.fill(CGRect(x: cx + col, y: y + row, width: 1, height: 1))
                }
            }
            cx += L.font
        }
    }

    func textCentered(_ s: String, _ x: Int, _ y: Int, _ w: Int, _ h: Int, fg: Int) {
        let tw = Renderer.textWidth(s)
        text(s, x + max(0, (w - tw) / 2), y + (h - L.font) / 2, fg: fg)
    }

    func clipped(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ body: () -> Void) {
        ctx.saveGState()
        ctx.clip(to: CGRect(x: x, y: y, width: w, height: h))
        body()
        ctx.restoreGState()
    }

    /// Pfeilbox mit dünnem Winkel (Chevron): 5 Zeilen hoch, je Zeile 1 px Versatz, Linien 2 px breit.
    func arrow(_ x: Int, _ y: Int, _ w: Int, _ h: Int, dir: Character, pressed: Bool = false) {
        box(x, y, w, h, bg: Pen.grey, raised: !pressed)
        let ix = x + L.edgeW, iw = w - 2 * L.edgeW          // Innenfläche
        let iy = y + 1, ih = h - 2
        let cx = ix + iw / 2, cy = iy + ih / 2
        switch dir {
        case "u":
            for k in 0..<5 {
                fill(cx - 1 - k, cy - 2 + k, 2, 1, Pen.black)
                fill(cx + k - 1 + 1, cy - 2 + k, 2, 1, Pen.black)
            }
        case "d":
            for k in 0..<5 {
                fill(cx - 1 - k, cy + 2 - k, 2, 1, Pen.black)
                fill(cx + k, cy + 2 - k, 2, 1, Pen.black)
            }
        case "l":
            for r in -4...4 { fill(cx - 4 + abs(r) * 2 - 1, cy + r, 2, 1, Pen.black) }
        default:
            for r in -4...4 { fill(cx + 4 - abs(r) * 2 - 1, cy + r, 2, 1, Pen.black) }
        }
    }

    // MARK: Gesamtbild

    func draw(_ s: AppState, clockText: String) {
        if s.config != nil { drawConfig(s); drawRequester(s); return }
        fill(0, 0, L.width, L.height, Pen.grey)
        drawTitleBar(s)
        drawStatus(s)
        for i in 0..<2 { drawLister(s, i) }
        drawMiddle(s)
        drawGadgets(s)
        drawClock(s, clockText)
        drawBufferList(s)
        drawMenus(s)
        if let v = ViewerWin.current { drawViewer(v, state: s) }
        if let p = PrintWin.current { drawPrintDir(p) }
        if let o = OutputWin.current { drawOutput(o) }
        drawRequester(s)
        if let d = DirReq.current { drawDirReq(d) }
    }

    /// Bildschirmleiste (weiß, schwarzer Text) und Fenster-Titelleiste (blau, Statustext).
    func drawTitleBar(_ s: AppState) {
        // Bildschirmleiste: Zeilen 0-9 weiß, 10 schwarze Linie, 11 weiße Linie (gemessen an Screenshot 0005)
        fill(0, 0, L.width, 10, Pen.white)
        fill(0, 10, L.width, 1, Pen.black)
        fill(0, 11, L.width, 1, Pen.white)
        let maxc = (L.width - 100 - 22) / L.font          // Platz rechts von „DOPUS.1“ bis zum Tiefengadget
        let long = false
        // Zu langer Text (z. B. Hilfe-Aufforderung) verdrängt den Bildschirmnamen und nutzt die ganze Leiste
        if !long { text("DOPUS.1", 2, 1, fg: Pen.black) }
        
        // Bildschirm-Tiefengadget rechts: zwei überlappende Rechtecke
        fill(L.width - 22, 0, 2, 9, Pen.black)
        fill(L.width - 17, 2, 9, 5, Pen.white); bevelLine(L.width - 17, 2, 9, 5)
        fill(L.width - 13, 3, 9, 5, Pen.white); bevelLine(L.width - 13, 3, 9, 5)
    }

    private func bevelLine(_ x: Int, _ y: Int, _ w: Int, _ h: Int) {
        fill(x, y, w, 1, Pen.black); fill(x, y + h - 1, w, 1, Pen.black)
        fill(x, y, 1, h, Pen.black); fill(x + w - 1, y, 1, h, Pen.black)
    }

    func drawStatus(_ s: AppState) {
        let y = L.statusY
        fill(0, y, L.width, L.statusH - 1, Pen.blue)
        fill(0, y + L.statusH - 1, L.width, 1, Pen.black)       // Zeile 21
        fill(0, y + L.statusH, L.width, 1, Pen.white)           // Zeile 22
        // Gadget-Trennlinien (2 px schwarz): Schließen links, Zoom/Tiefe rechts
        fill(L.closeW, y, 2, L.statusH - 1, Pen.black)
        fill(L.zoomX, y, 2, L.statusH - 1, Pen.black)
        fill(L.depthX, y, 2, L.statusH - 1, Pen.black)
        // Schließgadget: kleines Quadrat
        fill(7, y + 3, 6, 4, Pen.white); bevelLine(7, y + 3, 6, 4)
        // Zoomgadget: großes Rechteck mit kleinem darin
        bevelLine(L.zoomX + 5, y + 2, 13, 6)
        fill(L.zoomX + 6, y + 3, 11, 4, Pen.white)
        bevelLine(L.zoomX + 6, y + 3, 5, 3)
        // Tiefengadget: zwei überlappende Rechtecke
        bevelLine(L.depthX + 4, y + 2, 9, 5)
        fill(L.depthX + 9, y + 4, 9, 4, Pen.white); bevelLine(L.depthX + 9, y + 4, 9, 4)
        // Titel „DOPUS.1“ links neben dem Schließgadget; Statustext entweder im Titel oder in der grauen Zeile darunter
        if !Options.statusInTitle {
            text("DOPUS.1", L.closeW + 6, y, fg: Pen.white)
            fill(0, L.infoY, L.width, L.infoH + 1, Pen.grey)
            fill(0, L.infoY, L.width, 1, Pen.white)                 // weiße Linie unter der Titelleiste
            fill(0, L.infoY + L.infoH - 1, L.width, 1, Pen.black)   // schwarze Linie unter der Statuszeile
            fill(0, L.infoY + L.infoH, L.width, 1, Pen.white)       // darunter weiß, dann die Disknamen-Leisten
            textCentered(String(s.status.prefix(76)), 2, L.infoY + 1, L.width - 4, L.infoH - 2, fg: Pen.black)
        }
        if Options.statusInTitle {
            if Renderer.textWidth(s.status) > L.zoomX - L.closeW - 6 {
                // Zu langer Text (z. B. Hilfe-Aufforderung): die Gadgets weichen, der Text nutzt die ganze Leiste
                fill(0, y, L.width, L.statusH - 1, Pen.blue)
                textCentered(String(s.status.prefix((L.width - 4) / L.font)), 2, y, L.width - 4, L.statusH - 1, fg: Pen.white)
            } else { textCentered(s.status, L.closeW + 2, y, L.zoomX - L.closeW - 2, L.statusH - 1, fg: Pen.white) }
        }
    }

    func drawLister(_ s: AppState, _ i: Int) {
        let l = s.listers[i]
        let x0 = L.listerX(i), w = L.listerW
        let isActive = (s.active == i)

        // Disk-Name-Leiste
        let dcol = Sys.col(isActive ? 1 : 2)
        let dfg = dcol.fg
        let dbg = dcol.bg
        // Die Disknamen-Leisten reichen in die Mittelspalte: links bis zum Ende der ersten, rechts ab der zweiten Slider-Spalte
        let hx = i == 0 ? 0 : L.midX + L.sliderW + 2, hw = i == 0 ? L.midX + L.sliderW : L.width - hx
        fill(hx, L.diskY, hw, L.diskH, dbg)
        if i == 0 { fill(L.midX + L.sliderW, L.diskY - 1, 2, L.diskH + 1, Pen.black) }
        clipped(hx, L.diskY, hw, L.diskH) {
            text(l.volumeName, hx + 2, L.diskY, fg: dfg)
            let free = l.freeText
            text(free, hx + hw - 2 - Renderer.textWidth(free), L.diskY, fg: dfg)
        }
        // Dateiliste
        fill(x0, L.listY, w, L.listH, Pen.grey)
        let side = min(i, 1), maxS = Fmt.maxScroll(side: side), scrolling = maxS > 0
        l.hx = scrolling ? max(0, min(l.hx, maxS)) : 0
        clipped(x0, L.listY, w, L.listH) {
            for row in 0..<L.lines {
                let idx = l.top + row
                guard idx < l.entries.count else { break }
                let e = l.entries[idx]
                let y = L.listY + row * L.font
                let sel = l.selected.contains(idx)
                let rc = Sys.col(e.isDir ? (sel ? 3 : 4) : (sel ? 5 : 6))
                let fg = rc.fg, bg = rc.bg
                fill(x0, y, w, L.font, bg)
                let cols = Fmt.shown[min(i, 1)].filter { $0 != "Dateiname" }
                let total = cols.reduce(0) { $0 + Fmt.width($1) * L.font + L.font }
                if scrolling {
                    text(String(e.name.prefix(Fmt.lens[0])), x0 + 2 - l.hx, y, fg: fg)
                    var cx = x0 + 2 + Fmt.lens[0] * L.font + L.font - l.hx
                    for a in cols {
                        let cw = Fmt.width(a) * L.font
                        let t = Fmt.text(a, e, side: side, dir: l.url)
                        text(t, a == "Größe" ? cx + cw - Renderer.textWidth(t) : cx, y, fg: fg, bg: bg)
                        cx += cw + L.font
                    }
                    continue
                }
                text(e.name, x0 + 2, y, fg: fg)
                if total > 0 {
                    var cx = x0 + w - 2 - total + L.font
                    fill(cx - L.font, y, total + 2, L.font, bg)
                    for a in cols {
                        let cw = Fmt.width(a) * L.font
                        let t = Fmt.text(a, e, side: min(i, 1), dir: l.url)
                        text(t, a == "Größe" ? cx + cw - Renderer.textWidth(t) : cx, y, fg: fg, bg: bg)
                        cx += cw + L.font
                    }
                }
            }
            if let err = l.error { text(err, x0 + 2, L.listY + 2, fg: Pen.red) }
        }

        // Horizontaler Slider: Pfeilboxen links/rechts, schwarzer Knauf in der Spur
        let hy = L.hsY, aw = 16
        arrow(x0, hy, aw, L.hsH, dir: "l")
        arrow(x0 + w - aw, hy, aw, L.hsH, dir: "r")
        let tx = x0 + aw, tw = w - 2 * aw
        box(tx, hy, tw, L.hsH, bg: Pen.grey)
        let (kx, kw) = Fmt.knob(side: side, hx: l.hx)
        box(tx + L.edgeW + 1 + kx, hy + 2, kw, L.hsH - 4, bg: Pen.black, raised: false)
        fill(tx + L.edgeW + 1 + kx, hy + 2, kw, L.hsH - 4, Pen.black)

        // Pfadfeld mit Puffer-Pfeilen (links vorheriger, rechts nächster Puffer)
        arrow(x0, L.pathY, aw, L.pathH, dir: "l")
        arrow(x0 + w - aw, L.pathY, aw, L.pathH, dir: "r")
        let px = x0 + aw, pw = w - 2 * aw
        let pcol = Sys.col(s.active == i ? 8 : 7)
        box(px, L.pathY, pw, L.pathH, bg: pcol.bg, raised: false)
        clipped(px + L.edgeW, L.pathY + 1, pw - 2 * L.edgeW, L.pathH - 2) {
            let maxc = (pw - 2 * L.edgeW - 2) / L.font
            if s.editLister == i {
                let t = s.editText
                let shown = t.count >= maxc ? String(t.suffix(maxc - 1)) : t
                text(shown, px + L.edgeW + 1, L.pathY + 2, fg: pcol.fg)
                fill(px + L.edgeW + 1 + shown.count * L.font, L.pathY + 2, L.font, L.font, Pen.black)
            } else {
                text(String(l.url.path.prefix(maxc)), px + L.edgeW + 1, L.pathY + 2, fg: pcol.fg)
            }
        }
    }

    func drawMiddle(_ s: AppState) {
        // Trennlinien unter den Disknamen-Leisten über die ganze Breite: schwarz, darunter weiß
        fill(0, L.sepY, L.width, 1, Pen.black)
        fill(0, L.sepY + 1, L.width, 1, Pen.white)
        // Rahmen: links schwarzer, rechts weißer Streifen (2 px) über die ganze Listerhöhe
        fill(L.midX - 2, L.sepY, 2, L.pathY + L.pathH - L.sepY, Pen.black)
        fill(L.midX + 2 * L.sliderW, L.sepY, 2, L.pathY + L.pathH - L.sepY, Pen.white)

        for i in 0..<2 {
            let x = L.midX + i * L.sliderW, w = L.sliderW
            let l = s.listers[i]
            // Pfeilboxen oben und unten (9 Zeilen)
            arrow(x, L.sbTop, w, L.arrowH, dir: "u")
            arrow(x, L.sbBottom - L.arrowH, w, L.arrowH, dir: "d")
            // Spur zwischen den Pfeilen, Knauf schwarz mit 1 px Rand
            let ty = L.sbTop + L.arrowH, th = L.sbBottom - L.arrowH - ty
            box(x, ty, w, th, bg: Pen.grey)
            let total = max(l.entries.count, 1)
            let inner = th - 4
            let knobH = max(8, inner * min(L.lines, total) / max(total, L.lines))
            let range = max(1, total - L.lines)
            let ky = ty + 2 + ((inner - knobH) * min(l.top, range)) / range
            fill(x + L.edgeW + 1, ky, w - 2 * L.edgeW - 4, knobH, Pen.black)
        }
        // Tiny-Buttons P R / S A (so breit wie die Slider-Spalten)
        let tiny: [(String, Int, Int, Int)] = [
            ("P", L.midX, L.hsY, L.hsH), ("R", L.midX + L.sliderW, L.hsY, L.hsH),
            ("S", L.midX, L.pathY, L.pathH), ("A", L.midX + L.sliderW, L.pathY, L.pathH)]
        for (t, x, y, h) in tiny {
            box(x, y, L.sliderW, h, bg: Pen.grey)
            textCentered(t, x, y, L.sliderW, h, fg: Pen.black)
        }
    }

    func drawGadgets(_ s: AppState) {
        // Drive-Buttons (1 Spalte x 6 Zeilen)
        for r in 0..<L.rows {
            let idx = s.driveScroll + r
            let y = L.gadY + r * L.gadH
            box(0, y, L.gadW, L.gadH, bg: Pen.grey)
            if idx < s.drives.count {
                clipped(L.edgeW, y, L.gadW - 2 * L.edgeW, L.gadH) {
                    text(s.drives[idx].label, 4, y + 1, fg: Pen.black)
                }
            }
        }
        drawCustomButtons()
    }

    /// Custom-Buttons (7 Spalten x 6 Zeilen)
    func drawCustomButtons() {
        for r in 0..<L.rows {
            for c in 0..<7 {
                let i = r * 7 + c
                let b = DefaultBank.button(i)
                let x = L.gadW + c * L.gadW, y = L.gadY + r * L.gadH
                if b.name.isEmpty {
                    box(x, y, L.gadW, L.gadH, bg: Pen.grey)
                    continue
                }
                box(x, y, L.gadW, L.gadH, bg: b.bg)
                textCentered(b.name, x, y, L.gadW, L.gadH, fg: b.fg)
                if !b.rmbName.isEmpty, Options.dogEars {                      // "Eselsohr": RMB-Befehl vorhanden
                    // Weißes Dreieck mit schwarzem Rand: senkrechte Kante links, Hypotenuse nach rechts unten
                    let x0 = x + L.gadW - L.edgeW - 6, y0 = y + 1
                    for r in 0..<4 {
                        fill(x0, y0 + r, 1, 1, Pen.black)
                        fill(x0 + 1, y0 + r, r + 1, 1, Pen.white)
                        fill(x0 + 2 + r, y0 + r, 1, 1, Pen.black)
                    }
                    fill(x0, y0 + 4, 5, 1, Pen.black)
                }
            }
        }
    }

    func drawClock(_ s: AppState, _ clock: String) {
        // Fußzeile: weiße Linie oben (241), Innenfläche, schwarze Linie unten (253)
        fill(0, L.clockY, L.width, L.clockH, Sys.col(9).bg)
        fill(0, L.clockY, L.width, 1, Pen.white)
        fill(0, L.clockY + L.clockH - 1, L.width, 1, Pen.black)
        // Text zentriert im Bereich links der Tiny-Buttons
        let tw = Renderer.textWidth(clock)
        let avail = Options.tinyButtons ? L.tinyX : L.width
        text(clock, max(2, (avail - tw) / 2), L.clockY + 2, fg: Sys.col(9).fg)
        let tinies = Options.tinyButtons ? ["?", "D", "F", "K", "I", "Q"] : []
        for (i, t) in tinies.enumerated() {
            let x = L.tinyX + i * L.tinyW
            let on = i == 0 && s.helpMode           // „?“ bleibt aktiv (invertiert), solange der Hilfe-Modus läuft
            box(x, L.clockY, L.tinyW, L.clockH, bg: on ? Pen.black : Pen.grey)
            textCentered(t, x, L.clockY, L.tinyW, L.clockH, fg: on ? Pen.white : Pen.black)
        }
        // Fensterrand unten: weiße und schwarze Linie
        fill(0, L.height - 2, L.width, 1, Pen.white)
        fill(0, L.height - 1, L.width, 1, Pen.black)
    }
}
