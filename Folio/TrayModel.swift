import PDFKit
import SwiftUI

/// The slides collected for copying, in the order you want them. The list is
/// saved, so it is still there the next time Folio starts.
@Observable
final class TrayModel {
    private(set) var slides: [Slide] = [] {
        didSet { if slides != oldValue { save() } }
    }
    /// True for a moment after copying, so the button can confirm it.
    private(set) var justCopied = false
    var errorMessage: String?
    /// Runs before copying, so that the newest highlights are in the files.
    @ObservationIgnored var beforeCopy: () -> Void = {}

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
    func add(_ newSlides: [Slide], from document: PDFDocument) {
        if let url = document.documentURL, documents[url.path] == nil {
            documents[url.path] = (Highlighter.modificationDate(of: url), document)
        }
        for slide in newSlides where !contains(slide.id) { slides.append(slide) }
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
        let image = page(of: slide)?.thumbnail(of: CGSize(width: 400, height: 400), for: .cropBox)
        thumbnails[slide.id] = image
        return image
    }

    // MARK: Copying

    func copyAll() {
        guard !slides.isEmpty else { return }
        beforeCopy()
        refresh()
        do {
            try SlideExporter.copyImages(of: slides.map { ($0, page(of: $0)) })
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        justCopied = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            justCopied = false
        }
    }
}
