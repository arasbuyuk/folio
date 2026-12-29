import PDFKit
import SwiftUI
import UniformTypeIdentifiers

/// Everything about the PDF being read.
///
/// `@Observable` makes SwiftUI redraw any view that reads a property here
/// when that property changes.
@Observable
final class ReaderModel {
    private(set) var document: PDFDocument?
    /// Position in the PDF, counted from 0. Shown to people as `pageIndex + 1`.
    private(set) var pageIndex = 0
    var errorMessage: String?

    var searchText = ""
    var isSearching = false
    private(set) var matches: [PDFSelection] = []
    private(set) var matchIndex = 0
    /// The text that `matches` belongs to, so Return knows if it is up to date.
    private var searchedText = ""

    /// The file's date when Folio last read or wrote it, to notice changes made
    /// by other apps.
    private var fileDate: Date?
    private var hasUnsavedHighlights = false
    private var saveTask: Task<Void, Never>?

    /// PDFKit's viewer keeps its own page, zoom and scroll position. The model
    /// owns it so buttons and menus can talk to it directly.
    let pdfView: PDFView

    private static let lastPagesKey = "lastPages"

    init() {
        pdfView = ReaderPDFView()
        pdfView.displayMode = .singlePageContinuous
        pdfView.autoScales = true
        // PDFView claims dropped files but ignores them. Without this, a PDF
        // dropped on the page would never reach ContentView's drop handler.
        pdfView.unregisterDraggedTypes()
    }

    var title: String {
        document?.documentURL?.deletingPathExtension().lastPathComponent ?? "Folio"
    }

    // MARK: Opening

