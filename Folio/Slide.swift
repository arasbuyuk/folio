import PDFKit

/// One slide in the tray: which PDF, and which page of it.
struct Slide: Identifiable {
    /// Kept so the slide can still be drawn after another PDF is opened.
    let document: PDFDocument
    let pageIndex: Int
    let thumbnail: NSImage

    init?(document: PDFDocument, pageIndex: Int) {
        guard let page = document.page(at: pageIndex) else { return nil }
        self.document = document
        self.pageIndex = pageIndex
        thumbnail = page.thumbnail(of: CGSize(width: 400, height: 400), for: .cropBox)
    }

    /// The same page of the same file always has the same id, which is how the
    /// tray recognizes duplicates.
    var id: String { Self.id(document: document, pageIndex: pageIndex) }
    static func id(document: PDFDocument, pageIndex: Int) -> String {
        "\(document.documentURL?.path ?? "")#\(pageIndex)"
    }

    var number: Int { pageIndex + 1 }
    var lectureName: String {
        document.documentURL?.deletingPathExtension().lastPathComponent ?? "Untitled"
    }
}
