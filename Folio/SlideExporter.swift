import AppKit
import PDFKit
import UniformTypeIdentifiers

/// Turns tray slides into PNG files and puts them on the clipboard.
enum SlideExporter {
    enum ExportError: LocalizedError {
        case cannotRender(slideNumber: Int)
        case clipboard

        var errorDescription: String? {
            switch self {
            case .cannotRender(let number):
                "Slide \(number) could not be turned into an image."
            case .clipboard:
                "The images could not be put on the clipboard."
            }
        }
    }

    private static let longSide: CGFloat = 2000
    private static let maxAge: TimeInterval = 24 * 60 * 60
    private static var exportsFolder: URL {
        FileManager.default.temporaryDirectory.appending(path: "Folio Exports", directoryHint: .isDirectory)
    }

    /// Writes one PNG per slide, then copies the file URLs, as Finder does when
    /// you copy several files. The files stay on disk: pasting reads them later.
    static func copy(_ slides: [Slide]) throws {
        // A new folder each time, so an earlier copy is never overwritten.
        let folder = exportsFolder.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        var files: [URL] = []
        for (index, slide) in slides.enumerated() {
            let file = folder.appending(path: fileName(for: slide, position: index + 1))
            // Frees each large image right away instead of after the whole loop.
            try autoreleasepool { try writePNG(of: slide, to: file) }
            files.append(file)
        }

        NSPasteboard.general.clearContents()
        guard NSPasteboard.general.writeObjects(files as [NSURL]) else { throw ExportError.clipboard }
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

    /// For example "01 - Lecture 03 - slide 14.png".
    static func fileName(for slide: Slide, position: Int) -> String {
        // "/" and ":" are not allowed in file names. The length is limited
        // because macOS allows at most 255 bytes.
        let name = slide.lectureName
            .replacing("/", with: "-")
            .replacing(":", with: "-")
            .prefix(60)
        return "\(String(format: "%02d", position)) - \(name) - slide \(slide.number).png"
    }

    /// Draws the page from the PDF itself, so text is sharp at any zoom level.
    private static func writePNG(of slide: Slide, to file: URL) throws {
        guard let page = slide.document.page(at: slide.pageIndex) else { throw ExportError.cannotRender(slideNumber: slide.number) }

        var size = page.bounds(for: .cropBox).size
        if page.rotation % 180 != 0 { size = CGSize(width: size.height, height: size.width) }
        let scale = longSide / max(size.width, size.height)

        guard let context = CGContext(
            data: nil,
            width: Int((size.width * scale).rounded()),
            height: Int((size.height * scale).rounded()),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { throw ExportError.cannotRender(slideNumber: slide.number) }

        // PDF pages have no background of their own, so paint white first.
        context.setFillColor(.white)
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
        context.interpolationQuality = .high
        context.scaleBy(x: scale, y: scale)
        page.draw(with: .cropBox, to: context)

        guard let image = context.makeImage(),
              let destination = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { throw ExportError.cannotRender(slideNumber: slide.number) }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw ExportError.cannotRender(slideNumber: slide.number) }
    }
}
