import PDFKit
import SwiftUI

/// Puts PDFKit's viewer, which is an AppKit view, inside SwiftUI.
/// `NSViewRepresentable` is SwiftUI's adapter for AppKit views.
struct PDFReaderView: NSViewRepresentable {
    let pdfView: PDFView

    func makeNSView(context: Context) -> PDFView { pdfView }
    func updateNSView(_ view: PDFView, context: Context) {}
}

/// A `PDFView` with its own undo history. Cmd+Z goes to the history of the view
/// that has focus, so highlights never mix with typing in the search field or
/// a note.
final class ReaderPDFView: PDFView {
    /// Counts as the current page while it is set. The thumbnail list asks for
    /// `currentPage` too, so it marks the same slide.
    var jumpTarget: PDFPage?
    override var currentPage: PDFPage? { jumpTarget ?? super.currentPage }

    /// PDFKit compares with the current page while moving, so it needs its own
    /// answer then.
    override func go(to page: PDFPage) {
        jumpTarget = nil
        super.go(to: page)
    }

    /// Whether resizing the view, for example by opening the right column, zooms
    /// so that all of the current slide stays visible.
    private(set) var keepsSlideVisible = false
    /// The zoom from before that. `nil` means as wide as the view.
    private var earlierScale: CGFloat?
    private var fittedScale: CGFloat = 0

    func keepSlideVisible() {
        guard !keepsSlideVisible else { return }
        keepsSlideVisible = true
        earlierScale = autoScales ? nil : scaleFactor
        if let page = currentPage { fit(page) }
    }

    /// Returns to the earlier zoom, unless the person has zoomed since.
    func stopKeepingSlideVisible() {
        guard keepsSlideVisible else { return }
        keepsSlideVisible = false
        guard let page = currentPage, abs(scaleFactor - fittedScale) < 0.001 else { return }
        if let earlierScale { scaleFactor = earlierScale } else { autoScales = true }
        show(page)
    }

    /// Call after another PDF opened, which starts as wide as the view.
    func didOpenDocument() {
        earlierScale = nil
        if keepsSlideVisible, let page = currentPage { fit(page) }
    }

    override func setFrameSize(_ newSize: NSSize) {
        let page = newSize == frame.size ? nil : currentPage
        super.setFrameSize(newSize)
        if keepsSlideVisible, let page { fit(page) }
    }

    private func fit(_ page: PDFPage) {
        let height = convert(page.bounds(for: .cropBox), from: page).height / scaleFactor
        guard bounds.width > 0, bounds.height > 20, height > 0 else { return }
        fittedScale = min(scaleFactorForSizeToFit, (bounds.height - 20) / height)
        scaleFactor = fittedScale
        show(page)
    }

    private func show(_ page: PDFPage) {
        layoutDocumentView()
        go(to: page)
        jumpTarget = page
    }

    /// Runs when a link inside the PDF is clicked, and must call the function it
    /// gets, which follows the link.
    var onFollowLink: (() -> Void) -> Void = { $0() }

    override func perform(_ action: PDFAction) {
        onFollowLink { super.perform(action) }
    }

    private let highlightHistory = UndoManager()
    override var undoManager: UndoManager? { highlightHistory }

    // Edit > Undo and Redo send these messages to the focused view. Without
    // them, the window would answer with its own, separate history.
    @objc func undo(_ sender: Any?) { highlightHistory.undo() }
    @objc func redo(_ sender: Any?) { highlightHistory.redo() }
}
