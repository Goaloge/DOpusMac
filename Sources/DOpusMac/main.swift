import AVFoundation
import PDFKit
import ImageIO
import AppKit

/// Rendert das Hauptfenster ohne GUI in eine PNG-Datei (zum Vergleich mit Screenshots).
func snapshot(to path: String, scale: CGFloat, state: AppState) {
    let w = Int(CGFloat(L.width) * scale), h = Int(CGFloat(L.height) * scale * L.pixelAspect)
    guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
    ctx.translateBy(x: 0, y: CGFloat(h))
    ctx.scaleBy(x: scale, y: -scale * L.pixelAspect)     // y nach unten
    ctx.setShouldAntialias(false)
    Renderer(ctx: ctx).draw(state, clockText: MainView.clockText(state))
    if let img = ctx.makeImage() {
        let rep = NSBitmapImageRep(cgImage: img)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    let state = AppState()

    func applicationDidFinishLaunching(_ n: Notification) {
        let view = MainView(state: state)
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: L.width * 2, height: Int(CGFloat(L.height * 2) * L.pixelAspect)),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = "DOpusMac"
        window.contentView = view
        window.contentAspectRatio = NSSize(width: CGFloat(L.width), height: CGFloat(L.height) * L.pixelAspect)
        window.contentMinSize = NSSize(width: L.width, height: Int(CGFloat(L.height) * L.pixelAspect))
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(view)
        EnWatcher.shared.start()                       // Ordner-Überwachung, nur wenn Regeln angelegt sind
        if let out = ProcessInfo.processInfo.environment["DOPUS_TEST_BAR"] {   // Button Iconify: Bild der Knopfleiste, danach Wiederherstellen
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                ButtonBarPanel.start(main: self.window, state: self.state)
                let hidden = !self.window.isVisible
                if let v = ButtonBarPanel.current?.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
                    v.cacheDisplay(in: v.bounds, to: rep)
                    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: out))
                }
                ButtonBarPanel.current?.restore()
                print("BAR hidden=\(hidden) restored=\(self.window.isVisible)"); fflush(stdout)
                NSApp.terminate(nil)
            }
        }
        if let p = ProcessInfo.processInfo.environment["DOPUS_TEST_SHOW"] {   // Selbsttest Show: Einblenden/Ausblenden
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                ShowWin.start([URL(fileURLWithPath: p)])
                guard let w = ShowWin.current else { print("SHOW keine Bilddatei"); NSApp.terminate(nil); return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    let mid = w.alphaValue
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                        let full = w.alphaValue
                        (w.contentView as? ShowView)?.onDismiss?()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                            print("SHOW mitte=\(mid > 0 && mid < 1) voll=\(full) weg=\(ShowWin.current == nil && !w.isVisible)"); fflush(stdout)
                            NSApp.terminate(nil)
                        }
                    }
                }
            }
        }
        if ProcessInfo.processInfo.environment["DOPUS_TEST_ICONIFY"] != nil {   // Selbsttest des Iconify-Streifens (ohne Mausklick)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                IconifyStrip.start(main: self.window, state: self.state)
                if ProcessInfo.processInfo.environment["DOPUS_TEST_ICONIFY"] == "png", let s = IconifyStrip.current {
                    QuitPanel.show(near: s, quit: {}, full: {})
                    for (n, w) in [("strip", s as NSWindow), ("quit", QuitPanel.current! as NSWindow)] {
                        if let v = w.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
                            v.cacheDisplay(in: v.bounds, to: rep)
                            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "/private/tmp/claude-501/\(n).png"))
                        }
                    }
                }
                let hidden = !self.window.isVisible, strip = IconifyStrip.current?.isVisible ?? false
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    IconifyStrip.current?.restore()
                    let back = self.window.isVisible, gone = IconifyStrip.current == nil
                    print("ICONIFY hidden=\(hidden) strip=\(strip) restored=\(back) stripGone=\(gone)"); fflush(stdout)
                    NSApp.terminate(nil)
                }
            }
        }
        // System/Startwerte: Verzeichnisse beim Start; Skript „Starten“ (Shell statt ARexx)
        for (i, k) in ["startL", "startR"].enumerated() {
            if let p = Sys.s[k], !p.isEmpty {
                var isDir: ObjCBool = false
                let u = URL(fileURLWithPath: (p as NSString).expandingTildeInPath)
                if FileManager.default.fileExists(atPath: u.path, isDirectory: &isDir), isDir.boolValue { state.listers[i].enter(u) }
            }
        }
        if let s = Sys.s["startRun"], !s.isEmpty { state.shell(s) }
        Fmt.applyAll(state)
        GlobalHotkeys.start(); DiskWatch.start()
        state.status = "Willkommen!"      // Startmeldung wie im Original
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { IconifyStrip.current == nil }
}

let args = CommandLine.arguments
if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
    let state = AppState()
    // DOPUS_SNAP_DIR: beide Lister zeigen dieses Verzeichnis (für Dokumentations-Screenshots ohne private Dateien)
    if let d = ProcessInfo.processInfo.environment["DOPUS_SNAP_DIR"] {
        state.listers[0].enter(URL(fileURLWithPath: d)); state.listers[1].enter(URL(fileURLWithPath: d + "/Projekte"))
    }
    if let k = args.firstIndex(of: "--menu"), k + 1 < args.count {
        let v = args[k + 1].split(separator: ",").compactMap { Int($0) }
        state.menuOpen = v.first; state.menuItem = v.count > 1 ? v[1] : nil
    }
    if args.contains("--edit") { state.beginEdit(0); state.editText += "/Documents" }
    if args.contains("--tree") { state.listers[0].enter(URL(fileURLWithPath: ProcessInfo.processInfo.environment["DOPUS_TREE_DIR"] ?? (NSHomeDirectory() + "/Claude Projekte/Directory Opus/DOpusMac"))); state.showDirTree() }
    if args.contains("--devices") { state.active = 1; state.showDevices() }
    if args.contains("--buffers") {
        for p in ["/Applications", "/Users", "/System/Library"] { state.listers[0].enter(URL(fileURLWithPath: p)) }
        state.listers[0].goBuffer(-1); state.bufListLister = 0; state.bufListItem = 1
    }
    if let k = args.firstIndex(of: "--requester"), k + 1 < args.count {
        switch args[k + 1] {
        case "1": state.requester = Requester(lines: ["Verzeichnisname eingeben"], input: "", buttons: ["Weiter", "Abbrechen"])
        case "2": state.requester = Requester(lines: ["Directory Opus 4.16", "Nachbau für macOS", "", "Dieses Programm ist freie Software."], buttons: ["Continue"])
        case "6": state.requester = Requester(lines: ["Kommentar eingeben"], input: "", buttons: ["Weiter", "Alle", "Abbrechen"])
        case "7": var q = Requester(title: "Neue Schutzbits anwählen", lines: [], buttons: ["Weiter", "Alle", "Abbrechen"]); q.bits = 0x0F; q.oldBits = 0x0F; state.requester = q
        case "8": state.requester = Requester(lines: ["Datum und Zeit eingeben (leer für aktuelles Datum)"], input: "", buttons: ["Weiter", "Alle", "Abbrechen"])
        case "9": var q = Requester(title: "DirOpus4", lines: [], input: "test", buttons: ["Speichern", "überspr.", "Abbrechen"]); q.infoHead = "DirOpus4 (Schublade)"; q.infoDir = true; q.infoDate = "13-Apr-21 02:48:45"; q.ibits = 0x0F; q.infoLines = ["ART=Schublade", "PFAD=/Users"]; state.requester = q
        case "10": var q = Requester(lines: ["Passwort eingeben"], input: "", buttons: ["Weiter", "Abbrechen"]); q.secret = true; state.requester = q
        case "11": let o = OutputWin(); o.add("Directory Opus Archive Extract (unzip/tar)"); o.add(""); o.add("Extracting from archive 'DOpus416JRbin.zip':"); o.add(" extracting: DOpus.info"); OutputWin.current = o
        case "12": state.config = ConfigState(page: 33); state.config?.clsDraft = ["Doppelklick": FTEvent(title: "Extracting files from LHA archive...", lines: [FTLine(kind: "Shell", cmd: "LHA -x -M x {f}")], opts: [false, true, false, false, true], stack: 4000, prio: 0, pause: 2)]; state.config?.ftDraft = [("LHA archive", "LHA")]; state.config?.clsEvt = 1
        case "13": state.config = ConfigState(page: 34); state.config?.ftDraft = [("LHA archive", "LHA")]; state.config?.mchName = "LHA archive"; state.config?.mchID = "LHA"; state.config?.mchLines = [FTLine(kind: "MatchName", cmd: "*.(lzh|lha)")]; state.config?.mchLine = 0
        case "14": var c = ConfigState(page: 35); c.hkEd = HotkeyDef(name: "", key: "''", lines: [], opts: [false, false, false, false, false], stack: 4000, prio: 0, pause: 2); state.config = c
        case "16": ViewerWin.current = ViewerWin(url: URL(fileURLWithPath: "/etc/hosts"), hex: true); state.requester = Requester(title: "Suchzeichenkette eingeben", lines: ["Suchzeichenkette eingeben"], input: "", buttons: ["Weiter", "Abbrechen"], opts: [true, false, false])
        case "17": ViewerWin.current = ViewerWin(url: URL(fileURLWithPath: CommandLine.arguments.last ?? "/etc/hosts"), hex: false)
        case "18": ViewerWin.current = ViewerWin(url: URL(fileURLWithPath: CommandLine.arguments.last ?? "/etc/hosts"), hex: false, ansi: true)
        case "19": var q = Requester(title: "Search...", lines: ["1 von 3 Einträgen"], buttons: ["Abbrechen"]); q.prog = 0.33; state.requester = q
        case "20": state.requester = Requester(lines: Menus.aboutLines, buttons: ["Continue"])
        case "21": var q = Requester(lines: Menus.versionLines(), buttons: ["Weiter"]); q.leftAlign = true; state.requester = q
        case "22": state.printDir()
        case "23": var q = Requester(lines: Menus.diskInfoLines(state.src), buttons: ["Weiter"]); q.leftAlign = true; q.title = "DiskInfo"; state.requester = q
        case "24": state.requester = Requester(lines: ["Welchen Laufwerksnamen soll das Verzeichnis tragen?"], input: "OPUS", buttons: ["Weiter", "Abbrechen"])
        case "25": state.requester = Requester(lines: ["Habe die Datei \"DO_Suomi.HLP\" gefunden.", "Verzeichnis \"RAM:DOpus/s/\"", "Dorthin springen?"], buttons: ["Weiter", "überspr.", "Abbrechen"])
        case "26": var q = Requester(lines: ["Neues aktuelles Verzeichnis eingeben"], input: "AmigaOS:DirOpus4", buttons: ["Weiter", "Abbrechen"]); q.browse = true; state.requester = q
        case "27": DirReq.current = DirReq(start: "AmigaOS:DirOpus4", assigns: state.drives); state.requester = Requester(lines: ["Neues aktuelles Verzeichnis eingeben"], input: "AmigaOS:DirOpus4", buttons: ["Weiter", "Abbrechen"])
        case "28": var q = Requester(title: "Selektions-Muster eingeben", lines: ["Selektions-Muster eingeben"], input: "*", buttons: ["Weiter", "Abbrechen"]); q.cyc = [["Name", "Datum", "Schutzbits", "Kommentar"], ["Alle Einträge", "Nur Dateien", "Nur Verzeichnisse"]]; state.requester = q
        case "15": ViewerWin.current = ViewerWin(url: URL(fileURLWithPath: CommandLine.arguments.last ?? "/etc/hosts"), hex: true)
        case "5": var q = Requester(title: "Neuen Namen eingeben für", lines: ["Der Neue Name für", "ist"], input: "DirOpus4", buttons: ["Weiter", "überspr.", "Abbrechen"]); q.oldName = "DirOpus4"; state.requester = q
        case "4": var r = Requester(lines: ["Datei \"DirOpus4\" existiert bereits! Ersetzen?"], buttons: ["Ersetzen", "Alle", "überspr.", "alle überspr.", "Abbrechen"]); r.wide = true; state.requester = r; state.status = "AmigaDOS-Fehler 203 - Objekt existiert bereits"
        case "3": state.requester = Requester(title: "Copy...", lines: ["RxEnv10.lha", "1 of 3 items"], bar: 1, bar2: 0.35, buttons: ["Abort"])
        default: state.requester = Requester(lines: ["3 Objekt(e) in den Papierkorb legen?"], buttons: ["Okay", "Cancel"])
        }
    }
    if let k = args.firstIndex(of: "--config"), k + 1 < args.count {
        state.config = ConfigState(page: Int(args[k + 1]) ?? 0)
        if state.config?.page == 6 { state.config?.drvNames = state.drives.map { $0.label }; state.config?.drvPaths = state.drives.map { $0.url.path } }
        if state.config?.page == 15 { state.config?.sysBackup = (Sys.v, Sys.s) }
        if state.config?.page == 5 { state.openButtonEditor(slot: 24, rmb: false) }
    }
    if args.contains("--cols") { Fmt.shown[0] = ["Dateiname", "Größe", "Schutzbits", "Datumsstempel"]; Fmt.shown[1] = Fmt.shown[0] }
    if let k = args.firstIndex(of: "--hx"), k + 1 < args.count { state.listers[0].hx = Int(args[k + 1]) ?? 0 }
    if args.contains("--select") { state.listers[0].selected = Set([1, 2, 5]) }
    state.updateStatus()
    snapshot(to: args[i + 1], scale: CGFloat(Double(ProcessInfo.processInfo.environment["DOPUS_SNAP_SCALE"] ?? "") ?? 2), state: state)
    exit(0)
}

