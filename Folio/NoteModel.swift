import AppKit

/// The optional Markdown note for the open PDF: "Lecture 03.md" next to
/// "Lecture 03.pdf". No file is made until the person starts a note.
@Observable
final class NoteModel {
    /// Where the note is, or would be. Nil when no PDF is open.
    private(set) var url: URL?
    private(set) var exists = false
    private var pdf: URL?
    /// What the editor shows. Changing it saves shortly afterwards.
    var text = "" {
        didSet { if text != oldValue && text != savedText { saveSoon() } }
    }
    /// True when another app changed the file while there were unsaved edits.
    var hasConflict = false
    var errorMessage: String?

    /// The note this PDF had before it was renamed or moved. It is offered when
    /// there is no note under the new name.
    private(set) var earlierNote: URL?
    private var earlierPDF: URL?

    /// Text the editor should insert at the cursor, such as a slide link.
    var pendingInsertion: Insertion?
    enum Paste { case answer, explanation }
    /// What is about to be pasted from an AI chat: an answer for the end of the
    /// note, or an explanation of the current slide.
    var pasting: Paste?
    /// Text the editor should select and scroll to, after a search.
    var pendingSearch: String?
    /// Whether the keyboard should go to the found text, to edit it.
    var isEditingFoundText = false

    /// The file's contents when Folio last read or wrote it.
    private var savedText = ""
    private var saveTask: Task<Void, Never>?

    /// Switches to the note belonging to another PDF, saving the current one.
    func show(for pdf: URL?, formerPaths: [String] = []) {
        guard pdf != self.pdf else { return }
        finish()
        self.pdf = pdf
        url = pdf.map(Self.noteURL)
        hasConflict = false
        pendingInsertion = nil
        pendingSearch = nil
        isEditingFoundText = false
        readFile()
        findEarlierNote(formerPaths)
    }

    private func findEarlierNote(_ formerPaths: [String]) {
        let files = FileManager.default
        earlierPDF = formerPaths.map { URL(filePath: $0) }.first { old in
            // If another PDF has the old name now, the note is that PDF's.
            !files.fileExists(atPath: old.path) && files.fileExists(atPath: Self.noteURL(for: old).path)
        }
        earlierNote = exists ? nil : earlierPDF.map(Self.noteURL)
    }

