import PDFKit
import SwiftUI

/// Puts PDFKit's viewer, which is an AppKit view, inside SwiftUI.
/// `NSViewRepresentable` is SwiftUI's adapter for AppKit views.
struct PDFReaderView: NSViewRepresentable {
    let pdfView: PDFView

    func makeNSView(context: Context) -> PDFView { pdfView }
    func updateNSView(_ view: PDFView, context: Context) {}
}
