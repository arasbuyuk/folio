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
    /// Where the section is in the note, counted in lines.
    let lines: Range<Int>

    private static let headingStart = "## Explanation of ["

    /// The section for a new explanation, made from an answer copied from Claude.
    static func markdown(_ answer: String, slideNumber: Int, pdf: URL, pdfs: [URL], noteFolder: URL) -> String {
        let link = SlideLink.markdown(pdf: pdf, slideNumber: slideNumber, noteFolder: noteFolder)
        let text = ClaudeAnswer.prepared(answer, current: pdf, pdfs: pdfs, noteFolder: noteFolder)
        return "## Explanation of \(link)\n\n\(tidied(text))\n"
    }

    /// Splits an answer about several slides at headings such as
    /// "### Slide 21: Utility". Without such a heading, all of it belongs to
    /// `currentSlide`.
    static func parts(of answer: String, currentSlide: Int, slideCount: Int) -> [(slideNumber: Int, text: String)] {
        var parts: [(slideNumber: Int, lines: [String])] = []
        // What comes before the first heading stays with the first slide.
        var introduction: [String] = []
        forEachLine(in: ClaudeAnswer.withoutCodeFence(answer)) { line, isCode in
            if !isCode, let number = slideNumber(inHeading: line), (1...max(slideCount, 1)).contains(number) {
                parts.append((number, introduction + [line]))
                introduction = []
            } else if !isCode, let last = parts.last,
                      line.wholeMatch(of: /(?:#{1,6} +)?\**For the exam\**:?\**\s*/.ignoresCase()) != nil {
                // The end of the answer is about all its slides. It is shown at
                // the last one, but as a part of its own.
                parts.append((last.slideNumber, [line]))
            } else if parts.isEmpty {
                introduction.append(line)
            } else {
                parts[parts.count - 1].lines.append(line)
            }
        }
        if parts.isEmpty { return [(currentSlide, answer)] }
        return parts.map { part in
            // Claude often draws a line between two slides.
            var lines = part.lines
            while let last = lines.last?.trimmingCharacters(in: .whitespaces), last.isEmpty || last == "---" { lines.removeLast() }
            return (part.slideNumber, lines.joined(separator: "\n"))
        }
    }

    /// 21 for "### Slide 21: Utility". Copied by hand, the heading may have lost
    /// its "###", so then the number has to be followed by a colon, a dash or
    /// nothing: "Slide 21 shows…" is a sentence.
    private static func slideNumber(inHeading line: String) -> Int? {
        let line = line.trimmingCharacters(in: .whitespaces)
        let match = line.firstMatch(of: /^#{1,6} +\**slides? +(\d{1,4})\b/.ignoresCase())
            ?? line.firstMatch(of: /^\**slides? +(\d{1,4})(?: *[-–] *\d{1,4})?\**(?: *:| +[-–—] |$)/.ignoresCase())
        return match.flatMap { Int($0.output.1) }
    }

    /// Text that is safe inside a section: no heading may end it early, and an
    /// unfinished ``` block must not swallow the rest of the note.
    static func tidied(_ text: String) -> String {
        let text = withSmallerHeadings(text.trimmingCharacters(in: .whitespacesAndNewlines))
        var isCodeOpen = false
        for line in text.components(separatedBy: "\n") where isFence(line) { isCodeOpen.toggle() }
        return isCodeOpen ? text + "\n```" : text
    }

    static func all(in note: String) -> [Explanation] {
        var result: [Explanation] = []
        var number: Int?
        var section: [String] = []
        var lineNumber = 0

        func finish() {
            if let number {
                let text = section.dropFirst().joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                result.append(Explanation(slideNumber: number, text: text, lines: lineNumber - section.count..<lineNumber))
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
            lineNumber += 1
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
            body(line, isCode || isFence(line))
            if isFence(line) { isCode.toggle() }
        }
    }

    private static func isFence(_ line: String) -> Bool {
        line.trimmingCharacters(in: .whitespaces).hasPrefix("```")
    }
}
