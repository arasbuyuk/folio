import PDFKit
import SwiftUI

/// PDFKit's own thumbnail list. Linking it to the `PDFView` is enough: it
/// follows the current page, and clicking a thumbnail jumps to that page.
struct ThumbnailsView: NSViewRepresentable {
    let pdfView: PDFView

    func makeNSView(context: Context) -> PDFThumbnailView {
        let view = ReaderThumbnailView()
        view.pdfView = pdfView
        view.thumbnailSize = CGSize(width: 150, height: 110)
        view.maximumNumberOfColumns = 1
        view.backgroundColor = .clear
        return view
    }

    func updateNSView(_ view: PDFThumbnailView, context: Context) {}
}

/// Passes Undo and Redo on to the PDF, so that Cmd+Z also undoes highlights
/// while the thumbnails have focus.
private final class ReaderThumbnailView: PDFThumbnailView {
    private var reader: ReaderPDFView? { pdfView as? ReaderPDFView }

    @objc func undo(_ sender: Any?) { reader?.undo(sender) }
    @objc func redo(_ sender: Any?) { reader?.redo(sender) }
}