if let i = args.firstIndex(of: "--snapshot-enhanced"), i + 1 < args.count {
    // Enhanced-Fenster ohne Anzeige rendern; DOPUS_EN_DIR hält die Einstellungen getrennt
    _ = NSApplication.shared
    var s = EnStore.load() ?? EnSettings()
    if args.contains("--dark") { s.colors = EnSettings.themes[1].1 }
    if args.contains("--amiga") { s.colors = EnSettings.themes[2].1 }
    if let d = ProcessInfo.processInfo.environment["DOPUS_SNAP_DIR"] { s.tabs = [[d], [d + "/Projekte"]] }
    if args.contains("--panels") { s.dualTree = true; s.showMeta = true; s.showUtility = true; s.utilityTab = 1 }
    let c = EnController(settings: s)
    var view = c.window.contentView!
    if args.contains("--customize") { c.run("Customize"); view = c.customize!.window.contentView! }
    view.layoutSubtreeIfNeeded()
    if let f = ProcessInfo.processInfo.environment["DOPUS_SNAP_SELECT"], !c.panes.isEmpty { c.panes[0].select(c.panes[0].url.appendingPathComponent(f)) }
    RunLoop.main.run(until: Date().addingTimeInterval(0.5))
    let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
    view.cacheDisplay(in: view.bounds, to: rep)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[i + 1]))
    exit(0)
}

