import Foundation
import Testing

struct ExplanationTests {
    @Test func staysWithItsSlide() throws {
        let folder = try TestFolder()
        let pdf = folder.makePDF("Lecture 03.pdf")
        let note = NoteModel()
        note.show(for: pdf)
        note.start()
        note.text += "Mine"
        let answer = "# Sorting\n\nSee Lecture 03, slide 2.\n\n## Example\n```python\n# comment\nx = 1\n```\nDone"
        func add(_ answer: String, _ number: Int) {
            note.addExplanation(Explanation.markdown(answer, slideNumber: number, pdf: pdf, pdfs: [pdf], noteFolder: folder.url))
        }
        add(answer, 4)
        add(answer, 4)
        add("Other", 1)
        add("More", 4)

        // Read again from the file, as after reopening.
        let later = NoteModel()
        later.show(for: pdf)
        let found = later.explanations(ofSlide: 4)
        #expect(found.map(\.text) == [
            "### Sorting\n\nSee [Lecture 03, slide 2](Lecture%2003.pdf#page=2).\n\n#### Example\n```python\n# comment\nx = 1\n```\nDone", "More",
        ])
        #expect(later.explanations(ofSlide: 1).map(\.text) == ["Other"])
        #expect(later.explanations(ofSlide: 2).isEmpty)

        later.remove(found[0])
        let text = try String(contentsOf: #require(later.url), encoding: .utf8)
        #expect(text.hasPrefix("# Lecture 03\n\nMine\n\n## Explanation of [slide 1]"))
        #expect(!text.contains("Sorting") && text.contains("Other") && text.contains("More"))
        // Text of your own under a new heading isn't part of it.
        later.text += "\n## My heading\nMine too"
        #expect(later.explanations(ofSlide: 4).map(\.text) == ["More"])
    }

    @Test func showsMarkdownSimply() {
        let text = MarkdownText.styled("### Title\n- **Bold** item\n| A | B |\n|---|---|\n| 1 | 2 |")
        #expect(String(text.characters) == "Title\n•  Bold item\nA  |  B\n1  |  2")
    }
}