    func showOpenPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf]
        if panel.runModal() == .OK, let url = panel.url {
            open(url)
        }
    }

    /// Opens a PDF at a given slide, or where it was last left. If the PDF is
    /// already open, this only moves to the slide.
    func open(_ url: URL, slideNumber: Int? = nil) {
        if let slideNumber, url.path == document?.documentURL?.path {
            showSlide(at: slideNumber - 1)
            return
        }
        saveHighlights()
        let newFileDate = Highlighter.modificationDate(of: url)
        guard let newDocument = PDFDocument(url: url) else {
            errorMessage = "“\(url.lastPathComponent)” could not be opened as a PDF."
            return
        }
        // Read this first: showing the document reports page 1 as the current
        // page, which would overwrite the remembered one.
        let startPage = slideNumber.map { $0 - 1 } ?? savedLastPages[url.path] ?? 0

        searchText = ""
        clearMatches()
        document = newDocument
        fileDate = newFileDate
        hasUnsavedHighlights = false
        pdfView.undoManager?.removeAllActions()
        pdfView.document = newDocument
        pdfView.autoScales = true
        showSlide(at: min(max(startPage, 0), newDocument.pageCount - 1))
        focusPDF()
    }

    // MARK: Current page

    /// Called whenever PDFKit reports that another page is showing.
    func pageDidChange() {
        guard let document, let page = pdfView.currentPage, page.document === document else { return }
        pageIndex = document.index(for: page)
        if let path = document.documentURL?.path {
            var pages = savedLastPages
            pages[path] = pageIndex
            UserDefaults.standard.set(pages, forKey: Self.lastPagesKey)
        }
    }

    func showNextSlide() { showSlide(at: pageIndex + 1) }
    func showPreviousSlide() { showSlide(at: pageIndex - 1) }

    /// Does nothing if there is no such slide.
    private func showSlide(at index: Int) {
        guard let document, (0..<document.pageCount).contains(index),
              let page = document.page(at: index) else { return }
        pdfView.go(to: page)
        pageDidChange()
    }

    /// The slide on screen, ready to go into the tray.
    var currentSlide: Slide? {
        document.flatMap { Slide(document: $0, pageIndex: pageIndex) }
    }

    /// Same id as `currentSlide`, without drawing a thumbnail.
    var currentSlideID: Slide.ID? {
        document.map { Slide.id(document: $0, pageIndex: pageIndex) }
    }

    private var savedLastPages: [String: Int] {
        UserDefaults.standard.dictionary(forKey: Self.lastPagesKey) as? [String: Int] ?? [:]
    }

    func focusPDF() {
        pdfView.window?.makeFirstResponder(pdfView)
    }

    // MARK: Highlights

    /// Highlights the selected text, or removes the highlight it touches.
    func toggleHighlight() {
        guard let document, let selection = pdfView.currentSelection else { return }
        guard !document.isEncrypted, document.allowsCommenting else {
            errorMessage = "This PDF is protected, so highlights can't be saved in it."
            return
        }
        guard let change = Highlighter.change(for: selection) else { return }
        apply(change)
        pdfView.clearSelection()
        // The toolbar button may have been clicked from the search field. With
        // the PDF focused, Cmd+Z undoes the highlight.
        focusPDF()
    }

    private func apply(_ change: Highlighter.Change) {
        change.apply()
        change.highlights.forEach { pdfView.annotationsChanged(on: $0.page) }
        hasUnsavedHighlights = true

        // Undoing runs this again with the opposite change. That registers the
        // original change once more, which is what makes redo work.
        pdfView.undoManager?.registerUndo(withTarget: self) { reader in
            reader.apply(change.opposite)
            reader.showPage(of: change)
        }
        pdfView.undoManager?.setActionName("Highlight")

        // Saving a big PDF takes a moment, so wait for a pause in highlighting.
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { saveHighlights() }
        }
    }

    /// Moves to the slide an undo changed, so that it never happens unseen.
    private func showPage(of change: Highlighter.Change) {
        guard let document, let page = change.highlights.first?.page, !pdfView.visiblePages.contains(page) else { return }
        showSlide(at: document.index(for: page))
    }

    /// Also called before another PDF opens and when Folio quits.
    func saveHighlights() {
        saveTask?.cancel()
        guard hasUnsavedHighlights, let document, let url = document.documentURL else { return }
        do {
            try Highlighter.save(document, to: url, lastKnownDate: fileDate)
            fileDate = Highlighter.modificationDate(of: url)
            hasUnsavedHighlights = false
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: Zoom

    func zoomIn() { pdfView.zoomIn(nil) }
    func zoomOut() { pdfView.zoomOut(nil) }
    func zoomToFit() { pdfView.autoScales = true }

    // MARK: Search

    func search() {
        guard searchText != searchedText else { return }
        clearMatches()
        searchedText = searchText
        guard let document, !searchText.isEmpty else { return }

        matches = document.findString(searchText, withOptions: [.caseInsensitive, .diacriticInsensitive])
        for match in matches { match.color = .systemYellow.withAlphaComponent(0.5) }
        pdfView.highlightedSelections = matches

        // Start from the page being read rather than jumping to the beginning.
        matchIndex = matches.firstIndex { match in
            match.pages.first.map { document.index(for: $0) >= pageIndex } ?? false
        } ?? 0
        showMatch()
    }

    func showNextMatch() { moveMatch(by: 1) }
    func showPreviousMatch() { moveMatch(by: -1) }

    var hasNoMatches: Bool { !searchedText.isEmpty && matches.isEmpty }

    private func moveMatch(by step: Int) {
        guard searchText == searchedText else { return search() }
        guard !matches.isEmpty else { return }
        matchIndex = (matchIndex + step + matches.count) % matches.count
        showMatch()
    }

    private func showMatch() {
        guard matches.indices.contains(matchIndex) else { return }
        let match = matches[matchIndex]
        guard let page = match.pages.first else { return }
        // Show the whole slide, not just the line that matched. When zoomed in,
        // the match can still be out of view, so then scroll to it.
        pdfView.go(to: page)
        let matchFrame = pdfView.convert(match.bounds(for: page), from: page)
        if !pdfView.bounds.contains(matchFrame) { pdfView.go(to: match) }
        pdfView.setCurrentSelection(match, animate: true)
    }

    private func clearMatches() {
        matches = []
        matchIndex = 0
        searchedText = ""
        pdfView.highlightedSelections = nil
        pdfView.clearSelection()
    }
}
