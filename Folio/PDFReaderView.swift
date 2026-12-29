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
    /// Runs just before a link inside the PDF is followed.
    var onFollowLink: () -> Void = {}

    override func perform(_ action: PDFAction) {
        onFollowLink()
        super.perform(action)
    }

    private let highlightHistory = UndoManager()
    override var undoManager: UndoManager? { highlightHistory }

    // Edit > Undo and Redo send these messages to the focused view. Without
    // them, the window would answer with its own, separate history.
    @objc func undo(_ sender: Any?) { highlightHistory.undo() }
    @objc func redo(_ sender: Any?) { highlightHistory.redo() }
}
