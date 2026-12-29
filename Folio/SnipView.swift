import AppKit
import PDFKit

/// A see-through layer over the PDF for dragging a box around part of a slide.
/// It removes itself after one box, or when Escape is pressed.
final class SnipView: NSView {
    /// Gets the page and the box, measured on the page.
    private let onFinish: ((page: PDFPage, box: CGRect)?) -> Void
    private let pdfView: PDFView
    private var start: CGPoint?
    private var box = CGRect.zero { didSet { needsDisplay = true } }

    init(over pdfView: PDFView, onFinish: @escaping ((page: PDFPage, box: CGRect)?) -> Void) {
        self.pdfView = pdfView
        self.onFinish = onFinish
        super.init(frame: pdfView.bounds)
        autoresizingMask = [.width, .height]
        pdfView.addSubview(self)
    }

    required init?(coder: NSCoder) { fatalError("Not used: this view is only made in code.") }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }

    override func mouseDown(with event: NSEvent) {
        start = convert(event.locationInWindow, from: nil)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start else { return }
        let end = convert(event.locationInWindow, from: nil)
        box = CGRect(x: min(start.x, end.x), y: min(start.y, end.y), width: abs(end.x - start.x), height: abs(end.y - start.y))
    }

    override func mouseUp(with event: NSEvent) { finish() }

    override func scrollWheel(with event: NSEvent) {
        pdfView.documentView?.enclosingScrollView?.scrollWheel(with: event)
    }

    func cancel() {
        box = .zero
        finish()
    }

    private func finish() {
        let result = Self.area(of: convert(box, to: pdfView), in: pdfView)
        removeFromSuperview()
        onFinish(result)
    }

    /// The part of a slide inside a box drawn on the PDF. Nil for a box too
    /// small to be meant, or one that lies outside the slides.
    static func area(of box: CGRect, in pdfView: PDFView) -> (page: PDFPage, box: CGRect)? {
        guard let page = pdfView.page(for: CGPoint(x: box.midX, y: box.midY), nearest: true) else { return nil }
        let area = pdfView.convert(box, to: page).intersection(page.bounds(for: .cropBox))
        return area.width >= 5 && area.height >= 5 ? (page, area) : nil
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.25).setFill()
        let shade = NSBezierPath(rect: bounds)
        if !box.isEmpty {
            // Leaves the box itself clear.
            shade.append(NSBezierPath(rect: box))
            shade.windingRule = .evenOdd
        }
        shade.fill()
        guard !box.isEmpty else { return }
        NSColor.controlAccentColor.setStroke()
        NSBezierPath(rect: box).stroke()
    }
}
