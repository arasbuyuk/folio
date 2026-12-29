import PDFKit

/// Adds highlights to a PDF and saves them into the file.
/// This is the only code in Folio that writes to a PDF.
enum Highlighter {
    enum SaveError: LocalizedError {
        case changedOnDisk(String)
        case cannotWrite(String)

        var errorDescription: String? {
            switch self {
            case .changedOnDisk(let name):
                "“\(name)” was changed by another app after you opened it, so your latest highlights were not saved. Open it again, then highlight."
            case .cannotWrite(let name):
                "The highlights in “\(name)” could not be saved. The file was left as it was."
            }
        }
    }

    typealias Mark = (page: PDFPage, annotation: PDFAnnotation)

    /// Highlights being added to and removed from their pages. Changing a color
    /// is both. Undoing a change means applying its opposite.
    struct Change {
        var added: [Mark] = []
        var removed: [Mark] = []

        var opposite: Change { Change(added: removed, removed: added) }
        var pages: [PDFPage] { (added + removed).map(\.page) }

        func apply() {
            for (page, annotation) in removed { page.removeAnnotation(annotation) }
            for (page, annotation) in added { page.addAnnotation(annotation) }
        }
    }

    /// The change that highlights the selected text. If it touches highlights
    /// already, they are removed, or get the new color when `recolors` is true
    /// and they had another one. Nil if there is nothing to highlight.
    static func change(for selection: PDFSelection, color: HighlightColor = .important, recolors: Bool = false) -> Change? {
        let touched = selection.pages.flatMap { page in
            highlights(on: page, touching: selection).map { (page: page, annotation: $0) }
        }
        if !touched.isEmpty {
            let hasOtherColor = touched.contains { HighlightColor(closestTo: $0.annotation.color) != color }
            guard recolors, hasOtherColor else { return Change(removed: touched) }
            let recolored = touched.map { page, old in
                (page: page, annotation: makeHighlight(boxes: lineBoxes(of: old), color: color))
            }
            return Change(added: recolored, removed: touched)
        }

        let new = selection.pages.compactMap { page -> Mark? in
            let boxes = lineBoxes(of: selection, on: page)
            return boxes.isEmpty ? nil : (page, makeHighlight(boxes: boxes, color: color))
        }
        return new.isEmpty ? nil : Change(added: new)
    }

    /// All highlights with their text, in slide order.
    static func items(in document: PDFDocument) -> [HighlightItem] {
        (0..<document.pageCount).flatMap { index -> [HighlightItem] in
            guard let page = document.page(at: index) else { return [] }
            return page.annotations.filter { $0.type == "Highlight" }
                // From the top of the slide down. PDFs measure from the bottom.
                .sorted { $0.bounds.maxY > $1.bounds.maxY }
                .enumerated().map { position, annotation in
                    // A bit smaller, so that the lines above and below stay out.
                    let text = lineBoxes(of: annotation).compactMap {
                        page.selection(for: $0.insetBy(dx: 0, dy: $0.height / 4))?.string
                    }
                    return HighlightItem(id: "\(index)-\(position)", slideNumber: index + 1,
                                         color: HighlightColor(closestTo: annotation.color),
                                         text: text.joined(separator: " "))
                }
        }
    }

    /// The positions of the pages with a highlight in this color.
    nonisolated static func pageIndexes(marked color: HighlightColor, in document: PDFDocument) -> [Int] {
        (0..<document.pageCount).filter { index in
            document.page(at: index)?.annotations.contains {
                $0.type == "Highlight" && HighlightColor(closestTo: $0.color) == color
            } ?? false
        }
    }

    /// The slides marked unclear in every lecture in a folder, in the order of
    /// the lectures' names. Runs in the background, like `TextReader`.
    @concurrent nonisolated static func unclearSlides(in folder: URL) async -> [Slide] {
        let pdfs = await TextReader.files(in: folder).keys
            .filter { $0.pathExtension.lowercased() == "pdf" }
            .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
        return pdfs.flatMap { pdf in
            autoreleasepool {
                guard let document = PDFDocument(url: pdf), !document.isLocked else { return [Slide]() }
                return pageIndexes(marked: .unclear, in: document).map { Slide(path: pdf.path, pageIndex: $0) }
            }
        }
    }

