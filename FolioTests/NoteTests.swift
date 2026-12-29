import Foundation
import Testing

struct NoteTests {
    private func read(_ url: URL) throws -> String { try String(contentsOf: url, encoding: .utf8) }

    @Test func noFileUntilTheNoteIsStarted() throws {
        let folder = try TestFolder()
        let note = NoteModel()
        note.show(for: folder.makePDF("Lecture 03.pdf"))
        let file = folder.url.appending(path: "Lecture 03.md")
        #expect(!note.exists)
        note.finish()
        #expect(!FileManager.default.fileExists(atPath: file.path))

        note.start()
        #expect(note.exists)
        note.text += "My words"
        note.save()
        #expect(try read(file) == "# Lecture 03\n\nMy words")
    }

    @Test func asksWhenAnotherAppChangedTheNote() throws {
        let folder = try TestFolder()
        let note = NoteModel()
        note.show(for: folder.makePDF("A.pdf"))
        note.start()
        let file = try #require(note.url)
        note.text = "Mine"
        try Data("Theirs".utf8).write(to: file)
        note.save()
        #expect(note.hasConflict)
        #expect(try read(file) == "Theirs")

        // Leaving without an answer keeps both versions.
        note.finish()
        let all = try FileManager.default.contentsOfDirectory(at: folder.url, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "md" }
        #expect(all.count == 2)
        #expect(try Set(all.map(read)) == ["Mine", "Theirs"])
    }
}
