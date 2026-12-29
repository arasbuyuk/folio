import AppKit
import PDFKit
import Testing

struct SearchTests {
    @Test func findsSlidesAndNotesInTheWholeFolder() async throws {
        let folder = try TestFolder()
        try FileManager.default.createDirectory(at: folder.url.appending(path: "Week 2"), withIntermediateDirectories: true)
        folder.makePDF("Lecture 10.pdf") { $0 == 4 ? "Quick sort and pivots" : "Other" }
        let second = folder.makePDF("Week 2/Lecture 2.pdf") { $0 == 2 ? "Merge SORT" : "Other" }
        try Data("# Lecture 2\n\nRemember: sort is stable".utf8).write(to: folder.url.appending(path: "Week 2/Lecture 2.md"))

        let storage = folder.url.appending(path: "cache/index.json")
        let index = LibraryIndex(storage: storage)
        index.update(root: folder.url)
        await index.waitUntilUpdated()
        index.query = "sort"
        await index.search()
        #expect(index.groups.map(\.file.name) == ["Lecture 2", "Lecture 2", "Lecture 10"])
        #expect(Set(index.groups.flatMap(\.results).map(\.slideNumber)) == [2, nil, 4])

        index.query = "pivots quick"
        await index.search()
        #expect(index.groups.flatMap(\.results).map(\.line) == ["Quick sort and pivots"])

        // Changes and deletions are picked up, also by a new launch.
        folder.makePDF("Lecture 10.pdf") { _ in "Heaps" }
        try FileManager.default.removeItem(at: second)
        let later = LibraryIndex(storage: storage)
        later.update(root: folder.url)
        await later.waitUntilUpdated()
        later.query = "sort"
        await later.search()
        #expect(later.groups.flatMap(\.results).map(\.line) == ["Remember: sort is stable"])
    }

    @Test func readsSlidesThatArePictures() async throws {
        let folder = try TestFolder()
        let source = try #require(PDFDocument(url: folder.makePDF("Source.pdf", slides: 1) { _ in "Photosynthesis" }))
        let picture = try #require(source.page(at: 0)).thumbnail(of: CGSize(width: 1600, height: 900), for: .cropBox)
        let scan = PDFDocument()
        scan.insert(try #require(PDFPage(image: picture)), at: 0)
        let url = folder.url.appending(path: "Scan.pdf")
        #expect(scan.write(to: url))
        try FileManager.default.removeItem(at: folder.url.appending(path: "Source.pdf"))

        let index = LibraryIndex(storage: folder.url.appending(path: "cache/index.json"))
        index.update(root: folder.url)
        await index.waitUntilUpdated()
        index.query = "photosynthesis"
        await index.search()
        #expect(index.groups.first?.results.first?.slideNumber == 1)
        #expect(index.files.values.allSatisfy { $0.unreadPages.isEmpty })
    }

    @Test(arguments: [("ISI", "ısı transferi"), ("ozet", "Özet"), ("çağrı", "CAGRI")])
    func ignoresCapitalsAndAccents(query: String, text: String) {
        let file = IndexedFile(path: "/a.pdf", date: .now, pages: [text])
        #expect(TextSearch.search(query, in: [file]).count == 1)
    }
}
