import AppKit

/// „Show“: Bilddatei im Vollbild auf schwarzem Grund, Einblenden in 1 s; Mausklick blendet in 1 s wieder aus (Beschreibung des Nutzers).
/// Mehrere markierte Bilder werden nacheinander gezeigt.
final class ShowWin: NSWindow {
    static var current: ShowWin?
    static var queue: [URL] = []
    var closing = false

    static func start(_ urls: [URL]) {
        queue = urls.filter { NSImage(contentsOf: $0) != nil }
        next()
    }
    static func next() {
        guard current == nil, !queue.isEmpty, let scr = NSScreen.main else { return }
        let url = queue.removeFirst()
        guard let img = NSImage(contentsOf: url) else { next(); return }
        let w = ShowWin(contentRect: scr.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        w.backgroundColor = .black
        w.level = .mainMenu + 1
        w.alphaValue = 0
        w.isReleasedWhenClosed = false
        let v = ShowView(frame: NSRect(origin: .zero, size: scr.frame.size), image: img)
        v.onDismiss = { w.fadeOut() }
        w.contentView = v
        current = w
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
        w.makeFirstResponder(v)
        NSCursor.setHiddenUntilMouseMoves(true)
        NSAnimationContext.runAnimationGroup({ $0.duration = ShowWin.fadeSeconds; w.animator().alphaValue = 1 }) {
            // „Bildpause“ (System/Bilder,Sounds): bei laufender Bilderfolge nach n Sekunden selbst zum nächsten Bild
            let p = Double(Sys.s["pause"] ?? "0") ?? 0
            if p > 0, !ShowWin.queue.isEmpty { DispatchQueue.main.asyncAfter(deadline: .now() + p) { [weak w] in if let w, ShowWin.current === w { w.fadeOut() } } }
        }
    }
    /// „Einblenddauer“ (Vorgabe 2 = 1 s wie im Original: Einheit halbe Sekunden); 0 = ohne Überblendung
    static var fadeSeconds: Double { max(0, Double(Sys.s["fade"] ?? "2") ?? 2) / 2 }
    override var canBecomeKey: Bool { true }

    func fadeOut() {
        guard !closing else { return }
        closing = true
        NSAnimationContext.runAnimationGroup({ $0.duration = ShowWin.fadeSeconds; self.animator().alphaValue = 0 }) {
            self.orderOut(nil)
            ShowWin.current = nil
            if ShowWin.queue.isEmpty { (NSApp.delegate as? AppDelegate)?.window.makeKeyAndOrderFront(nil) } else { ShowWin.next() }
        }
    }
}

final class ShowView: NSView {
    let image: NSImage
    var onDismiss: (() -> Void)?
    init(frame: NSRect, image: NSImage) { self.image = image; super.init(frame: frame) }
    required init?(coder: NSCoder) { fatalError() }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with e: NSEvent) { onDismiss?() }
    override func rightMouseDown(with e: NSEvent) { onDismiss?() }
    override func keyDown(with e: NSEvent) { onDismiss?() }
    override func draw(_ r: NSRect) {
        NSColor.black.setFill(); bounds.fill()
        let s = image.size
        guard s.width > 0, s.height > 0 else { return }
        let f = min(bounds.width / s.width, bounds.height / s.height)
        let rect = NSRect(x: (bounds.width - s.width * f) / 2, y: (bounds.height - s.height * f) / 2, width: s.width * f, height: s.height * f)
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in: rect)
    }
}
