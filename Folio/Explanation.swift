import Foundation

/// Claude's explanation of one slide. It is a section of the PDF's note:
///
///     ## Explanation of [slide 14](Lecture%2003.pdf#page=14)
///
///     A stable sort keeps equal items in order…
///
/// The section ends at the next heading of the same size, so Folio shows
/// whatever you change in the note.
struct Explanation: Equatable {
    let slideNumber: Int
    let text: String
    /// The whole section as it stands in the note, for removing it.
    let section: String

    private static let headingStart = "## Explanation of ["

    /// The section for a new explanation, made from an answer copied from Claude.
    static func markdown(_ answer: String, slideNumber: Int, pdf: URL, pdfs: [URL], noteFolder: URL) -> String {
        let link = SlideLink.markdown(pdf: pdf, slideNumber: slideNumber, noteFolder: noteFolder)
        let text = ClaudeAnswer.prepared(answer, pdfs: pdfs, noteFolder: noteFolder)
        return "## Explanation of \(link)\n\n\(withSmallerHeadings(text))\n"
    }

    static func all(in note: String) -> [Explanation] {
        var result: [Explanation] = []
        var number: Int?
        var section: [String] = []

        func finish() {
            if let number {
                let text = section.dropFirst().joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                result.append(Explanation(slideNumber: number, text: text, section: section.joined(separator: "\n")))
            }
            number = nil
            section = []
        }

        forEachLine(in: note) { line, isCode in
            if !isCode, let level = headingLevel(of: line), level <= 2 {
                finish()
                // Only the number counts, so it also works after a rename.
                if line.hasPrefix(headingStart), let address = SlideLink.links(in: line).first?.address,
                   let page = address.components(separatedBy: "#page=").last {
                    number = Int(page)
                }
            }
            if number != nil { section.append(line) }
        }
        finish()
        return result
    }

    /// Makes the answer's headings small enough to stay inside the section.
    private static func withSmallerHeadings(_ text: String) -> String {
        var biggest = 6
        forEachLine(in: text) { line, isCode in
            if !isCode, let level = headingLevel(of: line) { biggest = min(biggest, level) }
        }
        let extra = max(0, 3 - biggest)
        var lines: [String] = []
        forEachLine(in: text) { line, isCode in
            let level = isCode ? nil : headingLevel(of: line)
            lines.append(level.map { String(repeating: "#", count: min(6, $0 + extra)) + line.dropFirst($0) } ?? line)
        }
        return lines.joined(separator: "\n")
    }

    /// 2 for "## Text", nil for a line that isn't a heading.
    static func headingLevel(of line: String) -> Int? {
        let level = line.prefix { $0 == "#" }.count
        return (1...6).contains(level) && line.dropFirst(level).hasPrefix(" ") ? level : nil
    }

    /// Goes through the lines, and tells which are in a ``` block: a line of
    /// code such as "# comment" isn't a heading.
    private static func forEachLine(in text: String, _ body: (String, Bool) -> Void) {
        var isCode = false
        for line in text.components(separatedBy: "\n") {
            let isFence = line.trimmingCharacters(in: .whitespaces).hasPrefix("```")
            body(line, isCode || isFence)
            if isFence { isCode.toggle() }
        }
    }
}
