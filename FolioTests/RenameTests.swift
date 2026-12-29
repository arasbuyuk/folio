import Foundation
import Testing

struct RenameTests {
    let folder: TestFolder
    var root: URL { folder.url }

    init() throws {
        folder = try TestFolder()
        try FileManager.default.createDirectory(at: root.appending(path: "Week 1"), withIntermediateDirectories: true)
        folder.makePDF("Week 1/Lecture 03.pdf")
        folder.makePDF("Lecture 04.pdf")
    }

    private func write(_ text: String, _ name: String) throws { try Data(text.utf8).write(to: root.appending(path: name)) }
    private func read(_ name: String) throws -> String { try String(contentsOf: root.appending(path: name), encoding: .utf8) }
    private func exists(_ name: String) -> Bool { FileManager.default.fileExists(atPath: root.appending(path: name).path) }
    private func rename(_ name: String, isFolder: Bool = false, to newName: String) throws -> Rename? {
        try Rename.perform(FolderItem(url: root.appending(path: name), isFolder: isFolder), to: newName,
                           notes: FolderModel.files(in: root, extensions: ["md"]))
    }

    @Test func aPDFTakesItsNoteAndLinksAlong() throws {
        try write("## Explanation of [slide 2](Lecture%2003.pdf#page=2)\n\nWhy\n\n[four](../Lecture%2004.pdf#page=1)\n", "Week 1/Lecture 03.md")
        try write("See [slide 5](Week%201/Lecture%2003.pdf#page=5) and [web](https://a.b/Lecture%2003.pdf)", "Lecture 04.md")

        let done = try #require(try rename("Week 1/Lecture 03.pdf", to: " Sıralama (neu).pdf "))
        #expect(done.new.lastPathComponent == "Sıralama (neu).pdf" && done.failedNotes.isEmpty)
        #expect(exists("Week 1/Sıralama (neu).pdf") && !exists("Week 1/Lecture 03.pdf") && !exists("Week 1/Lecture 03.md"))
        let note = NoteModel()
        note.show(for: done.new)
        #expect(note.explanations(ofSlide: 2).count == 1)
        #expect(note.text.contains("[four](../Lecture%2004.pdf#page=1)"))
        let other = try read("Lecture 04.md")
        #expect(other.hasSuffix("[web](https://a.b/Lecture%2003.pdf)"))
        let address = try #require(SlideLink.links(in: other).first?.address)
        #expect(SlideLink.target(of: address, noteFolder: root)?.pdf.standardizedFileURL.path == done.new.path)
    }

    @Test func aFolderKeepsLinksInBothDirections() throws {
        let inside = "[a](Lecture%2003.pdf#page=1) [b](../Lecture%2004.pdf#page=2)"
        try write(inside + " [c](../Week%201/Lecture%2003.pdf#page=3)", "Week 1/Lecture 03.md")
        try write("[d](Week%201/Lecture%2003.pdf#page=4)", "Lecture 04.md")
        _ = try rename("Week 1", isFolder: true, to: "Week 1.5")
        #expect(try read("Week 1.5/Lecture 03.md") == inside + " [c](Lecture%2003.pdf#page=3)")
        #expect(try read("Lecture 04.md") == "[d](Week%201.5/Lecture%2003.pdf#page=4)")
    }

    @Test func neverReplacesAFile() throws {
        folder.makePDF("Taken.pdf", slides: 2)
        try write("Mine", "Lecture 04.md")
        try write("Another note", "Free.md")
        #expect(throws: (any Error).self) { try rename("Lecture 04.pdf", to: "Taken") }
        // The PDF's name is free, but its note's isn't, so neither changes.
        #expect(throws: (any Error).self) { try rename("Lecture 04.pdf", to: "Free") }
        for name in ["", " ", ".pdf", "a/b", "a:b", ".hidden"] {
            #expect(throws: (any Error).self) { try rename("Lecture 04.pdf", to: name) }
        }
        #expect(try rename("Lecture 04.pdf", to: "Lecture 04") == nil)
        #expect(exists("Lecture 04.pdf") && !exists("Free.pdf"))
        #expect(try read("Lecture 04.md") == "Mine" && read("Free.md") == "Another note")
        // Only the capitals change.
        #expect(try rename("Lecture 04.pdf", to: "LECTURE 04") != nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).contains("LECTURE 04.pdf"))
    }

