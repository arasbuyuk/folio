import AppKit
import PDFKit
import UniformTypeIdentifiers

/// Turns tray slides into PNG files or one PDF, and puts them on the clipboard.
enum SlideExporter {
    /// A slide and its page. The page is nil if the PDF can't be read.
    typealias Item = (slide: Slide, page: PDFPage?)

    enum ExportError: LocalizedError {
        case cannotRender(Slide)
        case cannotWrite
        case clipboard

        var errorDescription: String? {
            switch self {
            case .cannotRender(let slide):
                "Slide \(slide.number) of “\(slide.lectureName)” could not be read. Check that the PDF is still there, or remove the slide from the tray."
            case .cannotWrite:
                "The file could not be written."
            case .clipboard:
                "The slides could not be put on the clipboard."
            }
        }
    }

    private static let longSide: CGFloat = 2000
    private static let maxAge: TimeInterval = 24 * 60 * 60
    private static var exportsFolder: URL {
        FileManager.default.temporaryDirectory.appending(path: "Folio Exports", directoryHint: .isDirectory)
    }

    /// Writes one PNG per slide, each with a line that names it, then copies the file URLs, as Finder does when
    /// you copy several files. The files stay on disk: pasting reads them later.
    static func copyImages(of items: [Item], prompt: String? = nil, to pasteboard: NSPasteboard = .general) throws {
        let folder = try makeFolder()
        var files: [URL] = []
        for (index, (slide, page)) in items.enumerated() {
            guard let page else { throw ExportError.cannotRender(slide) }
            let file = folder.appending(path: fileName(for: slide, position: index + 1))
            // Frees each large image right away instead of after the whole loop.
            try autoreleasepool {
                guard writePNG(of: LabeledSlide(slide: slide, page: page), to: file) else { throw ExportError.cannotRender(slide) }
            }
            files.append(file)
        }
        if let prompt { files.append(try write(prompt, in: folder)) }
        try put(files, on: pasteboard)
    }

    /// Writes all slides into one PDF, each with a line that names it, and
    /// copies that file.
    static func copyPDF(of items: [Item], prompt: String? = nil, to pasteboard: NSPasteboard = .general) throws {
        let folder = try makeFolder()
        let file = folder.appending(path: pdfName(for: items.map(\.slide)))
        guard let context = CGContext(file as CFURL, mediaBox: nil, nil) else { throw ExportError.cannotWrite }
        for (slide, page) in items {
            guard let page else { throw ExportError.cannotRender(slide) }
            let picture = LabeledSlide(slide: slide, page: page)
            var box = CGRect(origin: .zero, size: picture.size)
            context.beginPage(mediaBox: &box)
            picture.draw(in: context)
            context.endPage()
        }
        context.closePDF()
        try put([file] + (prompt.map { [try write($0, in: folder)] } ?? []), on: pasteboard)
    }

    /// Called at launch. Recent files stay, because they may still be on the
    /// clipboard waiting to be pasted.
    static func removeOldExports() {
        let manager = FileManager.default
        let folders = (try? manager.contentsOfDirectory(at: exportsFolder, includingPropertiesForKeys: [.creationDateKey])) ?? []
        for folder in folders {
            let created = (try? folder.resourceValues(forKeys: [.creationDateKey]))?.creationDate
            if let created, created < Date.now.addingTimeInterval(-maxAge) {
                try? manager.removeItem(at: folder)
            }
        }
    }

    /// A slide with a line under it, such as "Lecture 03, slide 14". Many slides
    /// have no number of their own, or a different one.
    private struct LabeledSlide {
        let slide: Slide
        let page: PDFPage
        let size: CGSize
        private let label: NSAttributedString
        private let labelHeight: CGFloat

        init(slide: Slide, page: PDFPage) {
            self.slide = slide
            self.page = page
            let pageSize = drawnSize(of: page, area: slide.area)
            // The label is as large as text on the slide, whatever its size.
            labelHeight = max(pageSize.width, pageSize.height) * 0.04
            label = NSAttributedString(string: slide.label, attributes: [
                .font: NSFont.systemFont(ofSize: labelHeight * 0.6), .foregroundColor: NSColor.black,
            ])
            // Widened if needed, so that the label of a small snip fits.
            size = CGSize(width: max(pageSize.width, label.size().width + labelHeight), height: pageSize.height + labelHeight)
        }