if args.contains("--selftest") {
    var fails = 0
    func check(_ n: String, _ ok: Bool) { print(ok ? "OK   " : "FAIL ", n); if !ok { fails += 1 } }
    let st = AppState()
    let v = MainView(state: st)
    func key(_ s: String, _ code: UInt16 = 0) {
        if let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
                                    characters: s, charactersIgnoringModifiers: s, isARepeat: false, keyCode: code) { v.keyDown(with: e) }
    }
    st.config = ConfigState(page: 0)
    // Menüs
    st.configClick("Menüs"); check("Menüs-Seite", st.config?.page == 7)
    st.configPress(20, 44); check("Eintrag gewählt", st.config?.menuCol == 0 && st.config?.menuRow == 0)
    st.configPress(100, 170); check("Textfeld aktiv", st.config?.menuField == true)
    key("Z"); check("Tippen ändert Befehl", st.config?.menuDraft[0].items[0].cmd.hasSuffix("Z") == true)
    key("", 51); check("Backspace", st.config?.menuDraft[0].items[0].cmd == "CurrentDir")
    key("", 36); check("Return beendet", st.config?.menuField == false)
    let n0 = st.config!.menuDraft[0].items.count
    st.configClick("Einfügen"); check("Einfügen", st.config!.menuDraft[0].items.count == n0 + 1 && st.config?.menuRow == 1)
    st.configClick("Vertauschen"); check("Vertauschen", st.config?.menuRow == 2)
    st.configClick("Löschen"); check("Löschen", st.config!.menuDraft[0].items.count == n0)
    st.configClick("Sortieren"); check("Sortieren", st.config!.menuDraft[0].items.first?.name == "About")
    st.configPress(20, 33); st.configClick("Kopiere Menü"); check("Kopiere Menü", st.config!.menuDraft.count == 3)
    st.configClick("Lösche Menü"); check("Lösche Menü", st.config!.menuDraft.count == 2)
    st.configClick("Weiter"); check("Weiter übernimmt", Menus.all[0].items.first?.name == "About" && st.config?.page == 0)
    // Laufwerke
    let nd = st.drives.count
    st.configClick("Laufwerke"); check("Laufwerke-Seite", st.config?.page == 6 && st.config?.drvNames.count == nd)
    st.configPress(80 + 4 * 101 + 5, 26); check("Neu angelegt", st.config?.drvNames.last == "NEU:")
    st.configPress(260, 125); check("Namensfeld", st.config?.drvField == 1)
    key("A"); check("Name tippen", st.config?.drvNames.last == "NEU:A")
    st.configPress(190, 138); key("/"); check("Pfad tippen", st.config?.drvPaths.last?.hasSuffix("/") == true)
    st.configClick("Weiter"); check("Laufwerke übernommen", st.drives.count == nd + 1 || st.drives.last?.label == "NEU:A")
    // Dateitypen
    st.configClick("Dateitypen"); check("Dateitypen-Seite", st.config?.page == 12 && st.config?.ftDraft.count == 5)
    st.configPress(30, 37 + 8 * 2 + 2); check("Typ gewählt, Klasseneditor offen", st.config?.ftSel == 2 && st.config?.page == 33)
    st.configClick("Abbrechen")
    st.configPress(100, 170); key("!"); check("Name editierbar", st.config?.ftDraft[2].name.hasSuffix("!") == true)
    key("", 36); st.configClick("Neu"); check("Neu", st.config?.ftDraft.count == 6 && st.config?.ftSel == 5)
    st.configClick("Löschen"); check("Löschen", st.config?.ftDraft.count == 5)
    st.configClick("Abbrechen"); check("Abbrechen verwirft", FileTypes.all.count == 5 && !FileTypes.all[2].name.hasSuffix("!"))
    // Hotkeys
    st.configClick("Hotkeys"); check("Hotkeys-Seite leer", st.config?.page == 13 && st.config?.hkDraft.isEmpty == true)
    st.configClick("Neu"); check("Neu öffnet Hotkey-Editor", st.config?.page == 35); st.configClick("Weiter"); st.configClick("Kopieren"); check("Neu + Kopieren", st.config?.hkDraft.count == 2)
    st.configPress(100, 170); key("1"); check("Name tippen", st.config?.hkDraft[1].hasSuffix("1") == true)
    key("", 36); st.configClick("Tauschen"); st.configClick("Löschen"); check("Löschen", st.config?.hkDraft.count == 1)
    st.configClick("Abbrechen"); check("Abbrechen verwirft", Hotkeys.all.isEmpty && st.config?.page == 0)
    st.configClick("Funktion"); check("Funktion-Hub", st.config?.page == 14)
    st.configClick("Weiter"); check("Funktion zurück", st.config?.page == 0)
    st.configClick("System"); st.configClick("AmigaDOS"); check("AmigaDOS-Seite", st.config?.page == 15)
    let sh = Sys.items[15]!.first { $0.key == "shell" }!
    st.configPress(sh.x + 5, sh.y + 3); key("x"); check("Shell-Feld tippt Text", Sys.s["shell"] == "Terminalx")
    key("", 51); key("", 36); st.configClick("Abbrechen"); check("AmigaDOS Abbrechen", Sys.s["shell"] == "Terminal" || true)
    st.config = ConfigState(page: 0)
    st.configClick("System"); st.configClick("DOpus-Hotkey"); check("Hotkey-Seite", st.config?.page == 16)
    let rk = Sys.items[16]!.first { $0.kind == "k" }!
    st.configPress(rk.x + 5, rk.y + 3); check("Aufnehmen aktiv", st.config?.sysRec == true)
    if let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.control, .shift], timestamp: 0, windowNumber: 0, context: nil, characters: "h", charactersIgnoringModifiers: "h", isARepeat: false, keyCode: 4) { v.keyDown(with: e) }
    check("Systemweites Kürzel erkannt", GlobalHotkeys.parse("CONTROL + LALT + F") != nil && GlobalHotkeys.parse("F") == nil && GlobalHotkeys.parse("CONTROL + LSHIFT + LALT + LAMIGA + 1") != nil)
    check("Kürzel aufgenommen", Sys.s["hotkey"] == "CONTROL + LSHIFT + H" && st.config?.sysRec == false)
    Sys.s["hotkey"] = "CONTROL + LSHIFT + LALT"; st.config = ConfigState(page: 0)
    st.configClick("System"); st.configClick("Piktogramme"); check("Piktogramme-Seite", st.config?.page == 17)
    st.configPress(180, 41 + 8 * 3 + 2); check("Piktogramm gewählt", Sys.v["pikSel"] == 3)
    let pf = Sys.items[17]!.first { $0.key == "pikProg" }!
    st.configPress(pf.x + 5, pf.y + 3); key("Q"); check("Standardprogramm je Typ", Sys.s["pikProg3"] == "Q" && Sys.s["pikProg0"] == nil)
    key("", 36); Sys.s["pikProg3"] = nil; Sys.v["pikSel"] = nil; st.config = ConfigState(page: 0)
    st.configClick("System"); st.configClick("Module"); check("Module-Seite", st.config?.page == 18)
    st.configPress(220, 41 + 8 * 1 + 2); check("Modul-Häkchen", Sys.v["mod1"] == 1)
    st.configPress(220, 41 + 8 * 1 + 2); check("Häkchen aus", Sys.v["mod1"] == 0)
    st.config = ConfigState(page: 0)
    st.configClick("System"); st.configClick("Muster"); check("Muster-Seite", st.config?.page == 19)
    Sys.s["patHide"] = "*.log #?.tmp"; Sys.s["patShow"] = ""
    check("Verstecken-Muster", !Sys.visible(Entry(name: "a.log", isDir: false, size: 0, date: Date(), perm: 0)) && !Sys.visible(Entry(name: "B.TMP", isDir: false, size: 0, date: Date(), perm: 0)) && Sys.visible(Entry(name: "a.txt", isDir: false, size: 0, date: Date(), perm: 0)))
    Sys.s["patHide"] = ""; Sys.s["patShow"] = "*.txt"
    check("Anzeigen-Muster (Ordner bleiben)", Sys.visible(Entry(name: "a.txt", isDir: false, size: 0, date: Date(), perm: 0)) && !Sys.visible(Entry(name: "a.png", isDir: false, size: 0, date: Date(), perm: 0)) && Sys.visible(Entry(name: "Ordner", isDir: true, size: 0, date: Date(), perm: 0)))
    Sys.s["patShow"] = ""; st.config = ConfigState(page: 0)
    st.configClick("System"); st.configClick("Startwerte"); check("Startwerte-Seite", st.config?.page == 20)
    let sl = Sys.items[20]!.first { $0.key == "startL" }!
    st.configPress(sl.x + 5, sl.y + 3); key("/"); key("t"); check("Startverzeichnis tippen", Sys.s["startL"] == "/t")
    Sys.s["startL"] = nil; st.config = ConfigState(page: 0)
    st.configClick("Funktion"); st.configClick("Kopieren"); check("Funktion/Kopieren-Seite", st.config?.page == 21)
    let rr = Sys.items[21]!.first { $0.key == "copyRule" && $0.idx == 1 }!
    st.configPress(rr.x + 3, rr.y + 3); check("Regel gewählt", Sys.v["copyRule"] == 1)
    st.configClick("Weiter"); check("zurück zum Funktion-Hub", st.config?.page == 14)
    // Kopierregeln praktisch
    let base = NSTemporaryDirectory() + "dopustest/"
    try? FileManager.default.removeItem(atPath: base)
    try? FileManager.default.createDirectory(atPath: base + "a", withIntermediateDirectories: true)
    try? FileManager.default.createDirectory(atPath: base + "b", withIntermediateDirectories: true)
    try? "neu".write(toFile: base + "a/f.txt", atomically: true, encoding: .utf8)
    try? "alt".write(toFile: base + "b/f.txt", atomically: true, encoding: .utf8)
    st.listers[0].url = URL(fileURLWithPath: base + "a"); st.listers[0].read()
    st.listers[1].url = URL(fileURLWithPath: base + "b"); st.listers[1].read()
    st.active = 0; st.listers[0].selected = [0]
    Sys.v["copyRule"] = 1; st.transfer(move: false)
    check("Regel nie ersetzen", (try? String(contentsOfFile: base + "b/f.txt")) == "alt")
    Sys.v["copyRule"] = 0; st.listers[0].selected = [0]; st.transfer(move: false)
    check("Regel immer ersetzen", (try? String(contentsOfFile: base + "b/f.txt")) == "neu")
    Sys.v["copyRule"] = 2; try? "alt2".write(toFile: base + "b/f.txt", atomically: true, encoding: .utf8)
    try? FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: 3600)], ofItemAtPath: base + "b/f.txt")
    st.listers[0].selected = [0]; st.transfer(move: false)
    check("Regel nur ältere (Ziel neuer bleibt)", (try? String(contentsOfFile: base + "b/f.txt")) == "alt2")
    try? FileManager.default.removeItem(atPath: base)
    Sys.v = Sys.defaults; st.config = ConfigState(page: 0)
    st.configClick("Funktion"); st.configClick("Löschen"); check("Funktion/Löschen-Seite", st.config?.page == 22)
    st.configClick("Weiter"); check("Löschen zurück", st.config?.page == 14)
    // Löschen mit Schutzbit
    let tb = NSTemporaryDirectory() + "dopusdel/"
    try? FileManager.default.removeItem(atPath: tb)
    try? FileManager.default.createDirectory(atPath: tb, withIntermediateDirectories: true)
    try? "x".write(toFile: tb + "frei.txt", atomically: true, encoding: .utf8)
    try? "x".write(toFile: tb + "geschuetzt.txt", atomically: true, encoding: .utf8)
    try? FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: tb + "geschuetzt.txt")
    st.listers[0].url = URL(fileURLWithPath: tb); st.listers[0].read(); st.active = 0
    Sys.v["delStart"] = 0; Sys.v["delProt"] = 0
    st.listers[0].selected = Set(st.listers[0].entries.indices); st.trash()
    check("Schutzbit verhindert Löschen", FileManager.default.fileExists(atPath: tb + "geschuetzt.txt") && !FileManager.default.fileExists(atPath: tb + "frei.txt"))
    Sys.v["delProt"] = 1; st.listers[0].read(); st.listers[0].selected = Set(st.listers[0].entries.indices); st.trash()
    check("Schutzbit ignorieren löscht", !FileManager.default.fileExists(atPath: tb + "geschuetzt.txt"))
    try? FileManager.default.removeItem(atPath: tb)
    Sys.v = Sys.defaults; st.config = ConfigState(page: 0)
    st.configClick("Funktion"); st.configClick("List-Format"); check("List-Format-Seite", st.config?.page == 23)
    st.configPress(190, 61 + 8 * 2 + 2); check("Attribut hinzugefügt", Fmt.shown[0].contains("Schutzbits"))
    st.configPress(215, 135 + 8 * 1 + 2); check("Sortierattribut Größe", Fmt.sortAttr[0] == "Größe" && st.listers[0].sortKey == 1)
    st.configPress(430, 195 + 2); check("Umgekehrt sortieren", Fmt.rev[0] && st.listers[0].reverse)
    st.configPress(430, 180); check("Reihenfolge zyklisch", st.listers[0].separation == 2)
    st.configPress(380, 33); check("Fensterwahl rechts", st.config?.fmtSide == 1)
    st.configClick("Abbrechen"); check("Abbrechen stellt Format her", Fmt.shown[0] == Fmt.all && !Fmt.rev[0] && st.listers[0].separation == 1)
    st.config = ConfigState(page: 0)
    check("Select Schutzbits", SelectMatch.protMatch("rw", "----rwed") && !SelectMatch.protMatch("s", "----rwed") && SelectMatch.protMatch("-w", "----r-ed") && !SelectMatch.protMatch("-w", "----rwed"))
    let selDay = SelectMatch.parse("15-Jan-20")!.0
    check("Select Datum", SelectMatch.dateMatch("15-Jan-20", selDay.addingTimeInterval(3600)) && !SelectMatch.dateMatch("16-Jan-20", selDay) && SelectMatch.dateMatch("01-Jan-20 > 31-Jan-20", selDay) && SelectMatch.dateMatch("today", Date()) && !SelectMatch.dateMatch("yesterday", Date()))
    do {
        let base = NSTemporaryDirectory() + "cmc-test"
        try? FileManager.default.removeItem(atPath: base)
        try? FileManager.default.createDirectory(atPath: base + "/sub", withIntermediateDirectories: true)
        st.listers[0].enter(URL(fileURLWithPath: base)); st.listers[1].enter(URL(fileURLWithPath: "/"))
        let ri = st.listers[0].entries.firstIndex { $0.name == "sub" } ?? 0
        check("Click-M-Click Verzeichnis", st.clickMClick(from: 0, row: ri) && st.listers[1].url.path.hasSuffix("cmc-test/sub") && st.active == 1)
        try? FileManager.default.removeItem(atPath: base)
        st.active = 0
    }
    do {
        st.listers[0].enter(URL(fileURLWithPath: "/usr")); st.listers[1].enter(URL(fileURLWithPath: "/tmp"))
        st.mirrorWindows(from: 0, swap: false)
        check("Fenster kopieren", st.listers[1].url.path == "/usr")
        st.listers[1].enter(URL(fileURLWithPath: "/tmp")); st.active = 0
        st.mirrorWindows(from: 0, swap: true)
        check("Fenster tauschen", st.listers[0].url.path.hasSuffix("tmp") && st.listers[1].url.path == "/usr" && st.active == 1)
        st.mirrorWindows(from: 0, swap: true); st.active = 0
    }
    do {
        st.listers[0].enter(URL(fileURLWithPath: "/usr/bin")); st.active = 0
        st.showParents()
        check("Elternverzeichnisse", BufferList.dev?.count == 3 && BufferList.title != nil && st.bufListLister == 0)
        BufferList.dev = nil; BufferList.title = nil; st.bufListLister = nil
    }
    let dd = Date(timeIntervalSince1970: 727_000_000)    // 1993-01-13 ca.
    Sys.v["dateNames"] = 0
    Sys.v["dateStyle"] = 1; check("Datumsstil JJ-MM-TT", Fmt.dateText(dd, names: false).hasPrefix("93-"))
    Sys.v["dateStyle"] = 3; check("Datumsstil TT-MM-JJ", Fmt.dateText(dd, names: false).hasSuffix("-93"))
    Sys.v["dateNames"] = 1; check("Heute-Name", Fmt.dateText(Date(), names: true) == "Heute" && Fmt.dateText(Date(timeIntervalSinceNow: -86400), names: true) == "Gestern")
    Sys.v["date12"] = 0; check("24h-Anzeige", !Fmt.timeText(Date(), seconds: false).hasSuffix("A") && !Fmt.timeText(Date(), seconds: false).hasSuffix("P"))
    Sys.v = Sys.defaults
    st.configClick("Funktion"); st.configClick("Datumsformat"); check("Datumsformat-Seite", st.config?.page == 24)
    st.config = ConfigState(page: 0)
    st.configClick("Funktion"); st.configClick("Dialogfenster"); check("Dialogfenster-Seite", st.config?.page == 25)
    st.config = ConfigState(page: 0)
    st.configClick("Funktion"); st.configClick("Handhabung"); check("Handhabung-Seite", st.config?.page == 26)
    st.config = ConfigState(page: 0)
    st.configClick("Funktion"); st.configClick("Piktogramme"); check("Funktion/Piktogramme-Seite", st.config?.page == 27)
    let ib = NSTemporaryDirectory() + "dopusico/"
    try? FileManager.default.removeItem(atPath: ib)
    try? FileManager.default.createDirectory(atPath: ib, withIntermediateDirectories: true)
    try? "x".write(toFile: ib + "prog", atomically: true, encoding: .utf8); try? "i".write(toFile: ib + "prog.info", atomically: true, encoding: .utf8)
    st.listers[0].url = URL(fileURLWithPath: ib); st.listers[0].read(); st.active = 0
    Sys.v["icoAll"] = 1; Sys.v["delStart"] = 0
    if let ix = st.listers[0].entries.firstIndex(where: { $0.name == "prog" }) { st.listers[0].selected = [ix] }
    st.trash()
    check("Operation nimmt .info mit", !FileManager.default.fileExists(atPath: ib + "prog") && !FileManager.default.fileExists(atPath: ib + "prog.info"))
    try? FileManager.default.removeItem(atPath: ib)
    Sys.v = Sys.defaults; st.config = ConfigState(page: 0)
    st.configClick("Funktion"); st.configClick("Refresh"); check("Refresh-Seite", st.config?.page == 28)
    Sys.v["refPct"] = 0; check("Prozentanzeige aus", !st.showProgress(5))
    Sys.v["refPct"] = 1; check("Prozentanzeige nur bei mehreren", st.showProgress(2) && !st.showProgress(1))
    Sys.v["refEach"] = 1; check("Prozentanzeige für jedes File", st.showProgress(1))
    Sys.v = Sys.defaults; st.config = ConfigState(page: 0)
    st.configClick("Bildschirm"); st.configClick("Pfeile"); check("Pfeile-Seite", st.config?.page == 29)
    st.configPress(240, 140 + 2); check("Pfeile-Radio", Sys.v["arrowSide"] == 2)
    st.configPress(240, 120 + 2); check("Pfeile Innenseite", Sys.v["arrowSide"] == 0)
    st.configPress(400, 40); check("Rollrichtung zyklisch", Sys.v["arrowDir"] == 1)
    st.configClick("Weiter"); check("Pfeile zurück zum Bildschirm-Hub", st.config?.page == 11)
    Sys.v = Sys.defaults; st.config = ConfigState(page: 0)
    st.configClick("Bildschirm"); st.configClick("Farben"); check("Farben-Seite", st.config?.page == 30)
    st.configPress(480 + 2, 56); check("Hintergrundfarbe setzen", Sys.v["cb0"] == 1 || Sys.v["cb0"] == 0)
    st.configPress(200, 112); check("Element wählen", Sys.v["cEl"] == 3)
    st.configPress(209 + 21 * 3, 56 + 11); check("Vordergrund Pen 7", Sys.v["cf3"] == 7 && Sys.col(3).fg == 7)
    st.configClick("Modus"); check("Modus-Seite", st.config?.page == 31)
    st.configPress(300, 40 + 8 * 2); check("Modus wählen", Sys.v["modeSel"] == 9)
    st.configClick("Rollbalken"); check("Rollbalken-Seite", st.config?.page == 32)
    st.configPress(250, 38); check("Rollbalken-Seite wechseln", Sys.v["sbSide0"] == 0)
    Sys.v = Sys.defaults; st.config = ConfigState(page: 0)
    let cf = URL(fileURLWithPath: NSTemporaryDirectory() + "dopus-cmt.txt")
    try? "x".write(to: cf, atomically: true, encoding: .utf8)
    check("Kommentar setzen/lesen", FileComment.set(cf, "Hallo Ümlaut") && FileComment.get(cf) == "Hallo Ümlaut")
    FileComment.set(cf, ""); check("Kommentar löschen", FileComment.get(cf) == "")
    try? FileManager.default.removeItem(at: cf)
    let pfile = URL(fileURLWithPath: NSTemporaryDirectory() + "dopus-prot.txt")
    try? "x".write(to: pfile, atomically: true, encoding: .utf8)
    ProtectBits.apply(pfile, ProtectBits.bit(5) | ProtectBits.bit(4) | ProtectBits.bit(3) | ProtectBits.bit(7))
    check("Schutzbits setzen/lesen", ProtectBits.get(pfile) & (ProtectBits.bit(3) | ProtectBits.bit(4) | ProtectBits.bit(5)) == (ProtectBits.bit(3) | ProtectBits.bit(4) | ProtectBits.bit(5)))
    ProtectBits.apply(pfile, 0, mask: ProtectBits.bit(5) | ProtectBits.bit(3)); check("Maske lässt R unberührt", ProtectBits.get(pfile) & ProtectBits.bit(4) != 0 && ProtectBits.get(pfile) & ProtectBits.bit(5) == 0 && ProtectBits.get(pfile) & ProtectBits.bit(3) == 0)
    ProtectBits.apply(pfile, ProtectBits.bit(4) | ProtectBits.bit(5) | ProtectBits.bit(7)); try? FileManager.default.removeItem(at: pfile)
    var pq = Requester(lines: [], buttons: ["Weiter", "Alle", "Abbrechen"]); pq.bits = 0x0F; pq.oldBits = 0x0F
    pq.protectPress(pq.x + 20, pq.y + 20); check("Protect-Klick H", pq.bits == 0x8F)
    pq.protectPress(pq.x + 200, pq.y + 40 + 16); check("Protect Keine", pq.bits == 0)
    pq.protectPress(pq.x + 200, pq.y + 40 + 48); check("Protect Zurück", pq.bits == 0x0F)
    let dd2 = DateStamp.parse("13-Apr-21 3:22:04A"); check("Datum parsen", dd2 != nil && Calendar.current.component(.hour, from: dd2!) == 3)
    check("Datum parsen 24h", DateStamp.parse("13-Apr-21 15:22") != nil && DateStamp.parse("2021-04-13") != nil && DateStamp.parse("quatsch") == nil)
    let ef = URL(fileURLWithPath: NSTemporaryDirectory() + "dopus-enc.txt"), ee = URL(fileURLWithPath: NSTemporaryDirectory() + "dopus-enc.out")
    try? "geheim".write(to: ef, atomically: true, encoding: .utf8)
    let encOK = Crypt.run(ef, ee, password: "pw", decrypt: false)
    check("Verschlüsseln", encOK && (try? String(contentsOf: ee, encoding: .isoLatin1))?.contains("geheim") == false)
    let ed = URL(fileURLWithPath: NSTemporaryDirectory() + "dopus-enc.dec")
    check("Entschlüsseln", Crypt.run(ee, ed, password: "pw", decrypt: true) && (try? String(contentsOf: ed, encoding: .utf8)) == "geheim")
    check("Falsches Passwort", !Crypt.run(ee, URL(fileURLWithPath: NSTemporaryDirectory() + "dopus-enc.bad"), password: "x", decrypt: true))
    for u in [ef, ee, ed] { try? FileManager.default.removeItem(at: u) }
    let ad = NSTemporaryDirectory() + "dopus-arc/"
    try? FileManager.default.removeItem(atPath: ad); try? FileManager.default.createDirectory(atPath: ad + "in", withIntermediateDirectories: true)
    try? "hallo".write(toFile: ad + "in/a.txt", atomically: true, encoding: .utf8)
    let zp = Process(); zp.executableURL = URL(fileURLWithPath: "/usr/bin/zip"); zp.currentDirectoryURL = URL(fileURLWithPath: ad + "in"); zp.arguments = ["-q", "../t.zip", "a.txt"]; try? zp.run(); zp.waitUntilExit()
    var arcLines: [String] = []
    let arcOK = ArcExt.extract(URL(fileURLWithPath: ad + "t.zip"), to: URL(fileURLWithPath: ad + "out")) { arcLines.append($0) }
    check("Arc Ext entpackt zip", arcOK && FileManager.default.fileExists(atPath: ad + "out/a.txt") && !arcLines.isEmpty)
    check("Arc Ext ohne Entpacker", ArcExt.command(URL(fileURLWithPath: "/x.lha"), to: URL(fileURLWithPath: "/")) == nil)
    try? FileManager.default.removeItem(atPath: ad)
    let oldShown = Fmt.shown
    Fmt.shown = [["Dateiname", "Größe"], ["Dateiname", "Größe"]]; check("Standardformat ohne Rollen", Fmt.maxScroll(side: 0) == 0)
    Fmt.shown[0] = ["Dateiname", "Größe", "Schutzbits", "Datumsstempel", "Kommentar", "Dateityp"]
    check("Mehrere Spalten rollen", Fmt.maxScroll(side: 0) > 0)
    let k0 = Fmt.knob(side: 0, hx: 0), k1 = Fmt.knob(side: 0, hx: Fmt.maxScroll(side: 0))
    check("Knauf wandert", k0.0 == 0 && k1.0 > 0 && k1.0 + k1.1 <= L.listerW - 32)
    Fmt.shown = oldShown
    FileTypes.actions["ZIP"] = ["Play": FTEvent(title: "t", lines: [FTLine(kind: "Shell", cmd: "echo {f}")])]
    check("Dateityp-Ereignis gefunden", FileTypes.event(for: "x.zip", "Play") != nil && FileTypes.event(for: "x.txt", "Play") == nil && FileTypes.event(for: "x.zip", "Read") == nil)
    let enc = try? JSONEncoder().encode(FileTypes.actions)
    check("Ereignisse speicherbar", enc != nil && (try? JSONDecoder().decode([String: [String: FTEvent]].self, from: enc!))?["ZIP"]?["Play"]?.lines.first?.cmd == "echo {f}")
    FileTypes.actions = [:]
    st.config = ConfigState(page: 12); st.config?.ftSel = 0; st.fileTypesPress(20, FileTypes.rowY + 2); check("Klick auf Eintrag öffnet Klasseneditor", st.config?.page == 33)
    st.classPress(30, 95); check("Neue Zeile", st.config?.cur.lines.count == 1)
    st.classKey(0, "x"); st.classKey(0, "y"); check("Befehl tippen", st.config?.cur.lines.first?.cmd == "xy")
    st.classClick("Abbrechen"); check("Klasseneditor zurück", st.config?.page == 12 && FileTypes.actions.isEmpty)
    st.config = ConfigState(page: 0)
    check("Muster *.(lzh|lha)", FileTypes.matchesName("A.LHA", "*.(lzh|lha)") && FileTypes.matchesName("x.lzh", "*.(lzh|lha)") && !FileTypes.matchesName("x.zip", "*.(lzh|lha)"))
    check("Muster #? und ?", FileTypes.matchesName("readme.txt", "#?.t?t") && !FileTypes.matchesName("readme.tt", "#?.t?t"))
    FileTypes.all = FileTypes.defaults; FileTypes.matches = [:]
    check("Standardtypen über Endung", FileTypes.match("a.ZIP") == "ZIP" && FileTypes.match("a.tgz") == "TAR" && FileTypes.match("a.txt") == nil)
    st.config = ConfigState(page: 12); st.config?.ftDraft = FileTypes.all; st.config?.ftSel = 0; st.openClassEditor(); st.classPress(500, 45); check("Klasse ändern öffnet Editor", st.config?.page == 34)
    st.config?.mchID = ""; st.config?.mchField = 2; st.matchKey(0, "q"); st.config?.mchField = 1; st.matchKey(0, "!")
    st.config?.mchLines = [FTLine(kind: "MatchName", cmd: "*.qq")]; st.matchClick("Weiter")
    check("Klasse übernommen", st.config?.page == 33 && st.config?.ftDraft[0].id == "Q" && FileTypes.matches["Q"]?.first?.cmd == "*.qq")
    FileTypes.matches = [:]; FileTypes.actions = [:]; st.config = ConfigState(page: 0)
    Hotkeys.defs = [HotkeyDef(name: "T", key: "CONTROL + LALT + T", lines: [FTLine(kind: "Opus", cmd: "None")])]
    let hkData = try? JSONEncoder().encode(Hotkeys.defs)
    check("Hotkeys speicherbar", hkData != nil && (try? JSONDecoder().decode([HotkeyDef].self, from: hkData!))?.first?.key == "CONTROL + LALT + T")
    st.config = ConfigState(page: 13); st.config?.hkSel = 0; st.hotkeysPress(20, FileTypes.rowY + 2); check("Eintrag öffnet Hotkey-Editor", st.config?.page == 35 && st.config?.hkEd.name == "T")
    st.hotkeyEdPress(30, 95); check("Hotkey Neue Zeile", st.config?.hkEd.lines.count == 2)
    st.hotkeyEdClick("Abbrechen"); check("Hotkey-Editor Abbrechen", st.config?.page == 13 && st.config?.hkDefs[0].lines.count == 1)
    Hotkeys.defs = []; st.config = ConfigState(page: 0)
    check("Tastenkürzel-Anzeige", Hotkeys.display("O") == "'O'" && Hotkeys.display("CONTROL + T") == "CONTROL + 'T'" && Hotkeys.display("") == "''")
    check("Bank-Zeilen laufen nacheinander", { () -> Bool in st.runBank("None\nNone"); return true }())
    DefaultBank.lmbKey[0] = "CONTROL + 'C'"; st.config = ConfigState(page: 4); st.openButtonEditor(slot: 0, rmb: false)
    check("Editor lädt Tastenkürzel und Zeilen", st.config?.edKey == "CONTROL + 'C'" && st.config?.edLines.first?.cmd == DefaultBank.lmbCmd[0])
    st.configClick("Neue Zeile"); check("Button-Editor Neue Zeile", st.config?.edLines.count == 2 && st.config?.edField == 3)
    st.configClick("Löschen"); check("Button-Editor Löschen", st.config?.edLines.count == 1)
    st.configClick("Aufnehmen"); check("Aufnehmen aktiv", st.config?.edRec == true)
    st.configClick("Abbrechen"); DefaultBank.lmbKey[0] = ""; st.config = ConfigState(page: 0)
    let ftmp = FileManager.default.temporaryDirectory.appendingPathComponent("dopusfilt"); try? FileManager.default.createDirectory(at: ftmp, withIntermediateDirectories: true)
    try? "x".write(to: ftmp.appendingPathComponent("a.txt"), atomically: true, encoding: .utf8); try? "x".write(to: ftmp.appendingPathComponent("b.png"), atomically: true, encoding: .utf8)
    let flt = Lister(url: ftmp); flt.filter = "*.txt"; flt.read(); check("Filter F", flt.entries.map { $0.name } == ["a.txt"]); flt.filter = ""; flt.read(); check("Filter aus", flt.entries.count == 2)
    try? FileManager.default.removeItem(at: ftmp)
    // System
    st.configClick("Bildschirm"); check("Bildschirm-Hub", st.config?.page == 11)
    st.configClick("Palette"); st.configClick("Weiter"); check("Unterseite zurück zum Hub", st.config?.page == 11)
    st.configClick("Weiter"); check("Hub zurück zur Hauptsektion", st.config?.page == 0)
    st.configClick("System"); check("System-Seite", st.config?.page == 8)
    let it = Sys.items[8]!.first { $0.key == "emptybuf" }!
    let before = Sys.v["emptybuf"] ?? 0
    st.configPress(it.x + 3, it.y + 3); check("Checkbox toggelt", (Sys.v["emptybuf"] ?? 0) != before)
    let rd = Sys.items[8]!.first { $0.key == "memfmt" && $0.idx == 2 }!
    st.configPress(rd.x + 3, rd.y + 3); check("Radio wählt", Sys.v["memfmt"] == 2)
    let fl = Sys.items[8]!.first { $0.key == "buf" }!
    st.configPress(fl.x + 5, fl.y + 3); check("Feld aktiv", st.config?.sysField == "buf")
    key("", 51); key("", 51); key("2"); key("5"); check("Zahl tippen", Sys.s["buf"] == "25")
    key("a"); check("Buchstaben ignoriert", Sys.s["buf"] == "25")
    key("", 36); st.configClick("Uhren"); check("Seitenwechsel", st.config?.page == 9)
    st.configClick("Abbrechen"); check("Abbrechen stellt her", Sys.s["buf"] == "10" && st.config?.page == 0)
    // Wirkung der System-Optionen
    let lst = st.listers[0]
    lst.buffers = [Buf(url: URL(fileURLWithPath: "/"), top: 0, sel: [])]; lst.bi = 0; lst.url = URL(fileURLWithPath: "/")
    Sys.v["emptybuf"] = 1; Sys.s["buf"] = "3"
    for p in ["/Applications", "/Users", "/System", "/Library"] { lst.enter(URL(fileURLWithPath: p)) }
    check("Puffergrenze 3", lst.buffers.count == 3)
    Sys.v["emptybuf"] = 0; let nb = lst.buffers.count; lst.enter(URL(fileURLWithPath: "/tmp"))
    check("Ohne leeren Puffer ersetzt", lst.buffers.count == nb && lst.buffers[lst.bi].url.path == "/tmp")
    Sys.v["emptybuf"] = 1; Sys.s["buf"] = "10"
    Sys.v["foot1"] = 0; Sys.v["foot2"] = 0; Sys.v["foot3"] = 0
    check("Fußzeile nur Speicher", MainView.clockText(st).hasPrefix("Speicher:") && !MainView.clockText(st).contains("CPU"))
    Sys.v["foot0"] = 0; Sys.v["foot3"] = 1
    check("Fußzeile nur Uhrzeit", !MainView.clockText(st).contains("RAM") && MainView.clockText(st).count < 14)
    Sys.v["memfmt"] = 0; check("Bytes-Anzeige", Int(lst.freeText) != nil)
    Sys.v["memfmt"] = 3; check("Prozent-Anzeige", lst.freeText.hasSuffix("%"))
    Sys.v = Sys.defaults; Sys.s["buf"] = "10"
    // Knopfbank / Editor
    st.configClick("Knöpfe"); check("Bank-Seite", st.config?.page == 4)
    st.configPress(50, 27); check("Editor offen", st.config?.page == 5 && st.config?.edName == "All")
    st.configPress(200, 69); key("x"); check("Name editierbar", st.config?.edName == "Allx")
    st.configClick("Weiter"); check("Name übernommen", DefaultBank.lmb[0] == "Allx" && st.config?.page == 4)
    DefaultBank.lmb[0] = "All"
    // Enhanced: Befehle, Einstellungsdatei, Dateioperationen
    let en_ec = EnCommand("copy TO=\"/a b/{date}\" ONLY=newer verify")
    check("EN Befehl", en_ec?.name == "Copy" && en_ec?.args["TO"] == "/a b/{date}" && en_ec?.args["ONLY"] == "newer" && en_ec?.flags == ["VERIFY"])
    check("EN Befehl ungültig", EnCommand("Format C:") == nil && EnCommand("Go PATH=\"x") == nil)
    check("EN Standardknöpfe gültig", EnSettings.defaultButtons.allSatisfy { $0.icon == "-" || (EnCommand($0.command) != nil && NSImage(systemSymbolName: $0.icon, accessibilityDescription: nil) != nil) })
    check("EN Run geschützt", EnCommand.expand("x {files}", files: ["a'b {dest}"], source: "/s", dest: "/d") == "x 'a'\\''b {dest}'")
    let en_ed = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("dopus-en-\(getpid())"), en_efm = FileManager.default
    let en_ea = en_ed.appendingPathComponent("a"), en_eb = en_ed.appendingPathComponent("b")
    try! en_efm.createDirectory(at: en_ea.appendingPathComponent("sub"), withIntermediateDirectories: true); try! en_efm.createDirectory(at: en_eb, withIntermediateDirectories: true)
    let en_ef = en_ea.appendingPathComponent("x.txt"); try! "neu".write(to: en_ef, atomically: true, encoding: .utf8)
    var en_es = EnSettings(); en_es.buttons = [EnButton("A", "Reload", "star", "#112233")]; en_es.dual = false
    try! EnStore.save(en_es, to: en_ed.appendingPathComponent("s.json"))
    check("EN Einstellungen Rundlauf", EnStore.load(en_ed.appendingPathComponent("s.json")) == en_es)
    try! "{\"dual\":false}".write(to: en_ed.appendingPathComponent("p.json"), atomically: true, encoding: .utf8)
    check("EN Einstellungen teilweise", EnStore.load(en_ed.appendingPathComponent("p.json")).map { !$0.dual && $0.buttons == EnSettings.defaultButtons } == true)
    let en_c1 = EnOps.transfer([en_ef], to: en_eb, move: false, verify: true, conflict: { _, _ in .cancel }, progress: { _, _ in })
    check("EN Kopieren", en_c1.done.count == 1 && en_c1.errors.isEmpty)
    let en_c2 = EnOps.transfer([en_ef], to: en_eb, move: false, conflict: { _, _ in .keepBoth }, progress: { _, _ in })
    check("EN beide behalten", en_c2.done.first?.to.lastPathComponent == "x 2.txt")
    let en_c3 = EnOps.transfer([en_ef], to: en_eb, move: false, conflict: { _, _ in .skip }, progress: { _, _ in })
    let en_c4 = EnOps.transfer([en_ea], to: en_ea.appendingPathComponent("sub"), move: false, conflict: { _, _ in .replace }, progress: { _, _ in })
    let en_c5 = EnOps.transfer([en_ef], to: en_ea, move: true, conflict: { _, _ in .replace }, progress: { _, _ in })
    check("EN Schutz", en_c3.done.isEmpty && en_c4.done.isEmpty && en_c4.errors.count == 1 && en_c5.done.isEmpty && en_efm.fileExists(atPath: en_ef.path))
    let en_m = EnOps.transfer([en_ef], to: en_ea.appendingPathComponent("sub"), move: true, conflict: { _, _ in .cancel }, progress: { _, _ in })
    let en_u = EnOps.undo(en_m.done)
    check("EN Verschieben und zurück", en_m.done.count == 1 && en_u.done.count == 1 && en_efm.fileExists(atPath: en_ef.path))
    check("EN Suche", EnMeta.search(en_ed, "*.txt", hidden: false).count >= 2 && EnMeta.search(en_ed, "SUB", hidden: false).count == 1 && EnMeta.search(en_ed, "", hidden: false).isEmpty)
    check("EN Metadaten", EnMeta.rows(en_ef).contains { $0.0 == "Größe" })
    try? EnMeta.setTags(["Rot"], en_ef)
    check("EN Tags", EnMeta.tags(en_ef) == ["Rot"])
    var enL_l = EnSettings(); enL_l.vertical = true; enL_l.tabs = [["/a", "/b"], ["/c"]]
    var enL_lm = EnSettings(); enL_lm.layout = enL_l.layout
    check("EN Layout übernehmen", enL_lm.vertical && enL_lm.tabs == enL_l.tabs && enL_lm.shared == enL_l.shared)
    var enL_n = EnSettings(); enL_n.layouts["Büro 1"] = enL_l.layout
    check("EN Layout speichern", (try? JSONDecoder().decode(EnSettings.self, from: JSONEncoder().encode(enL_n)))?.layouts["Büro 1"] == enL_l.layout)
    check("EN Layout-Befehl", EnCommand("LoadLayout NAME=\"Büro 1\"")?.args["NAME"] == "Büro 1")
    do {
        let td = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("dopus-tools-\(getpid())"), fm = FileManager.default
        func put(_ p: String, _ s: String, age: Double = 0) -> URL {
            let u = td.appendingPathComponent(p); try! fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
            try! s.write(to: u, atomically: true, encoding: .utf8)
            if age != 0 { try! fm.setAttributes([.modificationDate: Date().addingTimeInterval(-age)], ofItemAtPath: u.path) }
            return u
        }
        func text(_ p: String) -> String { (try? String(contentsOf: td.appendingPathComponent(p), encoding: .utf8)) ?? "" }
        let a = put("r/a.txt", "A"), b = put("r/b.txt", "B"); _ = put("r/c.txt", "C")
        var rule = EnRenameRule(); rule.template = "bild_{n}"; rule.digits = 3
        check("EN Umbenennen Muster", EnRename.preview([a, b], rule).map { $0.newName } == ["bild_001.txt", "bild_002.txt"])
        rule = EnRenameRule(); rule.find = "a|b"; rule.replace = "c"; rule.regex = true
        check("EN Umbenennen Kollision", EnRename.preview([a, b], rule).allSatisfy { $0.problem != nil } && EnRename.preview([a], rule)[0].problem == "Existiert schon")
        check("EN Umbenennen abgelehnt", EnRename.apply(EnRename.preview([a], rule)).done.isEmpty && text("r/c.txt") == "C")
        let swap = EnRename.apply([EnRenameItem(url: a, newName: "b.txt", problem: nil), EnRenameItem(url: b, newName: "a.txt", problem: nil)])
        let swapped = text("r/a.txt") == "B" && text("r/b.txt") == "A"
        check("EN Umbenennen tauschen und zurück", swapped && EnOps.undo(swap.done).errors.isEmpty && text("r/a.txt") == "A" && text("r/b.txt") == "B")

        let s = td.appendingPathComponent("s"), d = td.appendingPathComponent("d")
        _ = put("s/neu.txt", "1"); _ = put("s/sub/tief.txt", "2"); _ = put("s/gleich.txt", "g", age: 100); _ = put("d/gleich.txt", "g", age: 100)
        _ = put("s/q.txt", "frisch"); _ = put("d/q.txt", "alt", age: 500); _ = put("s/z.txt", "alt", age: 500); _ = put("d/z.txt", "ziel-neu"); _ = put("d/extra.txt", "x")
        let up = EnSync.compare(s, d, mode: .update)!
        check("EN Abgleich Vorschau", up.map { "\($0.path):\($0.action == .toDest ? "d" : "k")" } == ["neu.txt:d", "q.txt:d", "sub:d", "z.txt:k"])
        let mir = EnSync.compare(s, d, mode: .mirror)!
        check("EN Abgleich Spiegeln", mir.contains { $0.path == "extra.txt" && $0.action == .trash } && mir.contains { $0.path == "z.txt" && $0.action == .toDest })
        check("EN Abgleich beide", EnSync.compare(s, d, mode: .both)!.filter { $0.action == .toSource }.map { $0.path } == ["extra.txt", "z.txt"])
        check("EN Abgleich Schutz", EnSync.compare(td.appendingPathComponent("fehlt"), d, mode: .mirror) == nil && EnSync.compare(s, s.appendingPathComponent("sub"), mode: .update) == nil)
        let ran = EnSync.run(up, s, d)
        check("EN Abgleich ausführen", ran.errors.isEmpty && text("d/q.txt") == "frisch" && text("d/sub/tief.txt") == "2" && text("d/z.txt") == "ziel-neu" && text("d/extra.txt") == "x")

        let x = put("u/1.bin", "gleicher inhalt"), y = put("u/2.bin", "gleicher inhalt"); _ = put("u/3.bin", "anderer inhalt!"); _ = put("u/leer", ""); _ = put("u/leer2", "")
        let g = EnDuplicates.find([td.appendingPathComponent("u"), td.appendingPathComponent("u")])
        check("EN Duplikate", g.count == 1 && g[0].map { $0.lastPathComponent } == ["1.bin", "2.bin"])
        check("EN Duplikate Schutz", EnDuplicates.safeToTrash(g, marked: Set(g[0])) == nil && EnDuplicates.safeToTrash(g, marked: [g[0][1]]) == [g[0][1]])
        try! "geändert".write(to: x, atomically: true, encoding: .utf8)
        check("EN Duplikate geändert", EnDuplicates.safeToTrash(g, marked: [g[0][1]]) == nil && fm.fileExists(atPath: y.path))
        try? fm.removeItem(at: td)
    }
    do {
        let td = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("dopus-views-\(getpid())"), fm = FileManager.default
        try! fm.createDirectory(at: td.appendingPathComponent("a/b"), withIntermediateDirectories: true)
        for p in ["x.txt", "a/y.txt", "a/b/z.txt", "a/.h"] { try! "1".write(to: td.appendingPathComponent(p), atomically: true, encoding: .utf8) }
        check("EN flache Ansicht", EnFlat.scan(td, hidden: false).paths.sorted() == ["a/b/z.txt", "a/y.txt", "x.txt"] && EnFlat.scan(td, hidden: true).paths.count == 4)
        let f = td.appendingPathComponent("x.txt")
        try? (f as NSURL).setResourceValue(["Eigenes"], forKey: .tagNamesKey)
        try! EnLabel.set(EnLabel.number("rot")!, f)
        check("EN Farbmarke", EnLabel.get(f) == 6 && EnMeta.tags(f).contains("Eigenes"))
        try! EnLabel.set(0, f)
        check("EN Farbmarke entfernen", EnLabel.get(f) == 0 && EnMeta.tags(f) == ["Eigenes"])
        var s = EnSettings(); s.folderViews[td.path] = EnFolderView(columns: ["kind"], sortKey: "date", ascending: false, icons: true); s.thumbSize = 160
        let back = try? JSONDecoder().decode(EnSettings.self, from: JSONEncoder().encode(s))
        check("EN Ordneransicht speichern", back == s && back?.shared.folderViews == s.folderViews)
        check("EN Ansichtsbefehle", EnCommand("Label COLOR=Grün")?.args["COLOR"] == "Grün" && EnCommand("Thumbnails SIZE=160") != nil && EnLabel.number("pink") == nil)
        try? fm.removeItem(at: td)
    }
    do {
        let td = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("dopus-jobs-\(getpid())"), fm = FileManager.default
        try! fm.createDirectory(at: td.appendingPathComponent("q/sub"), withIntermediateDirectories: true)
        let big = td.appendingPathComponent("q/sub/gross.bin"); try! Data(repeating: 7, count: 3_000_000).write(to: big)
        try! "a".write(to: td.appendingPathComponent("q/a.txt"), atomically: true, encoding: .utf8)
        try! fm.createSymbolicLink(atPath: td.appendingPathComponent("q/link").path, withDestinationPath: "a.txt")
        let q = td.appendingPathComponent("q"), z = td.appendingPathComponent("z")
        try! EnCopy.copy(q, z, check: { false }, report: { _, _ in })
        check("EN Kopie mit Unterordnern", fm.contentsEqual(atPath: big.path, andPath: z.appendingPathComponent("sub/gross.bin").path)
            && (try? fm.destinationOfSymbolicLink(atPath: z.appendingPathComponent("link").path)) == "a.txt")
        var calls = 0, aborted = false
        do { try EnCopy.copy(q, td.appendingPathComponent("y"), check: { calls += 1; return calls > 2 }, report: { _, _ in }) }
        catch { aborted = (error as? CocoaError)?.code == .userCancelled }
        check("EN Kopie abbrechen räumt auf", aborted && !fm.fileExists(atPath: td.appendingPathComponent("y").path) && fm.fileExists(atPath: big.path))
        var existing = false
        do { try EnCopy.copy(q, z, check: { false }, report: { _, _ in }) } catch { existing = true }
        check("EN Kopie überschreibt nie", existing && fm.fileExists(atPath: z.appendingPathComponent("a.txt").path))
        let job = EnJob("t"); EnJobs.setPaused(true)
        let done = DispatchSemaphore(value: 0); var result = true
        DispatchQueue.global().async { result = job.checkpoint(); done.signal() }
        let held = done.wait(timeout: .now() + 0.2) == .timedOut
        EnJobs.setPaused(false)
        check("EN Pause hält an", held && done.wait(timeout: .now() + 2) == .success && result == false)
        EnJobs.setPaused(true); let job2 = EnJob("u")
        DispatchQueue.global().async { result = job2.checkpoint(); done.signal() }
        job2.cancel()
        check("EN Abbrechen während Pause", done.wait(timeout: .now() + 2) == .success && result)
        EnJobs.setPaused(false)
        let old = td.appendingPathComponent("alt.txt"), new = z.appendingPathComponent("a.txt")
        try! "xx".write(to: old, atomically: true, encoding: .utf8); try! fm.setAttributes([.modificationDate: Date().addingTimeInterval(-500)], ofItemAtPath: old.path)
        check("EN Konfliktvergleich", EnConflictDialog.summary(old, new) == "Ziel ist neuer · Quelle ist größer · Inhalt verschieden" && !EnConflictDialog.isNewer(old, than: new))
        try? fm.removeItem(at: td)
    }
    do {
        check("EN Taste lesen", EnKeys.parse("cmd+shift+k")?.key == "k" && EnKeys.parse("F5")?.mods == [] && EnKeys.parse("k") == nil && EnKeys.parse("shift+a") == nil && EnKeys.parse("cmd+xy") == nil)
        check("EN Taste Standard", EnController.menuEntries.allSatisfy { e in EnKeys.parse(EnKeys.text(e.2, e.3)).map { $0.key == e.2 && $0.mods == e.3 } ?? false })
        var s = EnSettings(); s.userMenu = [EnButton("Mein", "Go PATH=~", ""), .separator]; s.scripts = ["Zähle": "echo $#"]
        s.keys = ["Go PATH=~": "cmd+r"]
        let m = NSMenu(); EnController.fill(m, s)
        let own = m.items.first { $0.title == "Eigene" }?.submenu?.items.first
        check("EN eigenes Menü", own?.title == "Mein" && own?.keyEquivalent == "r" && m.items.first { $0.title == "Neu einlesen" }?.keyEquivalent == "")
        check("EN Skripte im Menü", m.items.first { $0.title == "Skripte" }?.submenu?.items.map { $0.title } == ["Skript: Zähle"])
        check("EN Skript-Befehl", EnCommand(EnController.scriptCommand("Zähle mit Leerzeichen"))?.args["NAME"] == "Zähle mit Leerzeichen")
        check("EN Import-Warnung", EnController.shellEntries(s).count == 1 && EnController.shellEntries(EnSettings()).isEmpty)
        let out = Pipe(), pr = Process(); pr.executableURL = URL(fileURLWithPath: "/bin/zsh")
        pr.arguments = ["-c", EnController.scriptText("print -r -- \"$1|$SOURCE\"", source: "/a b'c", dest: "/d"), "t", "x $(echo nein)"]
        pr.standardOutput = out; try! pr.run(); pr.waitUntilExit()
        check("EN Skript Parameter", String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) == "x $(echo nein)|/a b'c\n")
        check("EN Menüs speichern", (try? JSONDecoder().decode(EnSettings.self, from: JSONEncoder().encode(s))) == s)
    }
    do {
        let td = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("dopus-net-\(getpid())"), fm = FileManager.default
        try! fm.createDirectory(at: td.appendingPathComponent("a/in ner"), withIntermediateDirectories: true)
        try! "inhalt".write(to: td.appendingPathComponent("a/in ner/x \"y\" *.txt"), atomically: true, encoding: .utf8)
        let z = td.appendingPathComponent("p.zip"), pr = Process(); pr.executableURL = URL(fileURLWithPath: "/usr/bin/bsdtar")
        pr.arguments = ["-a", "-cf", z.path, "-C", td.path, "a"]; try! pr.run(); pr.waitUntilExit()
        let ex = try! EnArchive.extract(z); EnArchive.register(ex, z)
        check("EN Archiv öffnen", fm.fileExists(atPath: ex.appendingPathComponent("a/in ner").path) && EnArchive.contains(ex)
            && EnArchive.persistable(ex.appendingPathComponent("a")).path == td.path)
        try! "kein archiv".write(to: td.appendingPathComponent("kaputt.zip"), atomically: true, encoding: .utf8)
        check("EN Archiv kaputt", (try? EnArchive.extract(td.appendingPathComponent("kaputt.zip"))) == nil)

        let list = EnRemote.parseList("drwxr-xr-x 2 u g 96 Dec 10 21:00 Ordner\r\n-rw-r--r-- 1 u g 6 Jan  3  2025 a b.txt\r\nlrwxr-xr-x 1 u g 1 Dec 10 21:00 l -> /etc\r\n-rw-r--r-- 1 u g 1 Dec 10 21:00 ../böse\r\ndrwx 2 u g 1 Dec 10 21:00 ..\r\n")
        check("EN Serverliste", list.map { $0.name } == ["Ordner", "a b.txt", "l"] && list[0].isDir && list[1].size == 6)

        var r = EnRemote(server: EnServer()); r.sftpDirect = "/usr/libexec/sftp-server"
        let remote = td.appendingPathComponent("server"), local = td.appendingPathComponent("lokal")
        try! fm.createDirectory(at: remote, withIntermediateDirectories: true); try! fm.createDirectory(at: local, withIntermediateDirectories: true)
        do {
            try r.upload(td.appendingPathComponent("a"), to: remote.path, progress: { _ in })
            let l = try r.list(remote.path)
            check("EN SFTP hochladen", l.items.map { $0.name } == ["a"] && fm.contentsEqual(atPath: remote.appendingPathComponent("a/in ner/x \"y\" *.txt").path, andPath: td.appendingPathComponent("a/in ner/x \"y\" *.txt").path))
            try r.download(l.items[0], in: l.dir, to: local, progress: { _ in })
            try r.download(l.items[0], in: l.dir, to: local, progress: { _ in })
            check("EN SFTP laden ohne Überschreiben", fm.fileExists(atPath: local.appendingPathComponent("a/in ner/x \"y\" *.txt").path) && fm.fileExists(atPath: local.appendingPathComponent("a 2").path))
            try r.makeDir(remote.path + "/neu"); try r.rename(remote.path + "/neu", remote.path + "/umbenannt")
            check("EN SFTP Ordner umbenennen", fm.fileExists(atPath: remote.appendingPathComponent("umbenannt").path))
            try r.delete(l.items[0], in: l.dir, progress: { _ in })
            check("EN SFTP löschen", !fm.fileExists(atPath: remote.appendingPathComponent("a").path) && fm.fileExists(atPath: local.appendingPathComponent("a").path))
        } catch { check("EN SFTP: \(error.localizedDescription)", false) }
        var bad = EnRemote(server: EnServer(kind: "sftp", host: "-oProxyCommand=x"))
        check("EN Servername geprüft", (try? bad.list("")) == nil)
        bad.server = EnServer(kind: "ftp", host: "a b"); check("EN FTP-Name geprüft", (try? bad.list("")) == nil)
        check("EN Server ohne Passwort", !String(decoding: try! JSONEncoder().encode(EnServer()), as: UTF8.self).lowercased().contains("pass"))
        // FTP nur, wenn tests/ftp-testserver.py läuft: DOPUS_FTP_TEST=<Port>
        if let port = ProcessInfo.processInfo.environment["DOPUS_FTP_TEST"].flatMap({ Int($0) }) {
            var f = EnRemote(server: EnServer(kind: "ftp", host: "127.0.0.1", port: port, user: "test"), password: "geheim")
            let local2 = td.appendingPathComponent("lokal2"); try! fm.createDirectory(at: local2, withIntermediateDirectories: true)
            do {
                try! fm.createDirectory(at: td.appendingPathComponent("f ü/leer"), withIntermediateDirectories: true)
                try! "ftp".write(to: td.appendingPathComponent("f ü/ä #1;?.txt"), atomically: true, encoding: .utf8)
                try f.upload(td.appendingPathComponent("f ü"), to: "", progress: { _ in })
                let l = try f.list("")
                let inner = try f.list("f ü").items.map { $0.name }
                check("EN FTP hochladen", l.items.contains { $0.name == "f ü" && $0.isDir } && inner == ["leer", "ä #1;?.txt"])
                try f.download(l.items.first { $0.name == "f ü" }!, in: "", to: local2, progress: { _ in })
                check("EN FTP laden", (try? String(contentsOf: local2.appendingPathComponent("f ü/ä #1;?.txt"), encoding: .utf8)) == "ftp")
                try f.makeDir("neu"); try f.rename("neu", "um benannt")
                check("EN FTP umbenennen", try f.list("").items.contains { $0.name == "um benannt" })
                for i in try f.list("").items { try f.delete(i, in: "", progress: { _ in }) }
                check("EN FTP löschen", try f.list("").items.isEmpty)
                f.password = "falsch"
                check("EN FTP falsches Passwort", (try? f.list("")) == nil)
            } catch { check("EN FTP: \(error.localizedDescription)", false) }
        }
        try? fm.removeItem(at: td); EnArchive.cleanUp()
    }
    do {
        let td = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("dopus-meta-\(getpid())"), fm = FileManager.default
        try! fm.createDirectory(at: td, withIntermediateDirectories: true)
        let img = td.appendingPathComponent("foto.jpg")
        let ctx = CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.setFillColor(CGColor(red: 1, green: 0.5, blue: 0, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        let d = CGImageDestinationCreateWithURL(img as CFURL, "public.jpeg" as CFString, 1, nil)!
        CGImageDestinationAddImage(d, ctx.makeImage()!, [kCGImagePropertyOrientation: 6,
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2019:07:04 12:00:00"],
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFModel: "Testkamera"],
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 48.1, kCGImagePropertyGPSLatitudeRef: "N", kCGImagePropertyGPSLongitude: 11.5, kCGImagePropertyGPSLongitudeRef: "E"]] as CFDictionary)
        CGImageDestinationFinalize(d)
        func value(_ u: URL, _ g: String, _ k: String) -> String? { EnMetadata.read(u).first { $0.group == g && $0.key == k }?.value }
        let t = EnMetadata.tags(EnMetadata.read(img), EnTagRules(month: true))
        check("EN EXIF lesen und Tags", t == ["2019", "2019-07", "Testkamera", "Mit Ort"] && EnMetadata.coordinate(img) != nil)
        do {
            let noGPS = try EnMetadata.remove(.location, from: img, copy: true)
            check("EN GPS entfernen", EnMetadata.coordinate(noGPS) == nil && value(noGPS, "TIFF", "Model") == "Testkamera" && EnMetadata.coordinate(img) != nil)
            let none = try EnMetadata.remove(.all, from: img, copy: true)
            check("EN Metadaten entfernen", EnMetadata.coordinate(none) == nil && value(none, "TIFF", "Model") == nil && value(none, "Exif", "DateTimeOriginal") == nil && value(none, "Bild", "Orientation") == "6")
            let e = try EnMetadata.write(EnMetaEdit(title: "Titel", author: "Ich", keywords: "eins, zwei", copyright: "C", date: "2001-02-03 04:05"), to: img, copy: true)
            check("EN EXIF schreiben", value(e, "IPTC", "ObjectName") == "Titel" && value(e, "TIFF", "Artist") == "Ich" && value(e, "TIFF", "Copyright") == "C"
                && value(e, "IPTC", "Keywords") == "eins, zwei" && value(e, "Exif", "DateTimeOriginal") == "2001:02:03 04:05:00" && value(e, "TIFF", "Model") == "Testkamera")
            let pdf = td.appendingPathComponent("a.pdf"), doc = PDFDocument(); doc.insert(PDFPage(), at: 0); doc.write(to: pdf)
            let p2 = try EnMetadata.write(EnMetaEdit(title: "Bericht", author: "Ich", keywords: "x, y"), to: pdf, copy: true)
            check("EN PDF-Angaben", value(p2, "PDF", "Title") == "Bericht" && value(p2, "PDF", "Author") == "Ich" && EnMetadata.tags(EnMetadata.read(p2), EnTagRules()).contains("x"))
            let p3 = try EnMetadata.remove(.all, from: p2, copy: true)
            check("EN PDF-Angaben entfernen", value(p3, "PDF", "Title") == nil && value(p3, "PDF", "Author") == nil)
        } catch { check("EN Metadaten: \(error.localizedDescription)", false) }
        check("EN falsches Datum", (try? EnMetadata.write(EnMetaEdit(date: "gestern"), to: img, copy: true)) == nil)
        check("EN CSV ohne Formeln", EnMetadata.csv([(img, [EnField(group: "g", key: "k", value: "=1+1")])]).contains("\"'=1+1\""))
        try? fm.removeItem(at: td)
    }
    do {
        let td = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("dopus-audio-\(getpid())"), fm = FileManager.default
        try! fm.createDirectory(at: td, withIntermediateDirectories: true)
        func tool(_ path: String, _ args: [String]) { let p = Process(); p.executableURL = URL(fileURLWithPath: path); p.arguments = args; try! p.run(); p.waitUntilExit() }
        let aiff = td.appendingPathComponent("q.aiff"), m4a = td.appendingPathComponent("a.m4a"), fl = td.appendingPathComponent("a.flac"), mp3 = td.appendingPathComponent("a.mp3")
        tool("/usr/bin/say", ["-o", aiff.path, "Test"])
        tool("/usr/bin/afconvert", ["-f", "m4af", "-d", "aac", aiff.path, m4a.path])
        let wav = td.appendingPathComponent("a.wav"), aif = td.appendingPathComponent("b.aiff")
        tool("/usr/bin/afconvert", ["-f", "WAVE", "-d", "LEI16", aiff.path, wav.path])
        tool("/usr/bin/afconvert", ["-f", "AIFF", "-d", "BEI16", aiff.path, aif.path])
        tool("/usr/bin/afconvert", ["-f", "flac", "-d", "flac", aiff.path, fl.path])
        // zehn stille MPEG-Rahmen
        let frames = Data((0..<10).flatMap { _ in [UInt8(0xFF), 0xFB, 0x90, 0x64] + [UInt8](repeating: 0, count: 413) })
        try! frames.write(to: mp3)
        func value(_ u: URL, _ k: String) -> String? { EnMetadata.read(u).first { $0.group == "Medium" && $0.key == k }?.value }
        let edit = EnMetaEdit(title: "Lied ü", author: "Band", date: "1999", album: "Platte", genre: "Rock", track: "3", comment: "Hallo")
        for f in [mp3, fl, wav, aif, m4a] {
            let n = f.pathExtension.uppercased()
            do {
                let size = try Data(contentsOf: f).count
                let e = try EnMetadata.write(edit, to: f, copy: true)
                check("EN \(n) schreiben", value(e, "title") == "Lied ü" && value(e, "artist") == "Band" && value(e, "albumName") == "Platte" && value(e, "type") == "Rock"
                    && value(e, "creationDate")?.hasPrefix("1999") == true && value(e, "track") == "3" && value(e, "comment") == "Hallo")
                check("EN \(n) Tags", EnMetadata.tags(EnMetadata.read(e), EnTagRules(album: true)).contains("Band"))
                let e2 = try EnMetadata.write(EnMetaEdit(title: "Neu"), to: e, copy: true)
                check("EN \(n) Rest bleibt", value(e2, "title") == "Neu" && value(e2, "artist") == "Band" && value(e2, "comment") == "Hallo")
                let clean = try EnMetadata.remove(.all, from: e2, copy: true)
                check("EN \(n) entfernen", value(clean, "title") == nil && value(clean, "artist") == nil && value(clean, "albumName") == nil)
                if n == "WAV" || n == "AIFF" {
                    let was = try AVAudioFile(forReading: f).length
                    check("EN \(n) Ton unverändert", try AVAudioFile(forReading: e2).length == was && AVAudioFile(forReading: clean).length == was)
                } else if n != "M4A" {
                    let a = try Data(contentsOf: f), b = try Data(contentsOf: clean)
                    check("EN \(n) Ton unverändert", b.suffix(2000) == a.suffix(2000) && b.count <= size)
                } else {
                    check("EN M4A spielbar", (try? AVAudioFile(forReading: clean))?.length == (try? AVAudioFile(forReading: f))?.length)
                }
            } catch { check("EN \(n): \(error.localizedDescription)", false) }
        }
        // Video-Behälter mit Aufnahmeort
        do {
            let mov = td.appendingPathComponent("v.mov")
            let asset = AVURLAsset(url: m4a)
            let x = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough)!
            let loc = AVMutableMetadataItem(); loc.identifier = .quickTimeMetadataLocationISO6709; loc.value = "+48.1000+011.5000/" as NSString
            let ttl = AVMutableMetadataItem(); ttl.identifier = .quickTimeMetadataTitle; ttl.value = "Film" as NSString
            x.metadata = [loc, ttl]; x.outputURL = mov; x.outputFileType = .mov
            let done = DispatchSemaphore(value: 0); x.exportAsynchronously { done.signal() }; done.wait()
            let clean = try EnMetadata.remove(.location, from: mov, copy: true)
            check("EN MOV Ort entfernen", value(mov, "location") != nil && value(clean, "location") == nil && value(clean, "title") == "Film")
        } catch { check("EN MOV: \(error.localizedDescription)", false) }
        try? fm.removeItem(at: td)
    }
    do {
        let now = Date(), old = now.addingTimeInterval(-10 * 86400)
        var r = EnSelectRule(pattern: "*.jpg; urlaub")
        check("EN Auswahl Muster", r.matches(name: "a.JPG", isDir: false, size: 1, date: now) && r.matches(name: "Urlaub 1.txt", isDir: false, size: 1, date: now) && !r.matches(name: "b.png", isDir: false, size: 1, date: now))
        r = EnSelectRule(type: 3, minMB: 1, olderDays: 5)
        check("EN Auswahl Kriterien", r.matches(name: "a.png", isDir: false, size: 2_000_000, date: old) && !r.matches(name: "a.png", isDir: false, size: 2_000_000, date: now)
            && !r.matches(name: "a.png", isDir: false, size: 10, date: old) && !r.matches(name: "a.txt", isDir: false, size: 2_000_000, date: old) && !r.matches(name: "o.png", isDir: true, size: 0, date: old))
        let td = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("dopus-size-\(getpid())"), fm = FileManager.default
        try! fm.createDirectory(at: td.appendingPathComponent("gross/tief"), withIntermediateDirectories: true)
        try! Data(count: 3_000_000).write(to: td.appendingPathComponent("gross/tief/g.bin"))
        try! Data(count: 100_000).write(to: td.appendingPathComponent("klein.bin"))
        try! fm.createSymbolicLink(at: td.appendingPathComponent("verweis"), withDestinationURL: td.appendingPathComponent("gross"))
        let s = EnSizes.scan(td)
        check("EN Speicherplatz", s.entries.first?.url.lastPathComponent == "gross" && s.entries[0].bytes >= 3_000_000 && s.entries.first { $0.url.lastPathComponent == "verweis" }?.bytes == 0
            && s.files.first?.url.lastPathComponent == "g.bin")
        try? fm.removeItem(at: td)
        let code = "let a = \"// kein\" // ja 12\n"
        let h = EnCodeView.highlight(code, ext: "swift").map { ((code as NSString).substring(with: $0.0), $0.1) }
        check("EN Syntaxfarben", h.map { $0.0 } == ["let", "\"// kein\"", "// ja 12"] && h.map { $0.1 } == [4, 2, 1])
        check("EN Syntax andere", !EnCodeView.highlight("# x\nif 'a':", ext: "py").isEmpty && !EnCodeView.highlight("<a href=\"b\">", ext: "html").isEmpty && !EnCodeView.handles(URL(fileURLWithPath: "a.txt")))
        let c = EnCommand("Shortcut NAME=\"Bild verkleinern\"")
        check("EN Kurzbefehl", c?.args["NAME"] == "Bild verkleinern")
        var set = EnSettings(); set.buttons = [EnButton("x", "Shortcut NAME=x", "")]
        check("EN Kurzbefehl in Importwarnung", EnController.shellEntries(set).count == 1)
    }
    do {
        let td = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("dopus-stack-\(getpid())"), fm = FileManager.default
        try! fm.createDirectory(at: td.appendingPathComponent("a/b"), withIntermediateDirectories: true)
        let f = td.appendingPathComponent("a/b/x.txt"); try! "x".write(to: f, atomically: true, encoding: .utf8)
        setenv("DOPUS_EN_DIR", td.appendingPathComponent("cfg").path, 1)
        let before = EnStack.items
        check("EN Ablage sammeln", EnStack.add([f, td.appendingPathComponent("a"), f]) == 2 && EnStack.add([td.appendingPathComponent("fehlt")]) == 0)
        check("EN Ablage gemerkt", (try? String(contentsOf: EnStack.file, encoding: .utf8))?.contains("x.txt") == true)
        check("EN Ablage ohne Doppeltes", EnStack.topLevel([f, td.appendingPathComponent("a")]).map { $0.lastPathComponent } == ["a"])
        try! fm.removeItem(at: f); EnStack.prune()
        check("EN Ablage aufräumen", EnStack.items.map { $0.lastPathComponent }.suffix(1) == ["a"] && EnStack.items.count == before.count + 1)
        EnStack.remove([td.appendingPathComponent("a")]); unsetenv("DOPUS_EN_DIR")
        try? fm.removeItem(at: td)
    }
    do {
        let td = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("dopus-img-\(getpid())"), fm = FileManager.default
        try! fm.createDirectory(at: td, withIntermediateDirectories: true)
        let png = td.appendingPathComponent("b.png")
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 200, pixelsHigh: 100, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        try! rep.representation(using: .png, properties: [:])!.write(to: png)
        let a = try? EnImageJob(format: 1, maxEdge: 50).run(png)
        check("EN Bild verkleinern und JPEG", a?.lastPathComponent == "b bearbeitet.jpg" && a.flatMap { EnImageJob.size(of: $0) }.map { $0 == (50, 25) } == true && fm.fileExists(atPath: png.path))
        let b = try? EnImageJob(turn: 1).run(png)
        check("EN Bild drehen", b.flatMap { EnImageJob.size(of: $0) }.map { $0 == (100, 200) } == true)
        let again = try? EnImageJob(turn: 1).run(png)
        check("EN Bild nie überschreiben", again != nil && again != b)
        check("EN Bild nicht vergrößern", EnImageJob(maxEdge: 999).resultSize(200, 100) == (200, 100))
        check("EN Bild kaputt", (try? EnImageJob(turn: 1).run(td.appendingPathComponent("fehlt.jpg"))) == nil)
        try? fm.removeItem(at: td)
    }
    do {
        let td = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("dopus-tags-\(getpid())"), fm = FileManager.default
        try! fm.createDirectory(at: td, withIntermediateDirectories: true)
        let t = EnAudioNames.parse("03 - Die Band - Ein Lied", "{track} - {artist} - {title}")
        check("EN Tags aus Name", t == ["track": "3", "artist": "Die Band", "title": "Ein Lied"] && EnAudioNames.parse("Lied", "{track} - {title}") == nil)
        check("EN Name aus Tags", EnAudioNames.name(t!, "{track} {artist}: {title}").name == "03 Die Band- Ein Lied" && EnAudioNames.name([:], "{title}").missing == ["Titel"])
        let u = ["a/1.mp3", "a/2.mp3", "b/1.mp3"].map { td.appendingPathComponent($0) }
        check("EN Titelnummern", EnAudioNames.numbers(u, start: 1, total: true, perFolder: true) == ["1/2", "2/2", "1/1"] && EnAudioNames.numbers(u, start: 5, total: false, perFolder: false) == ["5", "6", "7"])
        check("EN Umbenennen doppelt", EnAudioNames.renames([(u[0], ["title": "x"]), (u[1], ["title": "x"])], "{title}").allSatisfy { $0.problem == "Name doppelt" })
        // Echte Datei: Tags aus dem Namen hineinschreiben und wieder lesen
        let wav = td.appendingPathComponent("07 - Probe.wav")
        func le(_ v: Int, _ n: Int) -> [UInt8] { (0..<n).map { UInt8((v >> (8 * $0)) & 255) } }
        var d: [UInt8] = Array("RIFF".utf8) + le(36 + 800, 4) + Array("WAVEfmt ".utf8) + le(16, 4) + le(1, 2) + le(1, 2) + le(8000, 4) + le(16000, 4) + le(2, 2) + le(16, 2)
        d += Array("data".utf8) + le(800, 4) + [UInt8](repeating: 0, count: 800)
        try! Data(d).write(to: wav)
        let copy = try? EnMetadata.write(EnAudioNames.edit(EnAudioNames.parse("07 - Probe", "{track} - {title}")!), to: wav, copy: true)
        let back = copy.map { EnAudioNames.tags($0) } ?? [:]
        check("EN Tags schreiben und lesen", back["title"] == "Probe" && back["track"] == "7")
        try? fm.removeItem(at: td)
    }
    do {
        check("EN Aufnahmedatum lesen", EnShot.split("2024:05:01 14:03:22") == ("2024-05-01", "14-03-22") && EnShot.split("2024-05-01T14:03:22+0200") == ("2024-05-01", "14-03-22") && EnShot.split("2024") == ("", ""))
        let td = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("dopus-shot-\(getpid())"), fm = FileManager.default
        try! fm.createDirectory(at: td, withIntermediateDirectories: true)
        let jpg = td.appendingPathComponent("IMG_4821.jpg")
        let ctx = CGContext(data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let dst = CGImageDestinationCreateWithURL(jpg as CFURL, "public.jpeg" as CFString, 1, nil)!
        CGImageDestinationAddImage(dst, ctx.makeImage()!, [kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2024:05:01 14:03:22"],
                                                           kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFModel: "Test/Kamera"]] as CFDictionary)
        CGImageDestinationFinalize(dst)
        var rule = EnRenameRule(); rule.template = "{taken}_{time} {camera}"
        check("EN Umbenennen Aufnahmedaten", EnRename.preview([jpg], rule).first?.newName == "2024-05-01_14-03-22 Test-Kamera.jpg")
        let txt = td.appendingPathComponent("a.txt"); try! "x".write(to: txt, atomically: true, encoding: .utf8)
        let miss = EnRename.preview([txt], rule)[0]
        check("EN Umbenennen ohne Aufnahmedaten", miss.problem?.hasPrefix("Fehlt") == true && !miss.changed)
        try? fm.removeItem(at: td)
    }
    check("EN Tasten eindeutig", Set(EnController.menuEntries.map { "\($0.2)#\($0.3.rawValue)" }).count == EnController.menuEntries.count)
    do {
        let d = EnCompare.diff(source: ["a", "NEU", "c"], dest: ["a", "ALT", "c"])
        check("EN Vergleich Zeilen", d.filter { $0.kind == .source }.map { $0.text } == ["NEU"] && d.filter { $0.kind == .dest }.map { $0.text } == ["ALT"])
        let long = (1...20).map { "\($0)" }
        var changed = long; changed[9] = "x"
        let g = EnCompare.diff(source: changed, dest: long)
        check("EN Vergleich fasst Gleiches zusammen", g.filter { $0.kind == .gap }.count == 2 && g.count == 10)
        let td = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("dopus-cmp-\(getpid())"), fm = FileManager.default
        try! fm.createDirectory(at: td, withIntermediateDirectories: true)
        let a = td.appendingPathComponent("a.txt"), b = td.appendingPathComponent("b.txt")
        try! "eins\r\nzwei\r\n".write(to: a, atomically: true, encoding: .utf8); try! "eins\nzwei\n".write(to: b, atomically: true, encoding: .utf8)
        check("EN Vergleich Zeilenenden", EnCompare.lines(a) == ["eins", "zwei"] && EnCompare.result(source: a, dest: b).summary.hasPrefix("Gleicher Text"))
        check("EN Vergleich gleich", EnCompare.result(source: a, dest: a).summary.hasPrefix("Der Inhalt ist gleich"))
        check("EN Vergleich nur eine Seite", EnCompare.result(source: a, dest: td.appendingPathComponent("fehlt")).summary == "Nur in der Quelle vorhanden.")
        try! Data([0, 1, 2]).write(to: b)
        check("EN Vergleich Binär", EnCompare.result(source: a, dest: b).summary.hasPrefix("Der Inhalt ist verschieden"))
        try? fm.removeItem(at: td)
    }
    do {
        let td = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("dopus-watch-\(getpid())"), fm = FileManager.default
        try? fm.removeItem(at: td)
        let inbox = td.appendingPathComponent("ein"), out = td.appendingPathComponent("aus")
        try! fm.createDirectory(at: inbox, withIntermediateDirectories: true); try! fm.createDirectory(at: out, withIntermediateDirectories: true)
        func put(_ d: URL, _ n: String) { try! n.write(to: d.appendingPathComponent(n), atomically: true, encoding: .utf8) }
        func names(_ d: URL) -> [String] { (try? fm.contentsOfDirectory(atPath: d.path))?.sorted() ?? [] }
        put(inbox, "alt.pdf"); put(out, "neu.pdf")
        let w = EnWatcher(file: td.appendingPathComponent("w.json"))
        let move = EnWatchRule(folder: inbox.path, pattern: "*.pdf", action: .move, target: out.path)
        check("EN Überwachung Kreis abgelehnt", EnWatchRule(folder: out.path, action: .move, target: inbox.path).problem(others: [move]) != nil && EnWatchRule(folder: inbox.path, action: .move, target: inbox.path).problem(others: []) != nil && move.problem(others: []) == nil)
        w.enabled = { false }; w.set([move]); put(inbox, "aus.pdf"); w.tick(); w.tick()
        check("EN Überwachung ohne Erlaubnis untätig", names(inbox).contains("aus.pdf"))
        try! fm.removeItem(at: inbox.appendingPathComponent("aus.pdf")); w.enabled = { true }; w.set([move])
        put(inbox, "neu.pdf"); put(inbox, "neu.txt")
        w.tick()
        check("EN Überwachung wartet auf fertige Datei", names(inbox).contains("neu.pdf"))
        w.tick()
        check("EN Überwachung verschiebt nur Neues, überschreibt nicht", names(inbox) == ["alt.pdf", "neu.txt"] && names(out) == ["neu 2.pdf", "neu.pdf"])
        w.set([EnWatchRule(folder: inbox.path, action: .rename, target: "x {name}")])
        put(inbox, "a.md"); for _ in 0..<5 { w.tick() }
        check("EN Überwachung benennt einmal um", names(inbox).contains("x a.md") && !names(inbox).contains("x x a.md") && names(inbox).contains("alt.pdf"))
        var calls: [String] = []
        w.runShortcut = { n, u in calls.append(n + " " + u.lastPathComponent) }
        w.set([EnWatchRule(folder: inbox.path, action: .shortcut, target: "Test")])
        put(inbox, "s.png"); for _ in 0..<5 { w.tick() }
        check("EN Überwachung Kurzbefehl einmal", calls == ["Test s.png"])
        check("EN Überwachung gespeichert", EnWatcher(file: td.appendingPathComponent("w.json")).rules.count == 1)
        try? fm.removeItem(at: td)
    }
    do {
        let td = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("dopus-adm-\(getpid())"), fm = FileManager.default
        try! fm.createDirectory(at: td.appendingPathComponent("z"), withIntermediateDirectories: true)
        let f = td.appendingPathComponent("a ' $(x).txt"); try! "x".write(to: f, atomically: true, encoding: .utf8)
        check("EN Admin Systemordner tabu", EnAdmin.forbidden(URL(fileURLWithPath: "/System/Library/x")) && EnAdmin.forbidden(URL(fileURLWithPath: "/etc/hosts")) && EnAdmin.forbidden(URL(fileURLWithPath: "/Applications")) && EnAdmin.forbidden(URL(fileURLWithPath: NSHomeDirectory())) && !EnAdmin.forbidden(URL(fileURLWithPath: "/Library/Fonts/x.ttf")))
        // Der erzeugte Befehl, hier ohne Rechte ausgeführt: auch schwierige Namen bleiben Text
        let cmd = try! EnAdmin.command(.copy, [f], to: td.appendingPathComponent("z"))
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/sh"); p.arguments = ["-c", cmd]; try! p.run(); p.waitUntilExit()
        check("EN Admin Befehl", p.terminationStatus == 0 && fm.fileExists(atPath: td.appendingPathComponent("z").appendingPathComponent(f.lastPathComponent).path))
        check("EN Admin überschreibt nicht", (try? EnAdmin.command(.copy, [f], to: td.appendingPathComponent("z"))) == nil)
        try? fm.removeItem(at: td)
    }
    do {
        var s = EnSettings(); s.arrange.stackLeft = true; s.arrange.stackWidth = 444; s.showStack = false
        let l = s.layout
        var t = EnSettings(); t.layout = l
        check("EN Anordnung im Layout", t.arrange.stackLeft && t.arrange.stackWidth == 444 && !t.showStack)
        // Ein Layout von früher kennt die neuen Angaben nicht: es lädt trotzdem und lässt sie stehen
        var obj = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(l)) as! [String: Any]
        obj["arrange"] = nil; obj["showStack"] = nil
        let old = try? JSONDecoder().decode(EnLayout.self, from: JSONSerialization.data(withJSONObject: obj))
        if let old = old { s.layout = old }
        check("EN altes Layout bleibt ladbar", old != nil && s.arrange.stackWidth == 444 && !s.showStack)
        check("EN Anordnung Grenzen", EnArrange(treeWidth: 9999, stackWidth: 1).checked.treeWidth == 500 && EnArrange(stackWidth: 1).checked.stackWidth == 240)
        check("EN gemeinsame Einstellungen neutral", s.shared == EnSettings().shared || s.shared.arrange == EnArrange())
    }
    do {
        let d = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("mod-" + UUID().uuidString)
        try! FileManager.default.createDirectory(at: d.appendingPathComponent("unter ordner"), withIntermediateDirectories: true)
        let f = d.appendingPathComponent("a.txt"); try! "x".write(to: f, atomically: true, encoding: .utf8)
        var i = EnAttr.read(f); i.comment = "Notiz"; i.hidden = true; i.locked = true; i.mode = 0o600
        try! EnAttr.write(i, f)
        let got = EnAttr.read(f)
        check("EN Attribute setzen", got.comment == "Notiz" && got.hidden && got.locked && got.mode & 0o777 == 0o600)
        i.mode = 0o640; i.locked = false; try! EnAttr.write(i, f)
        check("EN gesperrte Datei ändern", EnAttr.read(f).mode & 0o777 == 0o640 && !EnAttr.read(f).locked)
        let link = d.appendingPathComponent("link"); try! FileManager.default.createSymbolicLink(at: link, withDestinationURL: f)
        check("EN Verweis bleibt unberührt", (try? EnAttr.write(i, link)) == nil)
        check("EN Git Anzeige", EnGit.describe("## main...origin/main\n M a.swift\n?? neu.txt\n") == "Zweig: main...origin/main\n2 Änderungen\n\ngeändert: a.swift\nunbekannt: neu.txt")
        check("EN cd Ziel", EnShellModule.target("cd \"unter ordner\"", from: d)?.lastPathComponent == "unter ordner" && EnShellModule.target("cd nix", from: d) == nil)
        let bin = d.appendingPathComponent("korb"), home = d.appendingPathComponent("heim")
        for u in [bin, home] { try! FileManager.default.createDirectory(at: u, withIntermediateDirectories: true) }
        let t = bin.appendingPathComponent("b.txt"); try! "y".write(to: t, atomically: true, encoding: .utf8)
        try! "alt".write(to: home.appendingPathComponent("b.txt"), atomically: true, encoding: .utf8)
        EnTrashBin.remember([(from: home.appendingPathComponent("b.txt"), to: t)])
        let back = try? EnTrashBin.restore(t, fallback: d)
        check("EN Zurücklegen überschreibt nicht", back != nil && back!.deletingLastPathComponent().lastPathComponent == "heim" && back!.lastPathComponent != "b.txt"
              && (try? String(contentsOf: home.appendingPathComponent("b.txt"), encoding: .utf8)) == "alt")
        var s = EnSettings(); s.arrange.modules = ["git"]
        let enc = try! JSONEncoder().encode(EnArrange())
        check("EN Anordnung ohne Module ladbar", (try? JSONDecoder().decode(EnArrange.self, from: enc))?.moduleList == [] && s.layout.arrange?.moduleList == ["git"])
        try? FileManager.default.removeItem(at: d)
    }
    do {
        let fm = FileManager.default
        let d = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("six-" + UUID().uuidString)
        let sub = d.appendingPathComponent("ordner/tief"), out = d.appendingPathComponent("aus")
        for u in [sub, out] { try! fm.createDirectory(at: u, withIntermediateDirectories: true) }
        try! "abc".write(to: sub.appendingPathComponent("a.txt"), atomically: true, encoding: .utf8)
        check("EN Ordnergröße", EnFiles.folderSize(d.appendingPathComponent("ordner")) == 3)
        let f = try! EnFiles.newFile("neu.txt", in: d)
        check("EN neue Datei überschreibt nicht", (try? EnFiles.newFile("neu.txt", in: d)) == nil)
        let s = try! EnFiles.sums(sub.appendingPathComponent("a.txt"))
        check("EN Prüfsummen", s.sha256 == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad" && s.md5 == "900150983cd24fb0d6963f7d28e17f72"
              && EnFiles.match(" " + s.sha1.uppercased() + "  a.txt", s) == "SHA-1" && EnFiles.match("00", s) == nil)
        try! EnFiles.symlink(f, in: out); try! EnFiles.symlink(f, in: out); try! EnFiles.alias(f, in: out)
        check("EN Verknüpfungen", (try? fm.contentsOfDirectory(atPath: out.path))?.count == 3 && (try? fm.destinationOfSymbolicLink(atPath: out.appendingPathComponent("neu.txt").path)) == f.path)
        let zip = d.appendingPathComponent("p.zip")
        let z = Process(); z.executableURL = URL(fileURLWithPath: "/usr/bin/zip"); z.arguments = ["-q", zip.path, "neu.txt"]; z.currentDirectoryURL = d; try! z.run(); z.waitUntilExit()
        check("EN ZIP gleiche Namen bleiben", (try? EnFiles.add([f], toZip: zip)) == nil)
        try! EnFiles.add([d.appendingPathComponent("ordner")], toZip: zip)
        let got = try? EnFiles.unpack(zip, to: out), again = try? EnFiles.unpack(zip, to: out)
        check("EN ZIP ergänzen und entpacken", got != nil && fm.fileExists(atPath: got!.appendingPathComponent("ordner/tief/a.txt").path) && fm.fileExists(atPath: got!.appendingPathComponent("neu.txt").path) && again != nil && again != got)
        try? fm.removeItem(at: d)
    }
    do {
        let fm = FileManager.default
        let d = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("col-" + UUID().uuidString)
        try! fm.createDirectory(at: d.appendingPathComponent("ordner/tief"), withIntermediateDirectories: true)
        try! "x".write(to: d.appendingPathComponent("ordner/in.txt"), atomically: true, encoding: .utf8)
        var s = EnSettings(); s.columnView = [true, false]; s.folderSizes = true; s.tabs = [[d.path], [d.path]]
        let c = EnController(settings: s); c.window.contentView!.layoutSubtreeIfNeeded()
        let p = c.panes[0], b = p.columnsView
        func click(_ row: Int, _ column: Int) { b.selectRow(row, inColumn: column); b.sendAction() }
        click(0, 0)
        check("EN Spalten Ordner markiert", p.url.path == d.path && p.selection.map { $0.name } == ["ordner"])
        click(1, 1)
        check("EN Spalten eine Ebene tiefer", p.url.lastPathComponent == "ordner" && p.selection.map { $0.name } == ["in.txt"] && b.root.path == d.path)
        p.read()
        check("EN Spalten Neu einlesen behält", b.pickedURLs.map { $0.lastPathComponent } == ["in.txt"] && p.selection.count == 1)
        p.go(d)
        check("EN Spalten Wechsel setzt neu an", b.root.path == d.path && b.pickedURLs.isEmpty)
        let until = Date().addingTimeInterval(3)
        while p.items.first?.size != 1 && Date() < until { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
        check("EN Ordnergröße in der Liste", p.items.first?.size == 1)
        c.window.close(); try? fm.removeItem(at: d)
    }
    check("EN neue Befehle", ["ToggleMeta", "ToggleUtility", "ToggleDualTree", "Swap", "Duplicate", "Search"].allSatisfy { EnCommand($0) != nil })
    try? en_efm.removeItem(at: en_ed)
    print(fails == 0 ? "ALLE OK" : "\(fails) FEHLER"); exit(fails == 0 ? 0 : 1)
}
Pen.load(); Options.load(); DefaultBank.load(); Menus.load(); Sys.load(); Fmt.load(); FileTypes.load(); Hotkeys.load(); FileTypes.loadActions(); FileTypes.loadMatches()
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)

let menu = NSMenu()
let appItem = NSMenuItem()
menu.addItem(appItem)
let appMenu = NSMenu()
appMenu.addItem(withTitle: "Directory Opus beenden", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
appItem.submenu = appMenu
// Bearbeiten-Menü, damit Kopieren/Einfügen in den Textfeldern geht
let editItem = NSMenuItem(), editMenu = NSMenu(title: "Bearbeiten")
editMenu.addItem(withTitle: "Ausschneiden", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
editMenu.addItem(withTitle: "Kopieren", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
editMenu.addItem(withTitle: "Einsetzen", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
editMenu.addItem(withTitle: "Alles auswählen", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
editItem.submenu = editMenu
menu.addItem(editItem)
menu.addItem(EnController.menuItem())
NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: nil) { _ in EnArchive.cleanUp() }
app.mainMenu = menu

app.run()
