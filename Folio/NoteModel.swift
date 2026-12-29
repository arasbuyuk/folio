import AppKit

/// The optional Markdown note for the open PDF: "Lecture 03.md" next to
/// "Lecture 03.pdf". No file is made until the person starts a note.
@Observable
final class NoteModel {
    /// Where the note is, or would be. Nil when no PDF is open.
    private(set) var url: URL?
    private(set) var exists = false
    /// What the editor shows. Changing it saves shortly afterwards.
    var text = "" {
        didSet { if text != oldValue && text != savedText { saveSoon() } }
    }
    /// True when another app changed the file while there were unsaved edits.
    var hasConflict = false
    var errorMessage: String?

    /// Text the editor should insert at the cursor, such as a slide link.
    var pendingInsertion: String?

    /// The file's contents when Folio last read or wrote it.
    private var savedText = ""
    private var saveTask: Task<Void, Never>?

    /// Switches to the note belonging to another PDF, saving the current one.
    func show(for pdf: URL?) {
        finish()
        url = pdf?.deletingPathExtension().appendingPathExtension("md")
        hasConflict = false
        pendingInsertion = nil
        readFile()
    }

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

    /// Puts a link to the slide being read at the cursor.
    func insertLink(to reader: ReaderModel) {
        guard exists, let pdf = reader.document?.documentURL else { return }
        pendingInsertion = SlideLink.markdown(pdf: pdf, slideNumber: reader.pageIndex + 1)
    }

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
