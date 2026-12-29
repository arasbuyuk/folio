import Foundation

/// A Markdown link from a note to a slide, such as
/// `[slide 14](Lecture%2003.pdf#page=14)`.
///
/// "#page=14" is the usual way to name a page in a PDF link, so these links
/// also make sense in browsers and other Markdown apps.
enum SlideLink {
    static func markdown(pdf: URL, slideNumber: Int) -> String {
        // Parentheses would end the Markdown link early, so encode them too.
        let allowed = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "()"))
        let name = pdf.lastPathComponent.addingPercentEncoding(withAllowedCharacters: allowed) ?? pdf.lastPathComponent
        return "[slide \(slideNumber)](\(name)#page=\(slideNumber))"
    }

    /// Every Markdown link in `text`: where it is, and the address it holds.
    static func links(in text: String) -> [(range: NSRange, address: String)] {
        text.matches(of: /\[[^\]\n]*\]\(([^)\s]+)\)/).map { match in
            (NSRange(match.range, in: text), String(match.output.1))
        }
    }

    /// The PDF and slide number an address points to. PDF names are relative
    /// to the folder the note is in. Nil if it isn't a link to a PDF.
    static func target(of address: String, noteFolder: URL) -> (pdf: URL, slideNumber: Int?)? {
        let parts = address.split(separator: "#", maxSplits: 1)
        guard let encodedPath = parts.first, !encodedPath.contains("://"),
              let path = String(encodedPath).removingPercentEncoding,
              path.lowercased().hasSuffix(".pdf")
        else { return nil }
        let pdf = URL(filePath: path, relativeTo: noteFolder).absoluteURL
        let fragment = parts.count > 1 ? parts[1] : ""
        let number = fragment.hasPrefix("page=") ? Int(fragment.dropFirst("page=".count)) : nil
        return (pdf, number)
    }
}
