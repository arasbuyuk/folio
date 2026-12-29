import PDFKit
import SwiftUI

/// The slides collected for copying, in the order you want them. The list is
/// saved, so it is still there the next time Folio starts.
@Observable
final class TrayModel {
    private(set) var slides: [Slide] = [] {
        didSet { if slides != oldValue { save() } }
    }
    enum Copy { case slides, slidesAndPrompt }
    /// Set for a moment after copying, so the button can confirm it.
    private(set) var justCopied: Copy?
    var errorMessage: String?
    /// Runs before reading the PDFs, so that the newest highlights are in them.
    @ObservationIgnored var saveHighlights: () -> Void = {}

    private let memory: FileMemory
    private let defaults: UserDefaults
    private static let key = "tray"

    /// PDFs the tray has read, with the file's date at that time.
    @ObservationIgnored private var documents: [String: (date: Date?, document: PDFDocument)] = [:]
    /// Drawn when first shown. Not observed, because it is filled while
    /// SwiftUI draws; `version` tells the views when to ask again.
    @ObservationIgnored private var thumbnails: [Slide.ID: NSImage] = [:]
    private var version = 0

    init(memory: FileMemory, defaults: UserDefaults = .standard) {
        self.memory = memory
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key) {
            slides = (try? JSONDecoder().decode([Slide].self, from: data)) ?? []
        }
        refresh()
    }

    // MARK: The list

    /// Adds slides that aren't in the tray yet. Passing the open document keeps
    /// it readable even if it needed a password.
    func add(_ newSlides: [Slide], from document: PDFDocument? = nil) {
        if let document, let url = document.documentURL, documents[url.path] == nil {
            documents[url.path] = (Highlighter.modificationDate(of: url), document)
        }
        for slide in newSlides where !contains(slide.id) { slides.append(slide) }
    }

    /// Adds every slide marked unclear in the open lecture.
    func addUnclear(in document: PDFDocument) {
        guard let url = document.documentURL else { return }
        let slides = Highlighter.pageIndexes(marked: .unclear, in: document).map { Slide(path: url.path, pageIndex: $0) }
        addUnclear(slides, place: url.deletingPathExtension().lastPathComponent, from: document)
    }

    /// Adds every slide marked unclear in any lecture in the folder.
    func addUnclear(inFolder folder: URL) async {
        saveHighlights()
        addUnclear(await Highlighter.unclearSlides(in: folder), place: folder.lastPathComponent)
    }

    private func addUnclear(_ unclear: [Slide], place: String, from document: PDFDocument? = nil) {
        if unclear.isEmpty {
            errorMessage = "No slide in “\(place)” is marked as unclear. Select text on a slide and press 2 to mark it."
        } else if unclear.allSatisfy({ contains($0.id) }) {
            errorMessage = "The unclear slides in “\(place)” are already in the tray."
        } else {
            add(unclear, from: document)
        }
    }

    func contains(_ id: Slide.ID) -> Bool {
        slides.contains { $0.id == id }
    }

    func remove(_ slide: Slide) {
        slides.removeAll { $0.id == slide.id }
    }

    func move(from source: IndexSet, to destination: Int) {
        slides.move(fromOffsets: source, toOffset: destination)
    }

    func clear() {
        slides = []
        documents = [:]
        thumbnails = [:]
    }

    private func save() {
        defaults.set(try? JSONEncoder().encode(slides), forKey: Self.key)
    }

    // MARK: The PDFs

    /// Notices PDFs that were renamed, or changed, for example by a highlight.
    func refresh() {
        for path in Set(slides.map(\.path)) {
            if let url = memory.locate(path), url.path != path {
                for index in slides.indices where slides[index].path == path { slides[index].path = url.path }
            }
            if let known = documents[path], known.date != Highlighter.modificationDate(of: URL(filePath: path)) {
                documents[path] = nil
                for slide in slides where slide.path == path { thumbnails[slide.id] = nil }
            }
        }
        version += 1
    }

    /// Call after Folio renames a PDF or a folder with PDFs in it.
    func didRename(_ rename: Rename) {
        for path in Set(slides.map(\.path)) where rename.path(path) != path { documents[path] = nil }
        slides = slides.map { slide in
            var slide = slide
            slide.path = rename.path(slide.path)
            return slide
        }
        version += 1
    }

    /// The slide's page, or nil if the PDF is missing or can't be read.
    func page(of slide: Slide) -> PDFPage? {
        if documents[slide.path] == nil, let document = PDFDocument(url: slide.url) {
            documents[slide.path] = (Highlighter.modificationDate(of: slide.url), document)
        }
        guard let document = documents[slide.path]?.document, !document.isLocked else { return nil }
        return document.page(at: slide.pageIndex)
    }

    func thumbnail(of slide: Slide) -> NSImage? {
        _ = version
        if let known = thumbnails[slide.id] { return known }
        let image = page(of: slide)
            .flatMap { SlideExporter.image(of: $0, area: slide.area, longSide: 400) }
            .map { NSImage(cgImage: $0, size: .zero) }
        thumbnails[slide.id] = image
        return image
    }

    // MARK: Copying

    /// AI apps limit how much they take: Claude 20 files per chat, Gemini 10 at
    /// once. Claude looks at the pictures in a PDF only up to 100 pages.
    var hint: String? {
        if slides.count > 100 { return "Some AI apps see only the text of a PDF with more than 100 pages." }
        if slides.count > 20 { return "Most AI apps take at most 20 files. Copy as one PDF instead." }
        if slides.count > 10 { return "Some AI apps take only 10 files at once. If yours does, copy as one PDF." }
        return nil
    }

    /// Copies the slides and a prompt, for a single paste. The prompt is a file
    /// too, so with 20 slides or more they go into one PDF.
    func copyAll(with prompt: String, to pasteboard: NSPasteboard = .general) {
        copyAll(asPDF: slides.count + 1 > 20, prompt: prompt, to: pasteboard)
    }

    func copyAll(asPDF: Bool = false, prompt: String? = nil, to pasteboard: NSPasteboard = .general) {
        guard !slides.isEmpty else { return }
        saveHighlights()
        refresh()
        do {
            let items = slides.map { ($0, page(of: $0)) }
            if asPDF {
                try SlideExporter.copyPDF(of: items, prompt: prompt, to: pasteboard)
            } else {
                try SlideExporter.copyImages(of: items, prompt: prompt, to: pasteboard)
            }
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        justCopied = prompt == nil ? .slides : .slidesAndPrompt
        Task {
            try? await Task.sleep(for: .seconds(2))
            justCopied = nil
        }
    }
}