    /// Moves the earlier note to where this PDF is now, and points its links to
    /// the PDF's new name.
    func useEarlierNote() {
        guard let earlierNote, let earlierPDF, let url, let pdf else { return }
        do {
            // This fails, and changes nothing, if a note is already there.
            try FileManager.default.moveItem(at: earlierNote, to: url)
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        self.earlierNote = nil
        readFile()
        // The note's folder may have changed too, so read its links as they
        // were in the old folder.
        text = SlideLink.replacingLinks(in: text, to: earlierPDF, with: pdf,
                                        noteFolder: earlierNote.deletingLastPathComponent(), newNoteFolder: folder)
        save()
    }

    /// Points every link to a PDF that was moved to where it is now.
    func updateLinks(to old: URL, with new: URL) {
        guard let folder else { return }
        text = SlideLink.replacingLinks(in: text, to: old, with: new, noteFolder: folder)
        save()
    }

    static func noteURL(for pdf: URL) -> URL {
        pdf.deletingPathExtension().appendingPathExtension("md")
    }

    var folder: URL? { url?.deletingLastPathComponent() }

    /// Creates the note file. Never replaces a file that is already there.
    func start() {
        guard let url else { return }
        let firstLine = "# \(url.deletingPathExtension().lastPathComponent)\n\n"
        do {
            try Data(firstLine.utf8).write(to: url, options: .withoutOverwriting)
            readFile()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    struct Insertion: Equatable {
        let text: String
        /// At the end of the note instead of at the cursor.
        var isAtEnd = false
    }

    /// Adds text at the end of the note, after an empty line. It goes through
    /// the editor, so Cmd+Z takes it out again.
    func append(_ newText: String) {
        guard exists else { return }
        pendingInsertion = Insertion(text: gapAtEnd + newText, isAtEnd: true)
    }

    private var gapAtEnd: String {
        text.isEmpty || text.hasSuffix("\n\n") ? "" : text.hasSuffix("\n") ? "\n" : "\n\n"
    }

    // MARK: Explanations

    func explanations(ofSlide number: Int) -> [Explanation] {
        exists ? Explanation.all(in: text).filter { $0.slideNumber == number } : []
    }

    /// Adds an explanation at the end. It doesn't go through the editor, which
    /// may be hidden and would take the keyboard away from the slides.
    func addExplanation(_ section: String) {
        reloadIfChanged()
        // Pressing the key twice adds it once.
        guard exists, let new = Explanation.all(in: section).first,
              !explanations(ofSlide: new.slideNumber).contains(where: { $0.text == new.text }) else { return }
        text += gapAtEnd + section
        save()
    }

    func remove(_ explanation: Explanation) {
        // Find it by its place, because another one may start with the same words.
        guard explanations(ofSlide: explanation.slideNumber).contains(explanation) else { return }
        var lines = text.components(separatedBy: "\n")
        lines.removeSubrange(explanation.lines)
        text = lines.joined(separator: "\n")
        save()
    }

    /// Puts a link to the slide being read at the cursor.
    func insertLink(to reader: ReaderModel) {
        guard exists, let folder, let pdf = reader.document?.documentURL else { return }
        pendingInsertion = Insertion(
            text: SlideLink.markdown(pdf: pdf, slideNumber: reader.pageIndex + 1, noteFolder: folder))
    }

    /// False if the last changes could not be saved.
    var isSaved: Bool { !exists || text == savedText }

    func save() {
        saveTask?.cancel()
        guard let url, exists, !hasConflict, text != savedText else { return }
        // If the file is no longer what Folio last saw, ask before replacing it.
        if let onDisk = try? String(contentsOf: url, encoding: .utf8), onDisk != savedText {
            hasConflict = true
            return
        }
        write()
    }

    /// Saves before the note goes away, on switching PDFs or quitting. There is
    /// no time to ask about a conflict then, so both versions are kept.
    func finish() {
        save()
        guard hasConflict, let url else { return }
        hasConflict = false
        let name = url.deletingPathExtension().lastPathComponent
        let stamp = Date.now.formatted(.iso8601.dateSeparator(.dash).timeSeparator(.omitted))
        let copy = url.deletingLastPathComponent().appending(path: "\(name) (Folio \(stamp)).md")
        do {
            try Data(text.utf8).write(to: copy, options: .withoutOverwriting)
            errorMessage = "“\(url.lastPathComponent)” was changed in another app, so your version was saved as “\(copy.lastPathComponent)”."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Picks up changes made in another app, such as an Obsidian edit.
    func reloadIfChanged() {
        guard url != nil, !hasConflict else { return }
        if exists && text != savedText { save() } else { readFile() }
    }

    func keepMyVersion() {
        hasConflict = false
        write()
    }

    func useFileVersion() {
        hasConflict = false
        readFile()
    }

    private func write() {
        guard let url else { return }
        do {
            // "Atomic" writes a new file and swaps it in, so a crash can't
            // leave a half-written note.
            try Data(text.utf8).write(to: url, options: .atomic)
            savedText = text
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func readFile() {
        var contents: String?
        if let url, FileManager.default.fileExists(atPath: url.path) {
            do {
                contents = try String(contentsOf: url, encoding: .utf8)
            } catch {
                errorMessage = "“\(url.lastPathComponent)” could not be read as text."
            }
        }
        exists = contents != nil
        // Set first, so that `text` doesn't look like an unsaved edit.
        savedText = contents ?? ""
        text = savedText
    }

    private func saveSoon() {
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { save() }
        }
    }
}
