import PDFKit
import Testing

struct HighlighterTests {
    @Test func savesAndRemovesAHighlight() throws {
        let folder = try TestFolder()
        let url = folder.makePDF("Lecture 03.pdf")

        let document = try #require(PDFDocument(url: url))
        let selection = try #require(document.findString("Topic number 2").first)
        let adding = try #require(Highlighter.change(for: selection))
        #expect(adding.isAdding)
        adding.apply()
        try Highlighter.save(document, to: url, lastKnownDate: Highlighter.modificationDate(of: url))

        let saved = try #require(PDFDocument(url: url))
        #expect(saved.pageCount == 5)
        #expect(saved.page(at: 1)?.annotations.filter { $0.type == "Highlight" }.count == 1)

        // Highlighting the same text again removes the highlight.
        let again = try #require(saved.findString("Topic number 2").first)
        let removing = try #require(Highlighter.change(for: again))
        #expect(!removing.isAdding)
        removing.apply()
        #expect(saved.page(at: 1)?.annotations.isEmpty == true)
        removing.opposite.apply()
        #expect(saved.page(at: 1)?.annotations.count == 1)
    }

    @Test func refusesWhenAnotherAppChangedTheFile() throws {
        let folder = try TestFolder()
        let url = folder.makePDF("Lecture 03.pdf")
        let document = try #require(PDFDocument(url: url))
        let openedDate = Highlighter.modificationDate(of: url)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: 60)], ofItemAtPath: url.path)
        let before = try Data(contentsOf: url)

        #expect(throws: Highlighter.SaveError.self) {
            try Highlighter.save(document, to: url, lastKnownDate: openedDate)
        }
        #expect(try Data(contentsOf: url) == before)
    }
}
