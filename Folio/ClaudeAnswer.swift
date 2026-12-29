import Foundation

/// Prepares an answer copied from Claude for a note.
enum ClaudeAnswer {
    /// The answer under its own heading, with "Lecture 03, slide 14" turned into
    /// a link. `pdfs` are the lectures it may name. If two have the same name,
    /// the first one counts. "Slide 14" alone means a slide of `current`.
    static func markdown(_ answer: String, current: URL? = nil, pdfs: [URL], noteFolder: URL, date: Date = .now) -> String {
        let text = prepared(answer, current: current, pdfs: pdfs, noteFolder: noteFolder)
        return "## From Claude, \(date.formatted(date: .long, time: .omitted))\n\n\(text)\n"
    }

    static func prepared(_ answer: String, current: URL?, pdfs: [URL], noteFolder: URL) -> String {
        linkingSlides(in: withoutCodeFence(answer), current: current, pdfs: pdfs, noteFolder: noteFolder)
    }

    static func linkingSlides(in text: String, current: URL? = nil, pdfs: [URL], noteFolder: URL) -> String {
        var pdfByName: [String: URL] = [:]
        for pdf in pdfs {
            let name = pdf.deletingPathExtension().lastPathComponent.lowercased()
            if pdfByName[name] == nil { pdfByName[name] = pdf }
        }
        guard !pdfByName.isEmpty || current != nil else { return text }

        // Longest first, so that "Lecture 1 extra" isn't read as "Lecture 1".
        let names = pdfByName.keys.sorted { $0.count > $1.count }.map(NSRegularExpression.escapedPattern)
        // The names of copied pictures have a dash: "Lecture 03 - slide 14".
        let named = names.isEmpty ? "" : "(?<!\\w)(?<name>\(names.joined(separator: "|")))(?:,| +[-–])? +"
        // Without a known name in front. After a comma, dash or number it may
        // belong to a lecture Folio doesn't know, such as "Lecture 12, slide 5".
        let alone = "(?<!\\w)(?<!, )(?<!\\S [–-] )(?<!\\d )"
        let pattern = "(?:\(names.isEmpty ? alone : "\(named)|\(alone)"))slides? +(?<number>\\d{1,4})(?: *[-–] *\\d{1,4})?(?!\\w)"
        guard let expression = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return text }

        let existingLinks = SlideLink.links(in: text).map(\.range)
        let source = text as NSString
        var result = source
        func pdf(of match: NSTextCheckingResult) -> URL? {
            let name = names.isEmpty ? NSRange(location: NSNotFound, length: 0) : match.range(withName: "name")
            return name.location == NSNotFound ? current : pdfByName[source.substring(with: name).lowercased()]
        }
        // From the end, so that earlier positions stay correct.
        for match in expression.matches(in: text, range: NSRange(location: 0, length: source.length)).reversed() {
            guard !existingLinks.contains(where: { NSIntersectionRange($0, match.range).length > 0 }),
                  let pdf = pdf(of: match) else { continue }
            let address = SlideLink.address(of: pdf, noteFolder: noteFolder)
            let number = source.substring(with: match.range(withName: "number"))
            let link = "[\(source.substring(with: match.range))](\(address)#page=\(number))"
            result = result.replacingCharacters(in: match.range, with: link) as NSString
        }
        return result as String
    }

    /// Claude's "copy" button on a block of text can include its ``` lines.
    private static func withoutCodeFence(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var lines = trimmed.components(separatedBy: "\n")
        guard lines.count > 2, lines[0].hasPrefix("```"), lines[lines.count - 1] == "```",
              // Two separate blocks aren't one fence around everything.
              !lines[1..<lines.count - 1].contains(where: { $0.hasPrefix("```") })
        else { return trimmed }
        lines.removeFirst()
        lines.removeLast()
        return lines.joined(separator: "\n")
    }
}
