import PDFKit

/// One slide in the tray, or part of one: which PDF, and which page of it. It holds no image,
/// so the tray can be saved, and always shows the PDF as it is now.
nonisolated struct Slide: Identifiable, Codable, Equatable {
    var path: String
    let pageIndex: Int
    /// The snipped part, measured on the page. Nil for the whole slide.
    var area: CGRect?

    /// The same page of the same file always has the same id, which is how the
    /// tray recognizes duplicates.
    var id: String { "\(path)#\(pageIndex)" + (area.map { "\($0)" } ?? "") }

    var url: URL { URL(filePath: path) }
    var number: Int { pageIndex + 1 }
    var lectureName: String { url.deletingPathExtension().lastPathComponent }
    /// How prompts ask the AI to name a slide, so that Folio can turn it into a
    /// link when you paste the answer.
    var label: String { "\(lectureName), slide \(number)" }

    /// The slide numbers in text such as "12-18, 20", in the order written.
    /// Nil if the text makes no sense or names a slide that doesn't exist.
    static func numbers(in text: String, slideCount: Int) -> [Int]? {
        var numbers: [Int] = []
        for part in text.split(separator: ",") {
            let ends = part.split(whereSeparator: { "-–—".contains($0) })
                .map { Int($0.trimmingCharacters(in: .whitespaces)) }
            guard (1...2).contains(ends.count), let first = ends[0], let last = ends[ends.count - 1],
                  first >= 1, first <= last, last <= slideCount
            else { return nil }
            numbers += first...last
        }
        return numbers.isEmpty ? nil : numbers
    }
}
