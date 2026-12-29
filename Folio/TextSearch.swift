import Foundation

/// The text of one PDF or note, as kept in the search index.
nonisolated struct IndexedFile: Codable, Sendable {
    var path: String
    let date: Date
    /// One text per slide. A note has a single one.
    var pages: [String]
    /// Slides that are only a picture and still have to be read.
    var unreadPages: [Int] = []

    var isNote: Bool { !path.lowercased().hasSuffix(".pdf") }
    var name: String { URL(filePath: path).deletingPathExtension().lastPathComponent }
}

nonisolated struct SearchResult: Identifiable, Sendable {
    let path: String
    /// Nil for a note.
    let slideNumber: Int?
    /// The line that matched.
    let line: String

    var id: String { "\(path)#\(slideNumber ?? 0)" }
}

nonisolated struct SearchGroup: Identifiable, Sendable {
    let file: IndexedFile
    let results: [SearchResult]
    var id: String { file.path }
}

/// Finds words in indexed text. Capitals and accents don't matter.
nonisolated enum TextSearch {
    /// Slides and notes that contain every word of the query, by file.
    static func search(_ query: String, in files: [IndexedFile]) -> [SearchGroup] {
        let words = words(in: query)
        guard !words.isEmpty else { return [] }
        return files.compactMap { file in
            let results = file.pages.enumerated().compactMap { index, text -> SearchResult? in
                let simple = simplify(text)
                guard words.allSatisfy({ simple.contains($0) }) else { return nil }
                return SearchResult(path: file.path, slideNumber: file.isNote ? nil : index + 1,
                                    line: bestLine(in: text, for: words))
            }
            return results.isEmpty ? nil : SearchGroup(file: file, results: results)
        }
        .sorted { $0.file.name.localizedStandardCompare($1.file.name) == .orderedAscending }
    }

    static func words(in query: String) -> [String] {
        simplify(query).split(whereSeparator: \.isWhitespace).map(String.init)
    }

    /// Lowercase without accents. Turkish "ı" counts as "i", so "ISI" finds "ısı".
    static func simplify(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).replacing("ı", with: "i")
    }

    /// The line that holds the most of the words.
    private static func bestLine(in text: String, for words: [String]) -> String {
        var best = "", bestCount = 0
        for line in text.split(whereSeparator: \.isNewline) {
            let simple = simplify(String(line))
            let count = words.count { simple.contains($0) }
            if count > bestCount { (best, bestCount) = (String(line), count) }
        }
        return best.trimmingCharacters(in: .whitespaces)
    }
}
