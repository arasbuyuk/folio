import PDFKit
import SwiftUI
import UniformTypeIdentifiers

/// The two questions Folio asks about slide numbers.
enum SlidePrompt {
    case goTo, addToTray
}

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
    /// Goes up whenever highlights are written to the file.
    private(set) var saveCount = 0
    /// Goes up whenever a highlight is added or removed.
    private(set) var highlightChanges = 0
    /// The small dialog that asks for slide numbers, if it is open.
    var slidePrompt: SlidePrompt?

    var searchText = ""
    var isSearching = false
    private(set) var matches: [PDFSelection] = []
    private(set) var matchIndex = 0
    /// The text that `matches` belongs to, so Return knows if it is up to date.
    private var searchedText = ""
    private static let matchColor = NSColor.systemYellow.withAlphaComponent(0.5)

    /// The file's date when Folio last read or wrote it, to notice changes made
    /// by other apps.
    private var fileDate: Date?
    private(set) var hasUnsavedHighlights = false
    private var saveTask: Task<Void, Never>?

    /// PDFKit's viewer keeps its own page, zoom and scroll position. The model
    /// owns it so buttons and menus can talk to it directly.
    let pdfView: PDFView
    let memory: FileMemory

    /// The slide last jumped to. See `updatePageIndex`.
    private var jumpTarget: PDFPage? {
        get { (pdfView as? ReaderPDFView)?.jumpTarget }
        set { (pdfView as? ReaderPDFView)?.jumpTarget = newValue }
    }

    init(memory: FileMemory) {
        self.memory = memory
        let view = ReaderPDFView()
        pdfView = view
        pdfView.displayMode = .singlePageContinuous
        pdfView.autoScales = true
        // PDFView claims dropped files but ignores them. Without this, a PDF
        // dropped on the page would never reach ContentView's drop handler.
        pdfView.unregisterDraggedTypes()
        view.onFollowLink = { [weak self] follow in self?.followLink(follow) }
    }

    /// Opens the PDF that was open last time, if it still exists.
    func openLast() {
        if document == nil, let url = memory.recent.first { open(url) }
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
        rememberPlace()
        show(url, slideNumber: slideNumber)
    }

    /// Like `open`, but Back skips it.
    func show(_ url: URL, slideNumber: Int?) {
        if let slideNumber, url.path == document?.documentURL?.path {
            showSlide(at: slideNumber - 1)
            return
        }
        saveHighlights()
        cancelSnip()
        let newFileDate = Highlighter.modificationDate(of: url)
        guard let newDocument = PDFDocument(url: url) else {
            errorMessage = "“\(url.lastPathComponent)” could not be opened as a PDF."
            return
        }
        memory.didOpen(url)
        // Read this first: showing the document reports page 1 as the current
        // page, which would overwrite the remembered one.
        let startPage = slideNumber.map { $0 - 1 } ?? memory.pageIndex(for: url) ?? 0

        searchText = ""
        clearMatches()
        jumpTarget = nil
        linkStart = nil
        document = newDocument
        fileDate = newFileDate
        hasUnsavedHighlights = false
        pdfView.undoManager?.removeAllActions()
        pdfView.document = newDocument
        pdfView.autoScales = true
        (pdfView as? ReaderPDFView)?.didOpenDocument()
        showSlide(at: min(max(startPage, 0), newDocument.pageCount - 1))
        focusPDF()
    }

    /// Call after Folio renames a PDF or a folder with PDFs in it. An open PDF
    /// can't change its address, so it is opened again at the same slide.
    func didRename(_ rename: Rename) {
        memory.didRename(rename)
        // Opening the PDF again below forgets this.
        let start = linkStart.map { Place(url: rename.url($0.url), pageIndex: $0.pageIndex) }
        defer { linkStart = start }
        for index in backPlaces.indices { backPlaces[index].url = rename.url(backPlaces[index].url) }
        for index in forwardPlaces.indices { forwardPlaces[index].url = rename.url(forwardPlaces[index].url) }
        if let url = document?.documentURL, rename.path(url.path) != url.path {
            show(rename.url(url), slideNumber: pageIndex + 1)
        }
    }

    // MARK: Current page

    /// Called whenever the PDF scrolls or PDFKit reports another page.
    ///
    /// PDFKit calls the slide in the middle of the window the current one. In a
    /// tall window that can be the slide below the one just opened, so a slide
    /// that was jumped to stays current for as long as all of it is visible.
    func updatePageIndex() {
        guard let document else { return }
        if let target = jumpTarget, !isFullyVisible(target) { jumpTarget = nil }
        guard let page = pdfView.currentPage, page.document === document else { return }
        let index = document.index(for: page)
        if index != pageIndex { pageIndex = index }
        if let linkStart, linkStart == currentPlace { self.linkStart = nil }
        if let url = document.documentURL { memory.setPageIndex(index, for: url) }
    }

    private func isFullyVisible(_ page: PDFPage) -> Bool {
        // Before the window is laid out there is nothing to measure yet.
        guard pdfView.window != nil, pdfView.bounds.height > 0 else { return true }
        let frame = pdfView.convert(page.bounds(for: .cropBox), from: page)
        return frame.minY >= -1 && frame.maxY <= pdfView.bounds.height + 1
    }

    func showNextSlide() { showSlide(at: pageIndex + 1) }
    func showPreviousSlide() { showSlide(at: pageIndex - 1) }

    private func jump(to page: PDFPage) {
        pdfView.go(to: page)
        jumpTarget = page
        // Tells the thumbnail list to look at the current page again.
        NotificationCenter.default.post(name: .PDFViewPageChanged, object: pdfView)
    }

    /// Does nothing if there is no such slide.
    private func showSlide(at index: Int) {
        guard let document, (0..<document.pageCount).contains(index),
              let page = document.page(at: index) else { return }
        jump(to: page)
        updatePageIndex()
    }

    /// The slide on screen, ready to go into the tray.
    var currentSlide: Slide? { slide(at: pageIndex) }

    func slide(at index: Int) -> Slide? {
        (document?.documentURL?.path).map { Slide(path: $0, pageIndex: index) }
    }

    // MARK: Snipping

    private weak var snipView: SnipView?
    private(set) var isSnipping = false

    /// Lets the person drag a box around part of a slide, and passes on that
    /// part. Calling it again, or pressing Escape, stops.
    func snip(onFinish: @escaping (Slide) -> Void) {
        guard document != nil else { return }
        if isSnipping { return cancelSnip() }
        isSnipping = true
        snipView = SnipView(over: pdfView) { [weak self] result in
            guard let self else { return }
            isSnipping = false
            focusPDF()
            guard let result, let document, result.page.document === document,
                  var slide = slide(at: document.index(for: result.page)) else { return }
            slide.area = result.box
            onFinish(slide)
        }
    }

    func cancelSnip() { snipView?.cancel() }

    // MARK: Back and forward

    struct Place: Equatable {
        var url: URL
        let pageIndex: Int
    }

    /// Where you were before each jump, newest last. Turning pages is not a jump.
    private var backPlaces: [Place] = []
    private var forwardPlaces: [Place] = []

    var canGoBack: Bool { !backPlaces.isEmpty }
    var canGoForward: Bool { !forwardPlaces.isEmpty }

    private var currentPlace: Place? {
        document?.documentURL.map { Place(url: $0, pageIndex: pageIndex) }
    }

    /// Notes the current place, so that Back returns to it.
    func rememberPlace() {
        guard let currentPlace, backPlaces.last != currentPlace else { return }
        backPlaces.append(currentPlace)
        forwardPlaces = []
    }

    func goBack() { travel(from: &backPlaces, to: &forwardPlaces) }
    func goForward() { travel(from: &forwardPlaces, to: &backPlaces) }

    private func travel(from places: inout [Place], to otherPlaces: inout [Place]) {
        guard let place = places.popLast(), let start = currentPlace else { return }
        otherPlaces.append(start)
        show(place.url, slideNumber: place.pageIndex + 1)
    }

    /// The slide on which a link was clicked, until the person is back there or
    /// opens another PDF. A button on the slide offers to return to it.
    private(set) var linkStart: Place?

    /// Opens the slide a link points to.
    func openLink(_ url: URL, slideNumber: Int?) {
        followLink { open(url, slideNumber: slideNumber) }
    }

    private func followLink(_ follow: () -> Void) {
        rememberPlace()
        let start = currentPlace
        follow()
        updatePageIndex()
        // A link can also lead to the same slide or to a website.
        if start != currentPlace { linkStart = start }
    }

    func returnToLink() {
        guard let start = linkStart else { return }
        linkStart = nil
        // Going back, if possible, lets Forward return to the link's target.
        if backPlaces.last == start { goBack() } else { open(start.url, slideNumber: start.pageIndex + 1) }
    }

    func forgetLink() { linkStart = nil }

    /// Jumps to a slide by its number, counted from 1.
    func goToSlide(_ number: Int) {
        guard let document, (1...document.pageCount).contains(number) else { return }
        rememberPlace()
        showSlide(at: number - 1)
    }

    func focusPDF() {
        pdfView.window?.makeFirstResponder(pdfView)
    }

    // MARK: Highlights

    /// The color that H and the toolbar button use: the last one chosen.
    var highlightColor: HighlightColor {
        get {
            access(keyPath: \.highlightColor)
            return UserDefaults.standard.string(forKey: "highlightColor").flatMap(HighlightColor.init) ?? .important
        }
        set {
            // `@Observable` only watches stored values, so report this one.
            withMutation(keyPath: \.highlightColor) {
                UserDefaults.standard.set(newValue.rawValue, forKey: "highlightColor")
            }
        }
    }

    /// Highlights the selected text, or removes the highlight it touches. With
    /// a color, a highlight in another color changes to it instead.
    func toggleHighlight(in color: HighlightColor? = nil) {
        if let color { highlightColor = color }
        guard let document, let selection = pdfView.currentSelection else { return }
        guard !document.isEncrypted, document.allowsCommenting else {
            errorMessage = "This PDF is protected, so highlights can't be saved in it."
            return
        }
        guard let change = Highlighter.change(for: selection, color: highlightColor, recolors: color != nil) else { return }
        apply(change)
        pdfView.clearSelection()
        // The toolbar button may have been clicked from the search field. With
        // the PDF focused, Cmd+Z undoes the highlight.
        focusPDF()
    }

    private func apply(_ change: Highlighter.Change) {
        change.apply()
        change.pages.forEach { pdfView.annotationsChanged(on: $0) }
        highlightChanges += 1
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
        guard let document, let page = change.pages.first, !pdfView.visiblePages.contains(page) else { return }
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
            memory.didReplaceFile(at: url)
            saveCount += 1
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: Zoom

    func zoomIn() { pdfView.zoomIn(nil) }
    func zoomOut() { pdfView.zoomOut(nil) }
    func zoomToFit() { pdfView.autoScales = true }

    /// While an explanation is beside the slide, all of the slide stays visible.
    func keepSlideVisible() { (pdfView as? ReaderPDFView)?.keepSlideVisible() }
    func stopKeepingSlideVisible() { (pdfView as? ReaderPDFView)?.stopKeepingSlideVisible() }

    // MARK: Search

    func search() {
        guard searchText != searchedText else { return }
        // Typing a word searches several times, but Back should skip all that.
        if searchedText.isEmpty { rememberPlace() }
        clearMatches()
        searchedText = searchText
        guard let document, !searchText.isEmpty else { return }

        matches = document.findString(searchText, withOptions: [.caseInsensitive, .diacriticInsensitive])
        for match in matches { match.color = Self.matchColor }
        pdfView.highlightedSelections = matches

        // Start from the page being read rather than jumping to the beginning.
        matchIndex = matches.firstIndex { match in
            match.pages.first.map { document.index(for: $0) >= pageIndex } ?? false
        } ?? 0
        showMatch()
    }

    /// Colors a phrase on the current slide, or its words if the phrase isn't
    /// there. Used after searching all lectures.
    func mark(_ query: String) {
        guard let document, let page = document.page(at: pageIndex) else { return }
        clearMatches()
        func find(_ text: String) -> [PDFSelection] {
            document.findString(text, withOptions: [.caseInsensitive, .diacriticInsensitive]).filter { $0.pages.contains(page) }
        }
        var found = find(query)
        if found.isEmpty { found = query.split(separator: " ").flatMap { find(String($0)) } }
        for match in found { match.color = Self.matchColor }
        pdfView.highlightedSelections = found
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
        jump(to: page)
        updatePageIndex()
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
