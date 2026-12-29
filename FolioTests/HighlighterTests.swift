import PDFKit
import Testing

struct HighlighterTests {
    @Test func savesAndRemovesAHighlight() throws {
        let folder = try TestFolder()
        let url = folder.makePDF("Lecture 03.pdf")

        let document = try #require(PDFDocument(url: url))
        let selection = try #require(document.findString("Topic number 2").first)
        let adding = try #require(Highlighter.change(for: selection))
        #expect(adding.added.count == 1)
        adding.apply()
        try Highlighter.save(document, to: url, lastKnownDate: Highlighter.modificationDate(of: url))

        let saved = try #require(PDFDocument(url: url))
        #expect(saved.pageCount == 5)
        #expect(saved.page(at: 1)?.annotations.filter { $0.type == "Highlight" }.count == 1)

        // Highlighting the same text again removes the highlight.
        let again = try #require(saved.findString("Topic number 2").first)
        let removing = try #require(Highlighter.change(for: again))
        #expect(removing.added.isEmpty && removing.removed.count == 1)
        removing.apply()
        #expect(saved.page(at: 1)?.annotations.isEmpty == true)
        removing.opposite.apply()
        #expect(saved.page(at: 1)?.annotations.count == 1)
    }

    @Test func changesColorsAndListsThem() throws {
        let folder = try TestFolder()
        let url = folder.makePDF("Lecture 03.pdf")
        let document = try #require(PDFDocument(url: url))
        func select(_ text: String) throws -> PDFSelection { try #require(document.findString(text).first) }

        Highlighter.change(for: try select("Topic number 4"), color: .definition)?.apply()
        Highlighter.change(for: try select("Topic number 2"))?.apply()
        Highlighter.change(for: try select("Slide 2"), color: .unclear)?.apply()
        // One word is enough to change the whole highlight.
        let change = try #require(Highlighter.change(for: try select("number 2"), color: .definition, recolors: true))
        change.apply()
        try Highlighter.save(document, to: url, lastKnownDate: Highlighter.modificationDate(of: url))

        let items = Highlighter.items(in: try #require(PDFDocument(url: url)))
        #expect(items.map(\.text) == ["Slide 2", "Topic number 2", "Topic number 4"])
        #expect(items.map(\.color) == [.unclear, .definition, .definition])
        #expect(HighlightItem.markdown(items, pdf: url).contains("- **Unclear:** Slide 2 ([slide 2](Lecture%2003.pdf#page=2))"))

        change.opposite.apply()
        #expect(Highlighter.items(in: document)[1].color == .important)
        // The same color again removes it.
        Highlighter.change(for: try select("Slide 2"), color: .unclear, recolors: true)?.apply()
        #expect(Highlighter.items(in: document).count == 2)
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
