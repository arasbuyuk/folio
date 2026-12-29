import SwiftUI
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

    @Test func removesOnlyTheChosenOne() throws {
        let folder = try TestFolder()
        let pdf = folder.makePDF("Lecture 03.pdf")
        let note = NoteModel()
        note.show(for: pdf)
        note.start()
        // The second starts like the first, and its code block isn't closed.
        for answer in ["Short and more", "Short", "```\nx = 1"] {
            note.addExplanation(Explanation.markdown(answer, slideNumber: 2, pdf: pdf, pdfs: [pdf], noteFolder: folder.url))
        }
        note.text += "\n## Mine\nKeep this\n"
        note.remove(note.explanations(ofSlide: 2)[1])
        #expect(note.explanations(ofSlide: 2).map(\.text) == ["Short and more", "```\nx = 1\n```"])
        note.remove(note.explanations(ofSlide: 2)[1])
        let text = try String(contentsOf: #require(note.url), encoding: .utf8)
        #expect(text.hasSuffix("Short and more\n\n## Mine\nKeep this\n"))
    }

    /// "Edit in Note" selects the explanation and lets you type at once.
    @Test func takesTheKeyboardForEditing() async throws {
        let folder = try TestFolder()
        let note = NoteModel()
        note.show(for: folder.makePDF("Lecture 03.pdf"))
        note.start()
        let window = NSWindow(contentRect: CGRect(x: -5000, y: -5000, width: 300, height: 300),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = NSHostingView(rootView: MarkdownEditor(note: note, onOpenLink: { _ in }))
        window.orderBack(nil)
        try await Task.sleep(for: .milliseconds(300))
        note.isEditingFoundText = true
        note.pendingSearch = "# Lecture 03"
        try await Task.sleep(for: .milliseconds(300))
        let textView = try #require(window.firstResponder as? NSTextView)
        #expect(textView.selectedRange().length == 12)
    }

    @Test func splitsAnAnswerAtItsSlideHeadings() {
        func parts(_ answer: String) -> [String] {
            Explanation.parts(of: answer, currentSlide: 7, slideCount: 30).map { "\($0.slideNumber)|\($0.text)" }
        }
        #expect(parts("Hello\n\n### Slide 21: Utility\nAs on slide 3.\n\n```\n# Slide 5\n```\n\n---\n\n## **Slide 22** Q\nSlide 23 shows more.\n### Slide 99: Not here\n")
            == ["21|Hello\n\n### Slide 21: Utility\nAs on slide 3.\n\n```\n# Slide 5\n```",
                "22|## **Slide 22** Q\nSlide 23 shows more.\n### Slide 99: Not here"])
        // The form the explaining prompt asks for, copied with and without signs.
        for sign in ["### ", ""] {
            #expect(parts("Both are about Q.\n\n\(sign)Slide 21: Q-function\n\n* U(s): how good\n\n\(sign)Slide 25: Convergence\nAs on slide 21.\n\n\(sign)For the exam\nTry this.")
                == ["21|Both are about Q.\n\n\(sign)Slide 21: Q-function\n\n* U(s): how good",
                    "25|\(sign)Slide 25: Convergence\nAs on slide 21.", "25|\(sign)For the exam\nTry this."])
        }
        #expect(parts("### Slide 4\nFor the exam, learn this.") == ["4|### Slide 4\nFor the exam, learn this."])
        // Selected and copied by hand, without the Markdown signs.
        #expect(parts("Slide 1: A\nx\n**Slide 2 – B**\ny\nSlides 3-4\nz") == ["1|Slide 1: A\nx", "2|**Slide 2 – B**\ny", "3|Slides 3-4\nz"])
        #expect(parts("```markdown\n### Slide 4\nx\n```") == ["4|### Slide 4\nx"])
        #expect(parts("Because of slide 3.\n- Slide 4: no") == ["7|Because of slide 3.\n- Slide 4: no"])
    }

    @Test func showsMarkdownSimply() {
        let text = MarkdownText.styled("### Title\n- **Bold** item\n| A | B |\n|---|---|\n| 1 | 2 |")
        #expect(String(text.characters) == "Title\n•  Bold item\nA  |  B\n1  |  2")
    }
}
