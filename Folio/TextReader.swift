import PDFKit
import Vision

/// Reads the text of PDFs and notes for the search index. All of it runs in the
/// background: `@concurrent` keeps it off the main thread, which draws the app.
nonisolated enum TextReader {
    /// Slides with less text than this are treated as pictures.
    private static let fewestCharacters = 10

    @concurrent static func read(_ url: URL, date: Date) async -> IndexedFile? {
        if url.pathExtension.lowercased() != "pdf" {
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
            return IndexedFile(path: url.path, date: date, pages: [text])
        }
        guard let document = PDFDocument(url: url), !document.isLocked else { return nil }
        let pages = (0..<document.pageCount).map { index in
            autoreleasepool { document.page(at: index)?.string ?? "" }
        }
        let unread = pages.indices.filter { pages[$0].count(where: { !$0.isWhitespace }) < fewestCharacters }
        return IndexedFile(path: url.path, date: date, pages: pages, unreadPages: unread)
    }

    /// Reads the text in a picture of the slide, on this Mac.
    @concurrent static func recognizeText(in url: URL, pageIndex: Int) async -> String {
        guard let page = PDFDocument(url: url)?.page(at: pageIndex),
              let image = page.thumbnail(of: CGSize(width: 2000, height: 2000), for: .cropBox)
                .cgImage(forProposedRect: nil, context: nil, hints: nil)
        else { return "" }

        var request = RecognizeTextRequest()
        request.recognitionLanguages = ["en-US", "tr-TR", "de-DE"].map(Locale.Language.init(identifier:))
        request.automaticallyDetectsLanguage = true
        let lines = (try? await request.perform(on: image)) ?? []
        return lines.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }

    /// Every PDF and note in the folder, with its date. Leaves out files that
    /// are only in iCloud, because reading them would download them.
    @concurrent static func files(in root: URL) async -> [URL: Date] {
        var result: [URL: Date] = [:]
        for url in FolderModel.files(in: root, extensions: ["pdf", "md"]) {
            let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .ubiquitousItemDownloadingStatusKey])
            guard let date = values?.contentModificationDate,
                  values?.ubiquitousItemDownloadingStatus != .notDownloaded else { continue }
            result[url] = date
        }
        return result
    }
}
