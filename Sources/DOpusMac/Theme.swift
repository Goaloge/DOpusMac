import AppKit

/// Klassische Opus-4-Palette (def_dopus_palette, Amiga RGB4 -> 8 Bit).
enum Pen {
    static let grey = 0, black = 1, white = 2, blue = 3, tan = 4, purple = 5, yellow = 6, red = 7

    static let defaultRGB4: [UInt16] = [0xaaa, 0x000, 0xfff, 0x05b, 0xea4, 0x707, 0xff0, 0xc20,
                                        0xf80, 0xf0f, 0x963, 0x0f9, 0x4f3, 0x000, 0xfff, 0x259]
    static var rgb4: [UInt16] = defaultRGB4
    static var colors: [CGColor] = make(defaultRGB4)

    static func make(_ v: [UInt16]) -> [CGColor] {
        v.map { c in
            CGColor(red: CGFloat((c >> 8) & 15) / 15, green: CGFloat((c >> 4) & 15) / 15,
                    blue: CGFloat(c & 15) / 15, alpha: 1)
        }
    }
    static func set(_ v: [UInt16]) { rgb4 = v; colors = make(v) }
    static func save() { UserDefaults.standard.set(rgb4.map { Int($0) }, forKey: "dopus.palette") }
    static func load() {
        if let a = UserDefaults.standard.array(forKey: "dopus.palette") as? [Int], a.count == 16 { set(a.map { UInt16($0) }) }
    }
}

/// Eine Custom-Button-Definition der Standardbank (Schrift-/Hintergrundpen aus default_gadflags).
struct ButtonDef {
    let name: String
    let rmbName: String
    let cmd: String
    let rmbCmd: String
    let fg: Int
    let bg: Int
}

enum DefaultBank {
    // 6 Zeilen x 7 Spalten, zeilenweise. Leere Namen = unbelegt.
    static var lmb = ["All", "Copy", "Makedir", "Hunt", "Run", "Comment", "Read",
                      "None", "Move", "Assign", "Search", "", "Datestamp", "Hex Read",
                      "Parent", "Rename", "Check Fit", "", "", "Protect", "Show",
                      "Root", "", "GetSizes", "", "", "Icon Info", "Play",
                      "", "", "", "", "", "Extract", "Edit",
                      "", "DELETE", "", "", "", "", "Print"]
    static var rmb = ["Toggle", "Copy As", "", "", "", "", "ANSI Read",
                      "", "Move As", "", "", "", "", "",
                      "", "Clone", "", "", "", "", "",
                      "", "", "ClearSizes", "", "", "Add Icon", "Loop Play",
                      "", "", "", "", "", "", "New File",
                      "", "", "", "", "", "", ""]
    static var pens: [(Int, Int)] = [
        (6, 3), (6, 5), (5, 4), (4, 1), (1, 4), (5, 0), (6, 7),
        (6, 3), (6, 5), (5, 4), (4, 1), (1, 0), (5, 0), (6, 7),
        (6, 3), (6, 5), (5, 4), (1, 0), (1, 0), (5, 0), (6, 7),
        (6, 3), (1, 0), (5, 4), (1, 0), (1, 0), (5, 0), (6, 7),
        (1, 0), (1, 0), (1, 0), (1, 0), (1, 0), (5, 0), (6, 7),
        (1, 0), (2, 7), (1, 0), (1, 0), (1, 0), (1, 0), (6, 7)
    ]

    /// Befehle je Knopf (Vorgabe = Name); eigene Namen/Befehle über den Knopf-Funktionseditor
    static var lmbCmd = lmb
    static var rmbCmd = rmb
    static var lmbKey = [String](repeating: "", count: 42)     // Tastenkürzel je Knopf (Knopf-Funktionseditor)
    static var rmbKey = [String](repeating: "", count: 42)
    static let internalNames: Set<String> = ["All", "None", "Toggle", "Parent", "Root", "Copy", "Move", "Makedir", "DELETE", "Rename", "Read", "Show", "Edit", "Play", "Print", "Hex Read"]
    static func isInternal(_ c: String) -> Bool { AppState.internalOnly.contains(c) || internalNames.contains(c) }