        func draw(in context: CGContext) {
            context.setFillColor(.white)
            context.fill(CGRect(origin: .zero, size: size))
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            label.draw(at: CGPoint(x: labelHeight * 0.5, y: labelHeight * 0.15))
            NSGraphicsContext.current = nil

            context.saveGState()
            context.translateBy(x: 0, y: labelHeight)
            SlideExporter.draw(page, area: slide.area, in: context)
            context.restoreGState()
        }
    }

    // MARK: Files

    /// A new folder each time, so an earlier copy is never overwritten.
    private static func makeFolder() throws -> URL {
        let folder = exportsFolder.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// The prompt travels as a file next to the slides. Ordinary text can't go
    /// along: Safari hides it from a website when files are pasted.
    private static func write(_ prompt: String, in folder: URL) throws -> URL {
        let file = folder.appending(path: "Prompt.txt")
        let introduction = "This is my message. Please do what it says with the slides I attached.\n\n"
        try Data((introduction + prompt + "\n").utf8).write(to: file)
        return file
    }

    private static func put(_ files: [URL], on pasteboard: NSPasteboard) throws {
        pasteboard.clearContents()
        guard pasteboard.writeObjects(files as [NSURL]) else { throw ExportError.clipboard }
    }

    /// For example "01 - Lecture 03 - slide 14.png".
    static func fileName(for slide: Slide, position: Int) -> String {
        let part = slide.area == nil ? "" : " part"
        return "\(String(format: "%02d", position)) - \(safe(slide.lectureName)) - slide \(slide.number)\(part).png"
    }

    /// For example "Lecture 03 - 5 slides.pdf".
    static func pdfName(for slides: [Slide]) -> String {
        let lectures = Set(slides.map(\.lectureName))
        let name = lectures.count == 1 ? safe(slides[0].lectureName) : "\(lectures.count) lectures"
        return "\(name) - \(slides.count) slide\(slides.count == 1 ? "" : "s").pdf"
    }

    /// "/" and ":" are not allowed in file names. The length is limited because
    /// macOS allows at most 255 bytes.
    private static func safe(_ name: String) -> String {
        String(name.replacing("/", with: "-").replacing(":", with: "-").prefix(60))
    }

    // MARK: Drawing

    /// The part of the page to draw, as it looks on screen: turned if the page
    /// is rotated, and measured from the bottom left of the visible page.
    private static func visibleArea(of page: PDFPage, area: CGRect?) -> CGRect {
        (area ?? page.bounds(for: .cropBox)).applying(page.transform(for: .cropBox))
    }

    private static func drawnSize(of page: PDFPage, area: CGRect?) -> CGSize {
        visibleArea(of: page, area: area).size
    }

    private static func draw(_ page: PDFPage, area: CGRect?, in context: CGContext) {
        let visible = visibleArea(of: page, area: area)
        context.clip(to: CGRect(origin: .zero, size: visible.size))
        context.translateBy(x: -visible.minX, y: -visible.minY)
        page.draw(with: .cropBox, to: context)
    }

    /// Draws a page, or part of it, from the PDF itself, so text is sharp at
    /// any zoom level.
    static func image(of page: PDFPage, area: CGRect?, longSide: CGFloat) -> CGImage? {
        image(size: drawnSize(of: page, area: area), longSide: longSide) { draw(page, area: area, in: $0) }
    }

    private static func image(size: CGSize, longSide: CGFloat, draw: (CGContext) -> Void) -> CGImage? {
        let scale = longSide / max(size.width, size.height)
        guard let context = CGContext(
            data: nil,
            width: max(1, Int((size.width * scale).rounded())),
            height: max(1, Int((size.height * scale).rounded())),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }

        // PDF pages have no background of their own, so paint white first.
        context.setFillColor(.white)
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
        context.interpolationQuality = .high
        context.scaleBy(x: scale, y: scale)
        draw(context)
        return context.makeImage()
    }

    private static func writePNG(of picture: LabeledSlide, to file: URL) -> Bool {
        guard let image = image(size: picture.size, longSide: longSide, draw: picture.draw),
              let destination = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { return false }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination)
    }
}