    /// The lectures folder and an opened PDF may spell the same place differently.
    @Test func recognizesOtherPathsToTheSameFile() throws {
        let link = root.appending(path: "Link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: root.appending(path: "Week 1"))
        let real = root.resolvingSymlinksInPath().path
        for start in [root.path, real, "/private" + real] {
            #expect(FileManager.default.fileExists(atPath: start))
        }
        let done = try #require(try rename("Link/Lecture 03.pdf", to: "New"))
        for start in [root.path, real, "/private" + real] {
            let isKnown = done.path(start + "/Week 1/Lecture 03.pdf") == start + "/Week 1/New.pdf"
            #expect(isKnown, "\(start)")
        }
        #expect(done.path(link.path + "/Lecture 03.md") == link.path + "/New.md")
        #expect(done.path(root.path + "/Lecture 04.pdf") == root.path + "/Lecture 04.pdf")
    }

    @Test func everythingFollowsTheNewName() async throws {
        let pdf = root.appending(path: "Week 1/Lecture 03.pdf"), week = root.appending(path: "Week 1")
        try write("Q: What is on [slide 2](Lecture%2003.pdf#page=2)?\nA: A pivot\n", "Week 1/Lecture 03.md")
        let memory = FileMemory(defaults: folder.defaults)
        let reader = ReaderModel(memory: memory), tray = TrayModel(memory: memory, defaults: folder.defaults)
        let storage = folder.url.appending(path: "practice.json")
        let practice = PracticeModel(storage: storage)
        let index = LibraryIndex(storage: folder.url.appending(path: "index.json"))
        reader.open(root.appending(path: "Lecture 04.pdf"))
        reader.open(pdf, slideNumber: 3)
        tray.add([Slide(path: pdf.path, pageIndex: 1)])
        practice.setExamDate(.now.addingTimeInterval(86400 * 9), ofFolder: week)
        index.update(root: root)
        await index.waitUntilUpdated()
        practice.readNotes(index.files.values)
        practice.start(note: nil)
        practice.reveal()
        practice.grade(.easy)
        practice.stop()
        #expect(practice.dueCards().isEmpty)

        // First the folder, then the PDF in it.
        var item = FolderItem(url: week, isFolder: true)
        for name in ["Sorting", "Quicksort"] {
            let done = try #require(try Rename.perform(item, to: name, notes: FolderModel.files(in: root, extensions: ["md"])))
            reader.didRename(done)
            tray.didRename(done)
            practice.didRename(done)
            index.didRename(done)
            item = FolderItem(url: root.appending(path: "Sorting/Lecture 03.pdf"), isFolder: false)
        }
        await index.waitUntilUpdated()

        let new = root.appending(path: "Sorting/Quicksort.pdf")
        #expect(reader.document?.documentURL?.path == new.path && reader.pageIndex == 2 && reader.errorMessage == nil)
        #expect(tray.slides.map(\.path) == [new.path] && tray.page(of: tray.slides[0]) != nil)
        #expect(memory.recent.first?.path == new.path)
        #expect(memory.locate(pdf.path)?.lastPathComponent == "Quicksort.pdf")
        #expect(index.files.keys.contains { $0.hasSuffix("Sorting/Quicksort.md") })
        #expect(index.files.count == 3)
        reader.goBack()
        reader.goForward()
        #expect(reader.document?.documentURL?.path == new.path)

        // The schedule and exam date are read again from the file.
        let later = PracticeModel(storage: storage)
        later.readNotes(index.files.values)
        #expect(later.cards().count == 1 && later.dueCards().isEmpty)
        #expect(later.examText(ofFolder: root.appending(path: "Sorting")) != nil && later.examText(ofFolder: week) == nil)
    }
}