    /// One box per line of selected text on this page.
    private static func lineBoxes(of selection: PDFSelection, on page: PDFPage) -> [CGRect] {
        selection.selectionsByLine()
            .filter { $0.pages.contains(page) }
            .map { $0.bounds(for: page) }
            .filter { $0.width > 0 && $0.height > 0 }
    }

    private static func highlights(on page: PDFPage, touching selection: PDFSelection) -> [PDFAnnotation] {
        // Slightly smaller, so that a highlight on the next line doesn't count.
        let boxes = lineBoxes(of: selection, on: page).map { $0.insetBy(dx: 1, dy: $0.height / 4) }
        return page.annotations.filter { annotation in
            annotation.type == "Highlight" && lineBoxes(of: annotation).contains { line in
                boxes.contains { $0.intersects(line) }
            }
        }
    }

    /// The boxes a highlight covers. `quadrilateralPoints` holds four corners
    /// per line, measured from the annotation's own corner.
    private static func lineBoxes(of annotation: PDFAnnotation) -> [CGRect] {
        let points = (annotation.quadrilateralPoints ?? []).map(\.pointValue)
        guard points.count >= 4 else { return [annotation.bounds] }
        return stride(from: 0, to: points.count - 3, by: 4).map { start in
            let corners = points[start..<start + 4]
            let x = corners.map(\.x), y = corners.map(\.y)
            return CGRect(x: x.min()!, y: y.min()!, width: x.max()! - x.min()!, height: y.max()! - y.min()!)
                .offsetBy(dx: annotation.bounds.minX, dy: annotation.bounds.minY)
        }
    }

    private static func makeHighlight(boxes: [CGRect], color: HighlightColor) -> PDFAnnotation {
        let bounds = boxes.reduce(CGRect.null) { $0.union($1) }

        let highlight = PDFAnnotation(bounds: bounds, forType: .highlight, withProperties: nil)
        highlight.color = color.color
        highlight.quadrilateralPoints = boxes.flatMap { box in
            let box = box.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
            return [
                CGPoint(x: box.minX, y: box.maxY), CGPoint(x: box.maxX, y: box.maxY),
                CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY),
            ].map { NSValue(point: $0) }
        }
        return highlight
    }

    static func modificationDate(of url: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }

    /// Replaces the PDF file with one that includes the highlights.
    /// `lastKnownDate` is the file's date when Folio last read or wrote it.
    static func save(_ document: PDFDocument, to url: URL, lastKnownDate: Date?) throws {
        let name = url.lastPathComponent
        guard modificationDate(of: url) == lastKnownDate else { throw SaveError.changedOnDisk(name) }

        // There is no backup, so write a new file, check it, and only then swap
        // it in. If anything fails, the original is still whole.
        let files = FileManager.default
        guard let folder = try? files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: url, create: true)
        else { throw SaveError.cannotWrite(name) }
        defer { try? files.removeItem(at: folder) }

        let newFile = folder.appending(path: name)
        guard document.write(to: newFile),
              let check = PDFDocument(url: newFile), check.pageCount == document.pageCount,
              (try? files.replaceItemAt(url, withItemAt: newFile)) != nil
        else { throw SaveError.cannotWrite(name) }
    }
}

struct HighlightItem: Identifiable {
    let id: String
    let slideNumber: Int
    let color: HighlightColor
    let text: String

    /// A list for a note, with a link to the slide on each line.
    static func markdown(_ items: [HighlightItem], pdf: URL) -> String {
        let lines = items.map { item in
            let label = item.color == .important ? "" : "**\(item.color.name):** "
            let link = SlideLink.markdown(pdf: pdf, slideNumber: item.slideNumber, noteFolder: pdf.deletingLastPathComponent())
            return "- \(label)\(item.text) (\(link))"
        }
        return "## Highlights\n\n" + lines.joined(separator: "\n") + "\n"
    }
}
