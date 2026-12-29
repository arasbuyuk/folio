import Foundation

/// Renames a PDF or folder on disk, together with the note of the PDF, and
/// points the links in all notes to the new name.
///
/// The value describes what was renamed, so that everything that remembers a
/// path can ask for the new one.
struct Rename {
    let old: URL
    let new: URL
    let isFolder: Bool
    /// Cards whose question holds a link that changed. A card is found by its
    /// question, so its schedule has to move along.
    private(set) var cardIDs: [Card.ID: Card.ID] = [:]
    /// Notes whose links could not be updated.
    private(set) var failedNotes: [String] = []

    /// One folder can have several paths, such as /tmp and /private/tmp, or
    /// through a symbolic link. These are the old and new path in each of them.
    private let spellings: [(old: String, new: String)]

    private init(old: URL, new: URL, isFolder: Bool) {
        self.old = old
        self.new = new
        self.isFolder = isFolder
        let parent = old.deletingLastPathComponent()
        spellings = [parent, parent.standardizedFileURL, parent.resolvingSymlinksInPath(), Self.realURL(of: parent.resolvingSymlinksInPath())].map {
            ($0.appending(path: old.lastPathComponent).path, $0.appending(path: new.lastPathComponent).path)
        }
    }

    private static func realURL(of folder: URL) -> URL {
        (try? folder.resourceValues(forKeys: [.canonicalPathKey]).canonicalPath).map { URL(filePath: $0) } ?? folder
    }

    struct Problem: LocalizedError {
        let errorDescription: String?
        init(_ text: String) { errorDescription = text }
    }

    /// Where a file is after the rename. Other paths stay as they are.
    func path(_ path: String) -> String {
        for (old, new) in spellings {
            if path == old { return new }
            if isFolder, path.hasPrefix(old + "/") { return new + path.dropFirst(old.count) }
            if !isFolder, path == Self.notePath(old) { return Self.notePath(new) }
        }
        return path
    }

    private static func notePath(_ pdf: String) -> String { NoteModel.noteURL(for: URL(filePath: pdf)).path }

    func url(_ url: URL) -> URL { URL(filePath: path(url.path)) }

    /// Does the rename. `name` is what the person typed, without ".pdf".
    /// Returns nil if that is the name it has already.
    static func perform(_ item: FolderItem, to name: String, notes: [URL]) throws -> Rename? {
        let old = item.url
        var name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !item.isFolder {
            let ending = "." + old.pathExtension
            if name.lowercased().hasSuffix(ending.lowercased()) { name.removeLast(ending.count) }
            guard !name.isEmpty else { throw Problem("Type a name.") }
            name += ending
        }
        guard !name.isEmpty else { throw Problem("Type a name.") }
        guard !name.contains(where: { "/:".contains($0) }) else { throw Problem("A name can’t contain “/” or “:”.") }
        guard !name.hasPrefix(".") else { throw Problem("A name can’t start with a dot, because macOS hides such files.") }
        guard name != old.lastPathComponent else { return nil }

        let new = old.deletingLastPathComponent().appending(path: name, directoryHint: item.isFolder ? .isDirectory : .notDirectory)
        var rename = Rename(old: old, new: new, isFolder: item.isFolder)
        // Work out the new text of the notes first, while every link still
        // leads to its file.
        let changes = rename.changedNotes(among: notes)
        try rename.moveFiles()
        for (note, text) in changes {
            do {
                try Data(text.utf8).write(to: note, options: .atomic)
            } catch {
                rename.failedNotes.append(note.lastPathComponent)
            }
        }
        return rename
    }

    /// Never replaces another file: `moveItem` fails if the name is taken.
    private func moveFiles() throws {
        let files = FileManager.default
        try files.moveItem(at: old, to: new)
        let note = NoteModel.noteURL(for: old)
        guard !isFolder, files.fileExists(atPath: note.path) else { return }
        do {
            try files.moveItem(at: note, to: NoteModel.noteURL(for: new))
        } catch {
            // The PDF and its note belong together, so rename both or neither.
            try files.moveItem(at: new, to: old)
            throw error
        }
    }

    private mutating func changedNotes(among notes: [URL]) -> [(URL, String)] {
        var result: [(URL, String)] = []
        for path in Set(notes.map(\.standardizedFileURL.path)).sorted() {
            let note = URL(filePath: path)
            guard FileManager.default.fileExists(atPath: path) else { continue }
            guard let text = try? String(contentsOf: note, encoding: .utf8) else {
                failedNotes.append(note.lastPathComponent)
                continue
            }
            let newNote = url(note)
            let newText = SlideLink.replacingLinks(in: text, noteFolder: note.deletingLastPathComponent(),
                                                   newNoteFolder: newNote.deletingLastPathComponent(), newLocation: url)
            guard newText != text else { continue }
            result.append((newNote, newText))
            for (before, after) in zip(Card.cards(in: text, note: note), Card.cards(in: newText, note: newNote)) where before.id != after.id {
                cardIDs[before.id] = after.id
            }
        }
        return result
    }
}
