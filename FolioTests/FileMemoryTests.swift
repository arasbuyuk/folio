import Foundation
import Testing

struct FileMemoryTests {
    /// Settings that belong to one test only.
    private func makeDefaults() -> UserDefaults {
        let name = "FolioTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func followsARenamedPDF() throws {
        let folder = try TestFolder()
        let defaults = makeDefaults()
        let old = folder.makePDF("Lecture 03.pdf")
        let memory = FileMemory(defaults: defaults)
        memory.didOpen(old)
        memory.setPageIndex(3, for: old)

        let new = folder.url.appending(path: "Week 3.pdf")
        try FileManager.default.moveItem(at: old, to: new)

        // A new object, as after quitting and starting Folio again.
        let later = FileMemory(defaults: defaults)
        #expect(later.locate(old.path)?.lastPathComponent == "Week 3.pdf")
        #expect(later.recent.map(\.lastPathComponent) == ["Week 3.pdf"])
        later.didOpen(later.recent[0])
        #expect(later.formerPaths(of: later.recent[0]) == [old.path])
        #expect(later.locate(old.path)?.lastPathComponent == "Week 3.pdf")
        #expect(later.pageIndex(for: later.recent[0]) == 3)
    }

    @Test func aCopyIsNotARename() throws {
        let folder = try TestFolder()
        let original = folder.makePDF("A.pdf")
        let memory = FileMemory(defaults: makeDefaults())
        memory.didOpen(original)
        let copy = folder.url.appending(path: "B.pdf")
        try FileManager.default.copyItem(at: original, to: copy)
        memory.didOpen(copy)
        #expect(memory.formerPaths(of: copy).isEmpty)
        #expect(memory.recent.count == 2)
    }

    @Test func readsPagesFromOlderVersions() throws {
        let folder = try TestFolder()
        let defaults = makeDefaults()
        let pdf = folder.makePDF("A.pdf")
        defaults.set([pdf.path: 4], forKey: "lastPages")
        let memory = FileMemory(defaults: defaults)
        #expect(memory.pageIndex(for: pdf) == 4)
        #expect(memory.recent.isEmpty)
    }
}
