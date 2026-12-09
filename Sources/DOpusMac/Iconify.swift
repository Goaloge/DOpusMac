import AppKit

/// Iconify (Tiny-Button „I“ / Project → Iconify; Screenshot des Nutzers): Das Hauptfenster verschwindet, übrig bleibt ein
/// schmaler Streifen mit Speicher, Datum und Uhrzeit. Ein Klick darauf holt das Hauptfenster zurück.
final class IconifyStrip: NSPanel {
    static var current: IconifyStrip?
    private weak var main: NSWindow?
    private let state: AppState
    private var timer: Timer?

    static func start(main: NSWindow, state: AppState) {
        guard current == nil else { return }
        let text = MainView.clockText(state)
        let lw = 20 + max(10, text.count) * 8 + 20, lh = 12, sc = 2
        let origin = NSPoint(x: main.frame.minX, y: main.frame.maxY - CGFloat(lh * sc))
        let s = IconifyStrip(contentRect: NSRect(origin: origin, size: NSSize(width: lw * sc, height: lh * sc)),
                             styleMask: [.borderless], backing: .buffered, defer: false)
        s.main = main
        s.level = .floating
        s.hidesOnDeactivate = false
        s.isMovableByWindowBackground = true
        let v = StripView(state: state, lw: lw, lh: lh, sc: CGFloat(sc))
        v.onClick = { s.restore() }
        v.onLeftGadget = { QuitPanel.show(near: s, quit: { NSApp.terminate(nil) }, full: { s.restore() }) }
        s.contentView = v
        s.timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in v.needsDisplay = true }
        current = s
        main.orderOut(nil)
        s.orderFrontRegardless()
    }

    func restore() {
        timer?.invalidate()
        orderOut(nil)
        IconifyStrip.current = nil
        main?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    init(contentRect: NSRect, styleMask: NSWindow.StyleMask, backing: NSWindow.BackingStoreType, defer flag: Bool, state: AppState? = nil) {
        self.state = state ?? AppState()
        super.init(contentRect: contentRect, styleMask: styleMask, backing: backing, defer: flag)
    }
    override var canBecomeKey: Bool { false }
}

final class StripView: NSView {
    let state: AppState
    let lw: Int, lh: Int, sc: CGFloat
    var onClick: (() -> Void)?
    var onLeftGadget: (() -> Void)?
    init(state: AppState, lw: Int, lh: Int, sc: CGFloat) {
        self.state = state; self.lw = lw; self.lh = lh; self.sc = sc
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    /// Rechtes Gadget holt das Hauptfenster zurück, das linke Kästchen öffnet einen Dialog (folgt), sonst wird der Streifen verschoben.
    override func mouseDown(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil)
        let x = Int(p.x / sc), y = Int(p.y / sc)
        if y >= 3, y < 10, x >= lw - 14, x < lw - 2 { onClick?(); return }
        if y >= 3, y < 10, x >= 3, x < 12 { onLeftGadget?(); return }
        window?.performDrag(with: e)
    }
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.scaleBy(x: sc, y: sc)
        ctx.setShouldAntialias(false)
        let r = Renderer(ctx: ctx)
        r.fill(0, 0, lw, lh, Pen.black)
        r.box(1, 1, lw - 2, lh - 2, bg: Pen.grey)
        r.box(3, 3, 9, 7, bg: Pen.grey)
        r.box(lw - 14, 3, 12, 7, bg: Pen.grey)
        r.fill(lw - 11, 5, 6, 3, Pen.black)
        r.text(MainView.clockText(state), 18, 2, fg: Pen.black)
    }
}

/// Linkes Kästchen des Streifens (Screenshot des Nutzers): „DirectoryOpus wirklich verlassen?“ – Quit / Vollbild / Abbrechen
final class QuitPanel: NSPanel {
    static var current: QuitPanel?
    static func show(near strip: NSWindow, quit: @escaping () -> Void, full: @escaping () -> Void) {
        guard current == nil else { return }
        let lw = 330, lh = 62, sc = 2
        let o = NSPoint(x: strip.frame.minX, y: strip.frame.minY - CGFloat(lh * sc) - 8)
        let p = QuitPanel(contentRect: NSRect(origin: o, size: NSSize(width: lw * sc, height: lh * sc)), styleMask: [.borderless], backing: .buffered, defer: false)
        p.level = .floating + 1
        p.hidesOnDeactivate = false
        let v = QuitView(lw: lw, lh: lh, sc: CGFloat(sc))
        v.onChoice = { i in
            p.orderOut(nil); QuitPanel.current = nil
            if i == 0 { quit() } else if i == 1 { full() }
        }
        p.contentView = v
        current = p
        p.orderFrontRegardless()
    }
}

final class QuitView: NSView {
    let lw: Int, lh: Int, sc: CGFloat
    var onChoice: ((Int) -> Void)?
    let labels = ["Quit", "Vollbild", "Abbrechen"]
    var pressed: Int?
    init(lw: Int, lh: Int, sc: CGFloat) { self.lw = lw; self.lh = lh; self.sc = sc; super.init(frame: .zero) }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    private func btnRect(_ i: Int) -> (Int, Int, Int, Int) { let bw = 90, gap = (lw - 6 - 3 * bw) / 4; return (3 + gap + i * (bw + gap), 42, bw, 12) }
    private func hit(_ e: NSEvent) -> Int? {
        let p = convert(e.locationInWindow, from: nil); let x = Int(p.x / sc), y = Int(p.y / sc)
        for i in 0..<3 { let (bx, by, bw, bh) = btnRect(i); if x >= bx, x < bx + bw, y >= by, y < by + bh { return i } }
        return nil
    }
    override func mouseDown(with e: NSEvent) { pressed = hit(e); needsDisplay = true }
    override func mouseUp(with e: NSEvent) { let h = hit(e); if let p = pressed, p == h { onChoice?(p) }; pressed = nil; needsDisplay = true }
    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.scaleBy(x: sc, y: sc); ctx.setShouldAntialias(false)
        let r = Renderer(ctx: ctx)
        r.fill(0, 0, lw, lh, Pen.black)
        r.box(1, 1, lw - 2, lh - 2, bg: Pen.grey)
        r.fill(2, 2, lw - 4, 10, Pen.blue)
        r.text("DirectoryOpus Anfrage...", 4, 3, fg: Pen.white)
        r.textCentered("DirectoryOpus wirklich verlassen?", 2, 18, lw - 4, 10, fg: Pen.black)
        for (i, l) in labels.enumerated() {
            let (bx, by, bw, bh) = btnRect(i), down = pressed == i
            r.box(bx, by, bw, bh, bg: Pen.grey, raised: !down)
            r.textCentered(l, bx, by + (down ? 1 : 0), bw, bh, fg: Pen.black)
        }
    }
}