    struct Snapshot { var lmb: [String], rmb: [String], lmbCmd: [String], rmbCmd: [String], pens: [(Int, Int)], lmbKey: [String], rmbKey: [String] }
    static func snapshot() -> Snapshot { Snapshot(lmb: lmb, rmb: rmb, lmbCmd: lmbCmd, rmbCmd: rmbCmd, pens: pens, lmbKey: lmbKey, rmbKey: rmbKey) }
    static func restore(_ s: Snapshot) { lmb = s.lmb; rmb = s.rmb; lmbCmd = s.lmbCmd; rmbCmd = s.rmbCmd; pens = s.pens; lmbKey = s.lmbKey; rmbKey = s.rmbKey }
    static func save() {
        let d: [String: Any] = ["lmb": lmb, "rmb": rmb, "lmbCmd": lmbCmd, "rmbCmd": rmbCmd,
                                "fg": pens.map { $0.0 }, "bg": pens.map { $0.1 }, "lmbKey": lmbKey, "rmbKey": rmbKey]
        UserDefaults.standard.set(d, forKey: "dopus.bank")
    }
    static func load() {
        guard let d = UserDefaults.standard.dictionary(forKey: "dopus.bank"),
              let a = d["lmb"] as? [String], let b = d["rmb"] as? [String], let c = d["lmbCmd"] as? [String],
              let e = d["rmbCmd"] as? [String], let f = d["fg"] as? [Int], let g = d["bg"] as? [Int],
              [a.count, b.count, c.count, e.count, f.count, g.count].allSatisfy({ $0 == 42 }) else { return }
        lmb = a; rmb = b; lmbCmd = c; rmbCmd = e; pens = Array(zip(f, g))
        if let k = d["lmbKey"] as? [String], k.count == 42 { lmbKey = k }
        if let k = d["rmbKey"] as? [String], k.count == 42 { rmbKey = k }
    }

    static func button(_ i: Int) -> ButtonDef {
        ButtonDef(name: lmb[i], rmbName: rmb[i], cmd: lmbCmd[i], rmbCmd: rmbCmd[i], fg: pens[i].0, bg: pens[i].1)
    }
}

/// Geometrie in logischen Pixeln (Amiga Hires 640x256, Topaz 8).
/// Werte aus Pixelmessung an Original-Screenshot 0005 (DOpus 4.16) abgeleitet.
/// Amiga-Hires-Pixel sind schmal: senkrechte Kanten sind 2 px breit, waagrechte 1 px hoch.
enum L {
    static let width = 640, height = 266   // 256 Amiga-Zeilen + 10 für die graue Statuszeile
    static let font = 8
    /// Amiga-Hires-Pixel auf 4:3-Bildschirm sind etwa 1,875-mal so hoch wie breit (Entscheidung des Nutzers: Variante B)
    static let pixelAspect: CGFloat = 1.875
    static let edgeW = 2                         // Breite senkrechter Bevel-Kanten

    static let titleH = 12                       // Bildschirmleiste: 0-9 weiß, 10 schwarz, 11 weiß
    static let statusY = 12, statusH = 10        // Fenster-Titelleiste (blau, Statustext): 12-20, 21 schwarz
    static let infoY = 22, infoH = 10            // graue Statuszeile unter der Titelleiste (Screenshot des Nutzers)
    static let diskY = 33, diskH = 8             // darüber weiße Linie (22)
    static let sepY = 41                         // schwarze Linie, darunter weiße (32)
    static let listY = 43, lines = 15
    static var listH: Int { lines * font }       // 120
    static let sbTop = 42, sbBottom = 168        // vertikale Slider-Spalte (126 Zeilen)
    static let arrowH = 9                        // Pfeilbox oben/unten im Slider
    static let hsY = 168, hsH = 11               // horizontaler Slider
    static let pathY = 179, pathH = 12           // Pfadfeld
    static let gadY = 191, gadH = 10, rows = 6
    static let clockY = 251, clockH = 13         // darunter 254 weiß, 255 schwarz (Fensterrand)

    static let listerW = 300
    static let midX = 300, sliderW = 18, midW = 40
    static let rightX = 340
    static func listerX(_ i: Int) -> Int { i == 0 ? 0 : rightX }

    static let gadW = 80                         // 8 Spalten: 1 Drive + 7 Custom
    static let tinyW = 20
    static let tinyX = 520
    static let closeW = 20, zoomX = 596, depthX = 618   // Gadgets der Fenster-Titelleiste
}
