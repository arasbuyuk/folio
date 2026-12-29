import Foundation

/// A Markdown link from a note to a slide, such as
/// `[slide 14](Lecture%2003.pdf#page=14)`.
///
/// "#page=14" is the usual way to name a page in a PDF link, so these links
/// also make sense in browsers and other Markdown apps.
enum SlideLink {
    static func markdown(pdf: URL, slideNumber: Int, noteFolder: URL) -> String {
        "[slide \(slideNumber)](\(address(of: pdf, noteFolder: noteFolder))#page=\(slideNumber))"
    }

    /// The PDF's path as seen from the note's folder, such as
    /// "../Week%202/Lecture%2004.pdf", encoded for use in a link.
    static func address(of pdf: URL, noteFolder: URL) -> String {
        let target = pdf.standardizedFileURL.pathComponents
        let folder = noteFolder.standardizedFileURL.pathComponents
        let shared = zip(target, folder).prefix { $0 == $1 }.count
        let path = (Array(repeating: "..", count: folder.count - shared) + target[shared...]).joined(separator: "/")
        // Parentheses would end the Markdown link early, so encode them too.
        let allowed = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "()"))
        return path.addingPercentEncoding(withAllowedCharacters: allowed) ?? path
    }

    /// The same text with every link to one PDF pointing to another. Pass
    /// `newNoteFolder` if the note itself moved as well.
    static func replacingLinks(in text: String, to old: URL, with new: URL,
                               noteFolder: URL, newNoteFolder: URL? = nil) -> String {
        replacingLinks(in: text, noteFolder: noteFolder, newNoteFolder: newNoteFolder ?? noteFolder) { pdf in
            pdf == old.standardizedFileURL ? new : nil
        }
    }

    /// The same text with links changed to where `newLocation` says each PDF
    /// is now. Links that still lead there stay exactly as written.
    static func replacingLinks(in text: String, noteFolder: URL, newNoteFolder: URL,
                               newLocation: (URL) -> URL?) -> String {
        var result = text as NSString
        // From the end, so that earlier positions stay correct.
        for link in links(in: text).reversed() {
            guard let target = target(of: link.address, noteFolder: noteFolder),
                  let new = newLocation(target.pdf.standardizedFileURL),
                  Self.target(of: link.address, noteFolder: newNoteFolder)?.pdf.standardizedFileURL.path != new.standardizedFileURL.path
            else { continue }
            let fragment = link.address.firstIndex(of: "#").map { link.address[$0...] } ?? ""
            let position = result.range(of: "(\(link.address))", options: .backwards, range: link.range)
            result = result.replacingCharacters(in: position, with: "(\(address(of: new, noteFolder: newNoteFolder))\(fragment))") as NSString
        }
        return result as String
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
