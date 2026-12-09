import AppKit

/// „Bildschirm/Pfeile“ (Vorlage: Screenshot des Nutzers) – Aussehen der Rollbalken-Pfeile; nur gespeichert.
extension Renderer {
    private func sunkBox(_ x: Int, _ y: Int, _ w: Int, _ h: Int) {
        fill(x, y, w, h, Pen.grey)
        fill(x, y, w, 1, Pen.black); fill(x, y, 2, h, Pen.black)
        fill(x + 2, y + h - 1, w - 2, 1, Pen.white); fill(x + w - 2, y + 1, 2, h - 1, Pen.white)
    }
    func drawArrows(_ c: ConfigState) {
        // Cycle-Gadget
        box(247, 34, 247, 12, bg: Pen.grey, raised: true)
        box(251, 36, 9, 8, bg: Pen.grey, raised: true)
        fill(254, 38, 3, 1, Pen.black); fill(253, 39, 5, 1, Pen.black); fill(254, 40, 3, 1, Pen.black)
        textCentered(["Hoch/runter rollen", "Links/rechts rollen", "Beides"][Sys.v["arrowDir"] ?? 0], 260, 34, 234, 12, fg: Pen.black)
        // Vorschau-Kästen
        let sel = Sys.v["arrowBox"] ?? 0
        for (i, x) in [181, 314, 443].enumerated() {
            let w = i == 0 ? 128 : 124
            box(x, 53, w, 60, bg: Pen.grey, raised: false)
            if sel == i { for k in 0..<3 { fill(x - 1 + k, 53 - 1 + k, w + 2 - 2 * k, 1, Pen.red); fill(x - 1 + k, 113 - k, w + 2 - 2 * k, 1, Pen.red); fill(x - 1 + k, 53 - 1 + k, 1, 62 - 2 * k, Pen.red); fill(x + w - k, 53 - 1 + k, 1, 62 - 2 * k, Pen.red) } }
        }
        // senkrechter Rollbalken (Kasten 1)
        arrow(237, 56, 17, 9, dir: "u"); arrow(237, 101, 17, 9, dir: "d")
        box(237, 65, 17, 36, bg: Pen.grey, raised: false); fill(240, 67, 11, 32, Pen.black)
        // waagerechte Rollbalken (Kästen 2/3)
        for (i, x) in [317, 446].enumerated() {
            arrow(x, 78, 14, 10, dir: "l"); arrow(x + 104, 78, 14, 10, dir: "r")
            box(x + 14, 78, 90, 10, bg: Pen.grey, raised: false)
            if i == 0 { fill(x + 17, 80, 84, 6, Pen.black) } else { fill(x + 17, 80, 84, 6, Pen.white); fill(x + 19, 81, 80, 4, Pen.grey) }
        }
        // Radios
        let side = Sys.v["arrowSide"] ?? 2
        for (i, l) in ["Pfeile auf der Innenseite", "Pfeile auf der Außenseite", "Pfeile auf beiden Seiten"].enumerated() {
            let y = 120 + i * 10
            box(236, y, 16, 10, bg: Pen.grey, raised: side != i)
            if side == i { fill(241, y + 3, 6, 4, Pen.blue) }
            text(l, 259, y + 1, fg: Pen.black)
        }
        text("Größe ändern:", 296, 167, fg: Pen.black)
        arrow(420, 165, 14, 12, dir: "l"); arrow(454, 165, 14, 12, dir: "r")
        box(436, 160, 16, 10, bg: Pen.grey); text("A", 440, 161, fg: Pen.black)
        box(436, 171, 16, 10, bg: Pen.grey); text("V", 440, 172, fg: Pen.black)
    }
}

extension AppState {
    func arrowsPress(_ x: Int, _ y: Int) {
        guard config != nil else { return }
        if x >= 247, x < 494, y >= 34, y < 46 { Sys.v["arrowDir"] = ((Sys.v["arrowDir"] ?? 0) + 1) % 3 }
        for (i, bx) in [181, 314, 443].enumerated() where x >= bx && x < bx + (i == 0 ? 128 : 124) && y >= 53 && y < 113 { Sys.v["arrowBox"] = i }
        for i in 0..<3 where x >= 236 && x < 252 && y >= 120 + i * 10 && y < 130 + i * 10 { Sys.v["arrowSide"] = i }
    }
}
