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

    /// Highlights being added to or removed from their pages. Undoing a change
    /// means applying its opposite.
    struct Change {
        let isAdding: Bool
        let highlights: [(page: PDFPage, annotation: PDFAnnotation)]

        var opposite: Change { Change(isAdding: !isAdding, highlights: highlights) }

        func apply() {
            for (page, annotation) in highlights {
                if isAdding { page.addAnnotation(annotation) } else { page.removeAnnotation(annotation) }
            }
        }
    }

    /// The change that highlights the selected text, or that removes the
    /// highlights it touches. Nil if there is nothing to highlight.
    static func change(for selection: PDFSelection) -> Change? {
        let touched = selection.pages.flatMap { page in
            highlights(on: page, touching: selection).map { (page: page, annotation: $0) }
        }
        if !touched.isEmpty { return Change(isAdding: false, highlights: touched) }

        let new = selection.pages.compactMap { page in
            makeHighlight(on: page, for: selection).map { (page: page, annotation: $0) }
        }
        return new.isEmpty ? nil : Change(isAdding: true, highlights: new)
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

    private static func makeHighlight(on page: PDFPage, for selection: PDFSelection) -> PDFAnnotation? {
        let boxes = lineBoxes(of: selection, on: page)
        guard let first = boxes.first else { return nil }
        let bounds = boxes.dropFirst().reduce(first) { $0.union($1) }

        let highlight = PDFAnnotation(bounds: bounds, forType: .highlight, withProperties: nil)
        highlight.color = NSColor(red: 1, green: 0.85, blue: 0.2, alpha: 1)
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
