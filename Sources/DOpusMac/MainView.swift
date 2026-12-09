import AppKit

/// Zeichenfläche mit festem Logikraster 640x256, ganzzahlig skaliert.
final class MainView: NSView {
    let state: AppState
    private var timer: Timer?
    private var dragSelecting: Bool?       // true = auswählen, false = abwählen
    private var dragLister = 0
    private var cmcPending: (lister: Int, row: Int, time: TimeInterval)?   // erster Klick eines Click-M-Click
    private var diskPending: (lister: Int, right: Bool, time: TimeInterval)?   // erster Klick auf einen Disknamen
    private var dragFrom: (lister: Int, row: Int)?                         // Click-Drag-Release: Eintrag unter der gedrückten Taste
    private var hsDrag: (Int, Int)?             // (Lister, Griffversatz im Knauf)

    init(state: AppState) {
        self.state = state
        Dialogs.state = state
        super.init(frame: NSRect(x: 0, y: 0, width: L.width * 2, height: Int(CGFloat(L.height * 2) * L.pixelAspect)))
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.needsDisplay = true
        }
        Dialogs.view = self
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self))
    }
    override var acceptsFirstResponder: Bool { true }

    /// Freier Arbeitsspeicher (frei + inaktiv + spekulativ), wie „Avail Mem“ auf dem Amiga
    static func freeMemory() -> Int {
        var st = vm_statistics64()
        var cnt = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let ok = withUnsafeMutablePointer(to: &st) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(cnt)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &cnt) } }
        guard ok == KERN_SUCCESS else { return Int(ProcessInfo.processInfo.physicalMemory) }
        return Int(st.free_count + st.inactive_count + st.speculative_count) * Int(vm_kernel_page_size)
    }

    static func clockText(_ s: AppState) -> String {
        let d = Date()
        var parts: [String] = []
        if Sys.on("foot0") {
            let bytes = MainView.freeMemory()
            parts.append(Sys.v["mem0"] == 0 ? "Speicher:\(bytes)" : "Speicher:\(Lister.formatK(bytes))")
        }
        if Sys.on("foot1") { parts.append(String(format: "CPU:%3d%%", CPUMonitor.percent())) }
        if Sys.on("foot2") {
            parts.append(Fmt.dateText(d, names: false))
        }
        if Sys.on("foot3") {
            parts.append(Fmt.timeText(d, seconds: true))
        }
        return parts.joined(separator: "  ")
    }

    // Skalierung und Versatz (ganzzahlig, zentriert)
    /// Breitenfaktor, folgt der Fenstergröße stufenlos
    private var scale: CGFloat {
        let f = min(bounds.width / CGFloat(L.width), bounds.height / (CGFloat(L.height) * L.pixelAspect))
        return max(1, f)   // stufenlos: Fenster ziehen oder Vollbild füllt die Fläche (ohne dunkle Ränder)
    }
    private var scaleY: CGFloat { scale * L.pixelAspect }
    private var origin: CGPoint {
        CGPoint(x: floor((bounds.width - CGFloat(L.width) * scale) / 2),
                y: floor((bounds.height - CGFloat(L.height) * scaleY) / 2))
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.setFillColor(CGColor(gray: 0.1, alpha: 1))
        ctx.fill(bounds)
        ctx.saveGState()
        ctx.translateBy(x: origin.x, y: origin.y)
        ctx.scaleBy(x: scale, y: scaleY)
        ctx.setShouldAntialias(false)
        ctx.interpolationQuality = .none
        Renderer(ctx: ctx).draw(state, clockText: MainView.clockText(state))
        ctx.restoreGState()
    }

    /// Fensterkoordinaten -> logische Pixel
    private func logical(_ e: NSEvent) -> (Int, Int) {
        let p = convert(e.locationInWindow, from: nil)
        return (Int(floor((p.x - origin.x) / scale)), Int(floor((p.y - origin.y) / scaleY)))
    }

    private func listerAt(_ x: Int) -> Int? {
        if x >= 0 && x < L.listerW { return 0 }
        if x >= L.rightX && x < L.rightX + L.listerW { return 1 }
        return nil
    }

    private func rowAt(_ y: Int, lister l: Lister) -> Int? {
        guard y >= L.listY, y < L.listY + L.listH else { return nil }
        let idx = l.top + (y - L.listY) / L.font
        return idx < l.entries.count ? idx : nil
    }

    // MARK: Maus

    // Menüs: Maustaste in der obersten Leiste öffnet, Loslassen auf einem Eintrag führt ihn aus
    private func menuDown(_ x: Int, _ y: Int) -> Bool {
        if state.menuOpen != nil && state.menuSticky {
            // zweiter Klick: Eintrag ausführen oder schließen
            if let m = state.menuOpen, let i = Menus.itemAt(m, x, y) { menuRun(m, i) }
            else if y <= 9, let t = Menus.titleAt(x) { state.menuOpen = t; state.menuItem = nil; state.menuSticky = false; return true }
            state.menuOpen = nil; state.menuItem = nil; state.menuSticky = false
            return true
        }
        guard y >= 0, y <= 9 else { return false }
        state.menuOpen = Menus.titleAt(x) ?? 0
        state.menuItem = nil
        return true
    }

    private func menuMove(_ x: Int, _ y: Int) {
        guard state.menuOpen != nil else { return }
        if y <= 9, let t = Menus.titleAt(x), t != state.menuOpen { state.menuOpen = t }
        state.menuItem = state.menuOpen.flatMap { Menus.itemAt($0, x, y) }
    }

    private func menuUp(_ x: Int, _ y: Int) {
        guard let m = state.menuOpen, !state.menuSticky else { return }
        if let i = Menus.itemAt(m, x, y) { menuRun(m, i); state.menuOpen = nil; state.menuItem = nil }
        else if y <= 9 { state.menuSticky = true }
        else { state.menuOpen = nil; state.menuItem = nil }
    }

    private func menuRun(_ m: Int, _ i: Int) {
        let cmd = Menus.all[m].items[i].cmd
        state.menuOpen = nil; state.menuItem = nil; state.menuSticky = false
        switch cmd {
        case "Quit": state.quitAsk()
        case "Iconify": if let w = window { IconifyStrip.start(main: w, state: state) }
        case "ButtonIconify": if let w = window { ButtonBarPanel.start(main: w, state: state) }
        default: state.runMenu(cmd)
        }
    }

    override func mouseDown(with e: NSEvent) {
        window?.makeFirstResponder(self)
        let (x, y) = logical(e)
        if let d = DirReq.current { d.click(x, y, clicks: e.clickCount); needsDisplay = true; return }
        if let p = PrintWin.current, state.requester == nil { p.click(x, y); needsDisplay = true; return }
        if let v = ViewerWin.current, state.requester == nil {
            if let b = ViewerWin.buttonAt(x, y) { v.press(b, state: state) }
            else if x >= 626, y >= 11, y < 254 { v.top = max(0, min(max(0, v.lineCount - ViewerWin.rows), (y - 12) * v.lineCount / 241 - ViewerWin.rows / 2)) }
            needsDisplay = true; return
        }
        if let o = OutputWin.current, state.requester == nil {
            if x >= OutputWin.x, x < OutputWin.x + 20, y >= OutputWin.y, y < OutputWin.y + 10 { o.close() }
            needsDisplay = true; return
        }
        if state.requester == nil, state.config != nil {
            let pg = state.config!.page
            if let e = Cfg.elementAt(x, y), pg == 1 { state.config?.element = e }
            let pb = Cfg.buttonAt(pg, x, y); state.config?.pressed = pb; state.config?.hot = pb
            state.configPress(x, y)
            needsDisplay = true; return
        }
        if state.requester != nil {
            if var r = state.requester {
                r.pressed = r.buttonAt(x, y); r.hot = r.pressed
                r.protectPress(x, y); r.iconPress(x, y); r.optsPress(x, y); r.browsePress(x, y); r.cyclePress(x, y)
                if state.requester != nil { state.requester = r }
            }
            needsDisplay = true; return
        }
        if menuDown(x, y) { needsDisplay = true; return }
        // Pufferliste offen: Eintrag wählen oder schließen
        if let bi = state.bufListLister {
            let l = state.listers[bi]
            if let it = BufferList.itemAt(bi, l, x, y) {
                if let t = BufferList.tree { l.enter(t[it].url) } else if let d = BufferList.dev { l.enter(d[it].url) } else { l.jumpBuffer(it) }
                state.updateStatus()
            }
            BufferList.dev = nil; BufferList.tree = nil; BufferList.title = nil; BufferList.off = nil
            state.bufListLister = nil; state.bufListItem = nil; needsDisplay = true; return
        }
        // Pfadfeld anklicken: Bearbeiten
        if let i = listerAt(x), y >= L.pathY, y < L.pathY + L.pathH, x - L.listerX(i) >= 16, x - L.listerX(i) < L.listerW - 16 {
            state.beginEdit(i); needsDisplay = true; return
        }
        if state.editLister != nil { state.commitEdit() }
        handleClick(x, y, right: false, clicks: e.clickCount)
        needsDisplay = true
    }

    /// Mittlere Maustaste auf ein Verzeichnisfenster: macht es zum aktiven Fenster (Handbuch: „Single MMB click selects lister“)
    override func otherMouseDown(with e: NSEvent) {
        guard e.buttonNumber == 2, state.requester == nil, state.config == nil, state.menuOpen == nil, state.bufListLister == nil,
              DirReq.current == nil, PrintWin.current == nil, ViewerWin.current == nil, OutputWin.current == nil else { return }
        let (x, y) = logical(e)
        if let i = listerAt(x), y >= L.diskY, y < L.pathY + L.pathH { state.active = i; state.updateStatus(); needsDisplay = true }
    }

    override func rightMouseDown(with e: NSEvent) {
        if state.config != nil { return }
        if state.requester != nil { return }
        let (x, y) = logical(e)
        if menuDown(x, y) { needsDisplay = true; return }
        handleClick(x, y, right: true, clicks: 1)
        needsDisplay = true
    }

    override func rightMouseDragged(with e: NSEvent) {
        let (x, y) = logical(e)
        menuMove(x, y); needsDisplay = true
    }

    override func rightMouseUp(with e: NSEvent) {
        let (x, y) = logical(e)
        menuUp(x, y); needsDisplay = true
    }

    override func mouseDragged(with e: NSEvent) {
        if DirReq.current != nil { return }
        if state.requester == nil, let c = state.config { let (x, y) = logical(e); state.config?.hot = Cfg.buttonAt(c.page, x, y); if c.drag != nil { state.configPress(x, y, drag: true) }; needsDisplay = true; return }
        if state.requester != nil { let (x, y) = logical(e); if var r = state.requester { r.hot = r.buttonAt(x, y); state.requester = r }; needsDisplay = true; return }
        if state.menuOpen != nil { let (x, y) = logical(e); menuMove(x, y); needsDisplay = true; return }
        if hsDrag != nil { let (x, _) = logical(e); hscrollDrag(x - L.listerX(hsDrag!.0)); needsDisplay = true; return }
        guard let sel = dragSelecting else { return }
        let (dx, y) = logical(e)
        let l = state.listers[dragLister]
        // Click-Drag-Release: nach rechts/links ins andere Fenster ziehen, ohne die Zeile zu verlassen; senkrechte Bewegung bricht ab
        if let f = dragFrom {
            if let j = listerAt(dx), j != f.lister { needsDisplay = true; return }
            if rowAt(y, lister: l) != f.row { dragFrom = nil }
        }
        if let r = rowAt(y, lister: l) {
            if sel { l.selected.insert(r) } else { l.selected.remove(r) }
            state.updateStatus()
            needsDisplay = true
        }
    }

    private func hscrollPress(_ i: Int, _ rx: Int) {
        let l = state.listers[i], side = min(i, 1), ms = Fmt.maxScroll(side: side)
        guard ms > 0 else { return }
        if rx < 16 { l.hx = max(0, l.hx - 24) }
        else if rx >= L.listerW - 16 { l.hx = min(ms, l.hx + 24) }
        else {
            let (kx, kw) = Fmt.knob(side: side, hx: l.hx), k0 = 16 + L.edgeW + 1 + kx
            if rx < k0 { l.hx = max(0, l.hx - (L.listerW - 24)) }
            else if rx >= k0 + kw { l.hx = min(ms, l.hx + (L.listerW - 24)) }
            else { hsDrag = (i, rx - k0) }
        }
    }
    private func hscrollDrag(_ rx: Int) {
        guard let (i, off) = hsDrag else { return }
        let l = state.listers[i], side = min(i, 1), ms = Fmt.maxScroll(side: side)
        let (_, kw) = Fmt.knob(side: side, hx: l.hx)
        let tw = L.listerW - 32 - 2 * L.edgeW - 3, pos = max(0, min(tw - kw, rx - off - 16 - L.edgeW - 1))
        l.hx = (tw - kw) > 0 ? ms * pos / (tw - kw) : 0
    }

    override func mouseUp(with e: NSEvent) {
        if DirReq.current != nil { return }
        hsDrag = nil
        if let f = dragFrom, state.requester == nil, state.config == nil {
            let (ux, uy) = logical(e)
            if let j = listerAt(ux), j != f.lister, uy >= L.listY, uy < L.listY + L.listH {
                let l = state.listers[f.lister]
                if f.row < l.entries.count { l.selected.remove(f.row) }       // der Eintrag war vorher nicht ausgewählt
                _ = state.clickMClick(from: f.lister, row: f.row)
                cmcPending = nil
            }
        }
        dragFrom = nil
        dragSelecting = nil
        if state.requester == nil, let c = state.config {
            let (x, y) = logical(e)
            let hit = Cfg.buttonAt(c.page, x, y)
            state.config?.pressed = nil; state.config?.hot = nil; state.config?.drag = nil
            if let p = c.pressed, p == hit { state.configClick(p) }
            needsDisplay = true; return
        }
        if let r = state.requester {
            let (x, y) = logical(e)
            if let p = r.pressed, r.buttonAt(x, y) == p { state.finishRequester(p) }
            else { state.requester?.pressed = nil; state.requester?.hot = nil }
            needsDisplay = true; return
        }
        if state.menuOpen != nil { let (x, y) = logical(e); menuUp(x, y); needsDisplay = true }
    }

    override func mouseMoved(with e: NSEvent) {
        if let bi = state.bufListLister {
            let (x, y) = logical(e); state.bufListItem = BufferList.itemAt(bi, state.listers[bi], x, y); needsDisplay = true; return
        }
        guard state.menuOpen != nil, state.menuSticky else { return }
        let (x, y) = logical(e); menuMove(x, y); needsDisplay = true
    }

    override func scrollWheel(with e: NSEvent) {
        if let bi = state.bufListLister { BufferList.scroll(state.listers[bi], Int(-e.scrollingDeltaY.rounded()) * (e.hasPreciseScrollingDeltas ? 1 : 3)); needsDisplay = true; return }
        if let d = DirReq.current { d.scroll(Int(-e.scrollingDeltaY.rounded()) * (e.hasPreciseScrollingDeltas ? 1 : 3)); needsDisplay = true; return }
        if let v = ViewerWin.current { v.scroll(Int(-e.scrollingDeltaY.rounded()) * (e.hasPreciseScrollingDeltas ? 1 : 3)); needsDisplay = true; return }
        let (x, _) = logical(e)
        let i = listerAt(x) ?? state.active
        let l = state.listers[i]
        // Waagerecht: Trackpad-Wischen seitwärts oder Umschalt + Rad; Rad in Zeilen = 24 px, Trackpad in Punkten / Skalierung
        let unit: CGFloat = e.hasPreciseScrollingDeltas ? 1 / scale : 24
        var dx = e.scrollingDeltaX
        if dx == 0, e.modifierFlags.contains(.shift) { dx = e.scrollingDeltaY }
        if dx != 0 {
            l.hx = max(0, min(Fmt.maxScroll(side: min(i, 1)), l.hx - Int((dx * unit).rounded())))
            if e.scrollingDeltaX != 0 || e.modifierFlags.contains(.shift) { needsDisplay = true; return }
        }
        let delta = Int(-e.scrollingDeltaY.rounded())
        l.top = max(0, min(max(0, l.entries.count - L.lines), l.top + delta))
        needsDisplay = true
    }

    private func handleClick(_ x: Int, _ y: Int, right: Bool, clicks: Int) {
        if state.helpMode {
            if y >= L.gadY, y < L.gadY + L.rows * L.gadH, x / L.gadW >= 1, x / L.gadW <= 7 { state.showHelp(slot: ((y - L.gadY) / L.gadH) * 7 + (x / L.gadW - 1)) }
            else if y >= L.clockY, x >= L.tinyX, (x - L.tinyX) / L.tinyW == 0 { state.toggleHelp() }   // „?“ bricht ab; andere Klicks werden ignoriert
            return
        }
        // Waagerechter Slider
        if let i = listerAt(x), y >= L.hsY, y < L.hsY + L.hsH {
            if Sys.on("hdlScroll") { state.active = i }
            hscrollPress(i, x - L.listerX(i)); state.updateStatus(); return
        }
        // Lister
        if let i = listerAt(x), y >= L.listY, y < L.listY + L.listH {
            let prevActive = state.active
            state.active = i
            let l = state.listers[i]
            if right { state.updateStatus(); return }
            // Click-M-Click: erster Klick auf einen Eintrag, zweiter Klick (innerhalb der Doppelklickzeit) im anderen Fenster
            if let p = cmcPending, p.lister != i, clicks == 1, Date.timeIntervalSinceReferenceDate - p.time <= NSEvent.doubleClickInterval {
                cmcPending = nil
                state.active = prevActive
                if state.clickMClick(from: p.lister, row: p.row) { needsDisplay = true; return }
                state.active = i
            }
            if let r = rowAt(y, lister: l) {
                if clicks >= 2 {
                    let e = l.entries[r]
                    let u = l.url.appendingPathComponent(e.name)
                    if e.isDir { l.enter(u, viaBuffers: Sys.on("jumpdbl")) } else if let ev = FileTypes.event(for: e.name, "Doppelklick") { l.selected = [r]; state.runEvent(ev) } else if Sys.on("hdlDbl") { NSWorkspace.shared.open(u) }
                } else {
                    dragSelecting = !l.selected.contains(r)
                    dragLister = i
                    cmcPending = (i, r, Date.timeIntervalSinceReferenceDate)
                    dragFrom = (dragSelecting! && Sys.on("hdlDrag")) ? (i, r) : nil
                    if dragSelecting! { l.selected.insert(r) } else { l.selected.remove(r) }
                    if Sys.on("icoAuto"), !l.entries[r].name.hasSuffix(".info"), let k = l.entries.firstIndex(where: { $0.name == l.entries[r].name + ".info" }) {
                        if dragSelecting! { l.selected.insert(k) } else { l.selected.remove(k) }
                    }
                    if Sys.on("hdlAttr") { let e = l.entries[r]; state.updateStatus(); state.status = "\(e.name)  \(e.isDir ? "Dir" : String(e.size))  \(Fmt.text("Schutzbits", e, side: 0))  \(Fmt.dateText(e.date, names: false)) \(Fmt.timeText(e.date, seconds: true))" }
                }
            }
            state.updateStatus()
            return
        }
        // Pfad-/Disknamenleiste aktiviert Lister
        if let i = listerAt(x), y >= L.diskY, y < L.pathY + L.pathH {
            // Click-M-Click auf die Disknamen: links = aktives Fenster ins inaktive kopieren, rechts = Fenster tauschen
            if y < L.pathY {
                if clicks >= 2, !right { diskPending = nil; state.active = i; state.showParents(); needsDisplay = true; return }
                if let p = diskPending, p.lister != i, p.right == right, Date.timeIntervalSinceReferenceDate - p.time <= NSEvent.doubleClickInterval {
                    diskPending = nil
                    state.mirrorWindows(from: p.lister, swap: right); return
                }
                diskPending = (i, right, Date.timeIntervalSinceReferenceDate)
            }
            state.active = i
            if y >= L.pathY {
                let rx = x - L.listerX(i)
                if rx < 16 { state.listers[i].goBuffer(-1) }
                else if rx >= L.listerW - 16 { state.listers[i].goBuffer(1) }
            }
            state.updateStatus()
            return
        }
        // Vertikale Slider
        if x >= L.midX, x < L.midX + 2 * L.sliderW, y >= L.sbTop, y < L.sbBottom {
            let i = (x - L.midX) / L.sliderW
            let l = state.listers[i]
            if Sys.on("hdlScroll") { state.active = i; state.updateStatus() }      // „Aktivieren durch Rollbalken“ (Window slider activate)
            if y < L.sbTop + L.arrowH { l.top = max(0, l.top - 1) }
            else if y >= L.sbBottom - L.arrowH { l.top = min(max(0, l.entries.count - L.lines), l.top + 1) }
            else {
                let page = y < (L.sbTop + L.sbBottom) / 2 ? -L.lines : L.lines
                l.top = max(0, min(max(0, l.entries.count - L.lines), l.top + page))
            }
            return
        }
        // Gadget-Raster
        if y >= L.gadY, y < L.gadY + L.rows * L.gadH {
            let r = (y - L.gadY) / L.gadH
            let c = x / L.gadW
            if c == 0, right {   // Rechtsklick auf Laufwerks-Knöpfe: nächste 6 Felder, falls vorhanden (sonst wieder die ersten)
                let next = state.driveScroll + L.rows
                state.driveScroll = next < state.drives.count ? next : 0
            } else if c == 0 {
                let idx = state.driveScroll + r
                if idx < state.drives.count { let du = state.drives[idx].url; state.src.enter(Sys.on("fullpath") ? du.resolvingSymlinksInPath() : du); state.updateStatus() }
            } else if c <= 7 {
                let b = DefaultBank.button(r * 7 + (c - 1))
                state.runBank(right ? b.rmbCmd : b.cmd)
            }
            return
        }
        // Tiny-Buttons unten rechts
        if y >= L.clockY, x >= L.tinyX, Options.tinyButtons {
            switch (x - L.tinyX) / L.tinyW {
            case 0: state.toggleHelp()
            case 1: state.errorHelp()
            case 2: state.filterPattern()
            case 3: state.config = ConfigState()
            case 4: if let w = window { IconifyStrip.start(main: w, state: state) }
            case 5: state.quitAsk()
            default: break
            }
            return
        }
        // Tiny-Buttons Mitte: P R / S A
        if x >= L.midX, x < L.midX + 2 * L.sliderW {
            let col = (x - L.midX) / L.sliderW
            let row = y >= L.pathY && y < L.pathY + L.pathH ? 1 : (y >= L.hsY && y < L.hsY + L.hsH ? 0 : -1)
            switch (row, col) {
            case (0, 0):
                if right { state.run("ClearBuffers") }
                else { state.bufListLister = state.active; state.bufListItem = nil }
            case (0, 1): state.run(right ? "Rescan" : "Reselect")
            case (1, 0): if right { state.showDevices() } else { state.run("Select") }
            case (1, 1): if right { state.showDirTree() } else { state.appleScript() }
            default: break
            }
            state.updateStatus()
        }
    }

    /// Fenster auf n-fache Breite bringen (soweit der Bildschirm reicht)
    func setZoom(_ n: Int) {
        guard let w = window, let scr = w.screen ?? NSScreen.main else { return }
        var cw = CGFloat(L.width * n), ch = CGFloat(L.height) * L.pixelAspect * CGFloat(n)
        let avail = scr.visibleFrame.size, chrome = w.frame.height - w.contentLayoutRect.height
        let k = min(1, avail.width / cw, (avail.height - chrome) / ch)
        cw *= k; ch *= k
        w.setContentSize(NSSize(width: cw.rounded(), height: ch.rounded()))
        w.center()
        needsDisplay = true
    }

    // MARK: Tastatur

    override func keyDown(with e: NSEvent) {
        if let d = DirReq.current { d.key(e); needsDisplay = true; return }
        if let p = PrintWin.current, state.requester == nil { p.key(e); needsDisplay = true; return }
        if e.modifierFlags.contains(.command), let c = e.charactersIgnoringModifiers, let n = Int(c), (1...4).contains(n) {   // Cmd+1…4: Fenstergröße 1x–4x
            setZoom(n); return
        }
        if let v = ViewerWin.current, state.requester == nil {
            switch e.keyCode {
            case 53, 12: v.close()
            case 125: v.scroll(1)
            case 126: v.scroll(-1)
            case 121, 49: v.scroll(ViewerWin.rows - 1)
            case 116: v.scroll(-ViewerWin.rows + 1)
            case 115: v.top = 0
            case 119: v.top = max(0, v.lineCount - ViewerWin.rows)
            default:
                if let c = e.charactersIgnoringModifiers?.uppercased(), let i = ViewerWin.buttons.firstIndex(of: c) { v.press(i, state: state) }
            }
            needsDisplay = true; return
        }
        if let o = OutputWin.current, state.requester == nil {
            if [36, 76, 53, 49].contains(e.keyCode) { o.close() }
            needsDisplay = true; return
        }
        if state.requester == nil, let c = state.config, c.page == 23, c.fmtField != 0 {
            let i = c.fmtField - 1
            switch e.keyCode {
            case 36, 76, 53: state.config?.fmtField = 0
            case 51: Fmt.lens[i] /= 10
            default:
                if let ch = e.characters, let d = Int(ch.filter { $0.isNumber && $0.isASCII }), Fmt.lens[i] * 10 + d <= 999 { Fmt.lens[i] = Fmt.lens[i] * 10 + d }
            }
            needsDisplay = true; return
        }
        if state.requester == nil, let c = state.config, c.page == 13, c.hkField, c.hkSel >= 0, c.hkSel < c.hkDraft.count {
            var s = c.hkDraft[c.hkSel]
            switch e.keyCode {
            case 36, 76, 53: state.config?.hkField = false
            case 51: if !s.isEmpty { s.removeLast() }
            default:
                if let ch = e.characters, !e.modifierFlags.contains(.command) {
                    s += ch.filter { ($0.unicodeScalars.first?.value ?? 0) >= 32 && ($0.unicodeScalars.first?.value ?? 0) < 0xF700 }
                }
            }
            if state.config?.hkField == true { state.config?.hkDraft[c.hkSel] = s }
            needsDisplay = true; return
        }
        if state.requester == nil, let c = state.config, c.page == 35, c.hkRec || c.hkEdField != 0 { state.hotkeyEdKey(e); needsDisplay = true; return }
        if state.requester == nil, state.config == nil, state.editLister == nil, OutputWin.current == nil, let cb = Hotkeys.combo(e), e.modifierFlags.contains(.control) || e.modifierFlags.contains(.option) || e.modifierFlags.contains(.command), let hk = Hotkeys.defs.first(where: { $0.key == cb && !$0.lines.isEmpty }) { state.runHotkey(hk); needsDisplay = true; return }
        if state.requester == nil, state.config == nil, state.editLister == nil, OutputWin.current == nil, let cb = Hotkeys.combo(e), e.modifierFlags.contains(.control) || e.modifierFlags.contains(.option) || e.modifierFlags.contains(.command), let slot = (0..<42).first(where: { DefaultBank.lmbKey[$0] == cb || DefaultBank.rmbKey[$0] == cb }) { state.runBank(DefaultBank.lmbKey[slot] == cb ? DefaultBank.lmbCmd[slot] : DefaultBank.rmbCmd[slot]); needsDisplay = true; return }
        if state.requester == nil, let c = state.config, c.page == 34, c.mchField != 0 { state.matchKey(e.keyCode, e.modifierFlags.contains(.command) ? nil : e.characters); needsDisplay = true; return }
        if state.requester == nil, let c = state.config, c.page == 33, c.clsField != 0 { state.classKey(e.keyCode, e.modifierFlags.contains(.command) ? nil : e.characters); needsDisplay = true; return }
        if state.requester == nil, let c = state.config, c.page == 12, c.ftField, c.ftSel < c.ftDraft.count {
            var s = c.ftDraft[c.ftSel].name
            switch e.keyCode {
            case 36, 76, 53: state.config?.ftField = false
            case 51: if !s.isEmpty { s.removeLast() }
            default:
                if let ch = e.characters, !e.modifierFlags.contains(.command) {
                    s += ch.filter { ($0.unicodeScalars.first?.value ?? 0) >= 32 && ($0.unicodeScalars.first?.value ?? 0) < 0xF700 }
                }
            }
            if state.config?.ftField == true { state.config?.ftDraft[c.ftSel].name = s }
            needsDisplay = true; return
        }
        if state.requester == nil, let c = state.config, (c.page >= 8 && c.page <= 10) || c.page == 15 || c.page >= 15, !c.sysField.isEmpty || c.sysRec {
            if c.sysRec {
                if e.keyCode == 53 { state.config?.sysRec = false; needsDisplay = true; return }
                let m = e.modifierFlags
                var parts: [String] = []
                if m.contains(.control) { parts.append("CONTROL") }
                if m.contains(.shift) { parts.append("LSHIFT") }
                if m.contains(.option) { parts.append("LALT") }
                if m.contains(.command) { parts.append("LAMIGA") }
                if let k = e.charactersIgnoringModifiers?.uppercased(), let f = k.unicodeScalars.first, f.value >= 33, f.value < 0xF700 { parts.append(k) }
                if !parts.isEmpty { Sys.s["hotkey"] = parts.joined(separator: " + ") }
                state.config?.sysRec = false; needsDisplay = true; return
            }
            let kb = c.sysField, k = Sys.real(kb)
            switch e.keyCode {
            case 36, 76, 53: state.config?.sysField = ""
            case 51: if var s = Sys.s[k], !s.isEmpty { s.removeLast(); Sys.s[k] = s }
            default:
                if let ch = e.characters, !e.modifierFlags.contains(.command) {
                    let d = Sys.textKeys.contains(kb) ? ch.filter { ($0.unicodeScalars.first?.value ?? 0) >= 32 && ($0.unicodeScalars.first?.value ?? 0) < 0xF700 } : ch.filter { $0.isNumber && $0.isASCII }
                    if (Sys.s[k] ?? "").count + d.count <= (Sys.textKeys.contains(kb) ? 60 : 5) { Sys.s[k, default: ""] += d }
                }
            }
            needsDisplay = true; return
        }
        if state.requester == nil, let c = state.config, c.page == 7, c.menuField, c.menuCol >= 0, c.menuCol < c.menuDraft.count {
            let col = c.menuCol, row = c.menuRow
            var s = row >= 0 ? Menus.text(c.menuDraft[col].items[row]) : c.menuDraft[col].title
            var done = false
            switch e.keyCode {
            case 36, 76, 53: state.config?.menuField = false; done = true
            case 51: if !s.isEmpty { s.removeLast() }
            default:
                if let ch = e.characters, !e.modifierFlags.contains(.command) {
                    s += ch.filter { ($0.unicodeScalars.first?.value ?? 0) >= 32 && ($0.unicodeScalars.first?.value ?? 0) < 0xF700 }
                }
            }
            if !done {
                var m = c.menuDraft
                if row >= 0 { var it = m[col].items; it[row] = Menus.parse(s); m[col] = MenuDef(title: m[col].title, items: it) }
                else { m[col] = MenuDef(title: s, items: m[col].items) }
                state.config?.menuDraft = m
            }
            needsDisplay = true; return
        }
        if state.requester == nil, let c = state.config, c.page == 6, c.drvField != 0, c.drvSel < c.drvNames.count {
            let i = c.drvSel
            switch e.keyCode {
            case 36, 76, 53: state.config?.drvField = 0
            case 51:
                if c.drvField == 1, !c.drvNames[i].isEmpty { state.config?.drvNames[i].removeLast() }
                if c.drvField == 2, !c.drvPaths[i].isEmpty { state.config?.drvPaths[i].removeLast() }
            default:
                if let s = e.characters, !e.modifierFlags.contains(.command) {
                    let f = s.filter { ($0.unicodeScalars.first?.value ?? 0) >= 32 && ($0.unicodeScalars.first?.value ?? 0) < 0xF700 }
                    if c.drvField == 1 { state.config?.drvNames[i] += f } else { state.config?.drvPaths[i] += f }
                }
            }
            needsDisplay = true; return
        }
        if state.requester == nil, let c = state.config, c.page == 5, c.edField != 0 || c.edRec {
            if c.edRec {
                if e.keyCode != 53, let k = Hotkeys.combo(e) { state.config?.edKey = k }
                state.config?.edRec = false; needsDisplay = true; return
            }
            switch e.keyCode {
            case 36, 76, 53: state.config?.edField = 0
            case 51:
                if c.edField == 1, !c.edName.isEmpty { state.config?.edName.removeLast() }
                if c.edField == 3, c.edLine >= 0, c.edLine < c.edLines.count, !c.edLines[c.edLine].cmd.isEmpty { state.config?.edLines[c.edLine].cmd.removeLast() }
                if c.edField >= 4 { state.config?.edNum[c.edField - 4] /= 10 }
            default:
                if let s = e.characters, !e.modifierFlags.contains(.command) {
                    let f = s.filter { ($0.unicodeScalars.first?.value ?? 0) >= 32 && ($0.unicodeScalars.first?.value ?? 0) < 0xF700 }
                    if c.edField == 1 { state.config?.edName += f }
                    else if c.edField == 3, c.edLine >= 0, c.edLine < c.edLines.count { state.config?.edLines[c.edLine].cmd += f }
                    else if c.edField >= 4 { let n = Int(String(c.edNum[c.edField - 4]) + f.filter { $0.isNumber }) ?? 0; state.config?.edNum[c.edField - 4] = min(n, 999_999_999) }
                }
            }
            needsDisplay = true; return
        }
        if state.requester == nil, let c = state.config {
            if e.keyCode == 53 { state.configClick(c.page == 0 ? "Abbrechen" : "Abbrechen") }
            needsDisplay = true; return
        }
        if var r = state.requester {
            let last = r.buttons.count - 1
            switch e.keyCode {
            case 36, 76: state.finishRequester(0)
            case 53: state.finishRequester(last)
            case 51 where r.input != nil: if r.fresh { r.input = ""; r.fresh = false; state.requester = r } else if !(r.input!.isEmpty) { r.input!.removeLast(); state.requester = r }
            default:
                if e.modifierFlags.contains(.command), e.charactersIgnoringModifiers == "v", r.input != nil,
                   let s = NSPasteboard.general.string(forType: .string) {
                    r.input! += s.replacingOccurrences(of: "\n", with: ""); state.requester = r
                } else if let c = e.characters, !e.modifierFlags.contains(.command) {
                    if r.input != nil {
                        if r.fresh { r.input = ""; r.fresh = false }
                        r.input! += c.filter { ($0.unicodeScalars.first?.value ?? 0) >= 32 && ($0.unicodeScalars.first?.value ?? 0) < 256 }
                        state.requester = r
                    } else if r.bits != nil, let ch = c.first?.uppercased().first, let i = ProtectBits.letters.firstIndex(of: ch) {
                        r.bits! ^= ProtectBits.bit(i); state.requester = r
                    } else if let ch = c.first, let b = r.hotkeyButton(ch) { state.finishRequester(b) }
                }
            }
            needsDisplay = true
            return
        }
        if state.editLister != nil {
            switch e.keyCode {
            case 36, 76: state.commitEdit()
            case 53: state.editLister = nil
            case 51: if state.editFresh { state.editText = "" } else if !state.editText.isEmpty { state.editText.removeLast() }; state.editFresh = false
            default:
                if state.editFresh, !e.modifierFlags.contains(.command) { state.editText = ""; state.editFresh = false }
                if e.modifierFlags.contains(.command), e.charactersIgnoringModifiers == "v",
                   let s = NSPasteboard.general.string(forType: .string) { state.editText += s.replacingOccurrences(of: "\n", with: "") }
                else if let c = e.characters, !e.modifierFlags.contains(.command) {
                    state.editText += c.filter { ($0.unicodeScalars.first?.value ?? 0) >= 32 && ($0.unicodeScalars.first?.value ?? 0) < 256 }
                }
            }
            needsDisplay = true
            return
        }
        let l = state.src
        if e.modifierFlags.contains(.option), e.keyCode == 123 || e.keyCode == 124 {
            l.goBuffer(e.keyCode == 123 ? -1 : 1); state.updateStatus(); needsDisplay = true; return
        }
        switch e.keyCode {
        case 48, 49: state.active = 1 - state.active; state.updateStatus()          // TAB / Space
        case 125: l.top = min(max(0, l.entries.count - L.lines), l.top + 1)         // runter
        case 126: l.top = max(0, l.top - 1)                                         // hoch
        case 121: l.top = min(max(0, l.entries.count - L.lines), l.top + L.lines)   // PgDn
        case 116: l.top = max(0, l.top - L.lines)                                   // PgUp
        case 115: l.top = 0                                                         // Pos1
        case 119: l.top = max(0, l.entries.count - L.lines)                         // Ende
        default: super.keyDown(with: e)
        }
        needsDisplay = true
    }
}
