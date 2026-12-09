import AppKit

/// Button Iconify (Menü Project; Screenshot des Nutzers): Das Hauptfenster verschwindet, übrig bleibt ein kleines Fenster
/// nur mit der Knopfbank (7 x 6 Knöpfe, ohne Laufwerksspalte) und einer Titelzeile mit Speicher, Datum und Uhrzeit.
/// Die Knöpfe laufen wie im Hauptfenster; das linke Gadget bzw. das Fenster-Gadget rechts holt das Hauptfenster zurück.
final class ButtonBarPanel: NSPanel {
    static var current: ButtonBarPanel?
    private weak var main: NSWindow?
    private var timer: Timer?
    static let lw = 7 * L.gadW + 22, lh = 11 + L.rows * L.gadH + 2

    static func start(main: NSWindow, state: AppState) {
        guard current == nil else { return }
        let sx: CGFloat = 2, sy = 2 * L.pixelAspect
        let size = NSSize(width: CGFloat(lw) * sx, height: (CGFloat(lh) * sy).rounded())
        let origin = NSPoint(x: main.frame.minX, y: main.frame.maxY - size.height)
        let p = ButtonBarPanel(contentRect: NSRect(origin: origin, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        p.main = main
        p.level = .floating
        p.hidesOnDeactivate = false
        let v = BarView(state: state, sx: sx, sy: sy)
        v.onRestore = { p.restore() }
        p.contentView = v
        p.timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in v.needsDisplay = true }
        current = p
        main.orderOut(nil)
        p.orderFrontRegardless()
    }

    func restore() {
        timer?.invalidate()
        orderOut(nil)
        ButtonBarPanel.current = nil
        main?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    override var canBecomeKey: Bool { false }
}

final class BarView: NSView {
    let state: AppState
    let sx: CGFloat, sy: CGFloat
    var onRestore: (() -> Void)?
    init(state: AppState, sx: CGFloat, sy: CGFloat) { self.state = state; self.sx = sx; self.sy = sy; super.init(frame: .zero) }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func logical(_ e: NSEvent) -> (Int, Int) {
        let p = convert(e.locationInWindow, from: nil)
        return (Int(p.x / sx), Int(p.y / sy))
    }
    private func click(_ e: NSEvent, right: Bool) {
        let (x, y) = logical(e)
        if y < 11 {
            if x < 18 || x >= ButtonBarPanel.lw - 22 { onRestore?() } else { window?.performDrag(with: e) }
            return
        }
        let r = (y - 11) / L.gadH, c = x / L.gadW
        guard r >= 0, r < L.rows, c >= 0, c < 7 else { return }
        let b = DefaultBank.button(r * 7 + c)
        state.runBank(right ? b.rmbCmd : b.cmd)
        needsDisplay = true
    }
    override func mouseDown(with e: NSEvent) { click(e, right: false) }
    override func rightMouseDown(with e: NSEvent) { click(e, right: true) }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.scaleBy(x: sx, y: sy)
        ctx.setShouldAntialias(false)
        let r = Renderer(ctx: ctx)
        let w = ButtonBarPanel.lw, h = ButtonBarPanel.lh
        r.fill(0, 0, w, h, Pen.grey)
        // Titelzeile: Schließgadget links, Text, Fenster-Gadgets rechts
        r.fill(0, 0, w, 11, Pen.grey)
        r.fill(0, 10, w, 1, Pen.black)
        r.fill(5, 3, 7, 5, Pen.white); r.fill(5, 3, 7, 1, Pen.black); r.fill(5, 7, 7, 1, Pen.black); r.fill(5, 3, 1, 5, Pen.black); r.fill(11, 3, 1, 5, Pen.black)
        r.fill(18, 0, 2, 10, Pen.black)
        r.text(MainView.clockText(state), 26, 1, fg: Pen.black)
        r.fill(w - 22, 0, 2, 10, Pen.black)
        for (bx, bw) in [(w - 18, 13), (w - 8, 6)] {
            r.fill(bx, 2, bw, 6, Pen.white)
            r.fill(bx, 2, bw, 1, Pen.black); r.fill(bx, 7, bw, 1, Pen.black); r.fill(bx, 2, 1, 6, Pen.black); r.fill(bx + bw - 1, 2, 1, 6, Pen.black)
        }
        // Knopfbank (Laufwerksspalte ausgeblendet)
        ctx.saveGState()
        ctx.translateBy(x: CGFloat(-L.gadW), y: CGFloat(11 - L.gadY))
        r.drawCustomButtons()
        ctx.restoreGState()
        // Rollbalken rechts
        r.fill(7 * L.gadW, 11, 22, h - 11, Pen.grey)
        r.fill(7 * L.gadW, 11, 2, h - 11, Pen.black)
        r.box(7 * L.gadW + 5, 14, 12, 9, bg: Pen.grey)
        r.box(7 * L.gadW + 5, h - 14, 12, 9, bg: Pen.grey)
        r.fill(7 * L.gadW + 9, 28, 6, h - 46, Pen.white)
    }
}
