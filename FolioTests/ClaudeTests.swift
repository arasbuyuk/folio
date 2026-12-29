import SwiftUI
import Testing

struct ClaudeTests {
    let folder = URL(filePath: "/Users/someone/Lectures", directoryHint: .isDirectory)

    @Test func linksNamedSlides() {
        let pdfs = ["Lecture 1.pdf", "Lecture 1 extra.pdf", "Week 2/C++ (intro).pdf"].map { folder.appending(path: $0) }
        let answer = """
        Sorting (Lecture 1, slide 14) and more: lecture 1 extra, slides 2–4.
        Pointers: C++ (intro), slide 3. Unknown: Lecture 12, slide 5.
        Already: [Lecture 1, slide 2](Lecture%201.pdf#page=2)
        """
        #expect(ClaudeAnswer.linkingSlides(in: answer, pdfs: pdfs, noteFolder: folder) == """
        Sorting ([Lecture 1, slide 14](Lecture%201.pdf#page=14)) and more: [lecture 1 extra, slides 2–4](Lecture%201%20extra.pdf#page=2).
        Pointers: [C++ (intro), slide 3](Week%202/C++%20%28intro%29.pdf#page=3). Unknown: Lecture 12, slide 5.
        Already: [Lecture 1, slide 2](Lecture%201.pdf#page=2)
        """)
    }

    @Test func linksSlidesWithoutALectureName() {
        let pdf = folder.appending(path: "12_Rational.pdf")
        let answer = """
        ### Slide 21: Utility
        - Slide 9
        As on slide 20 (see slides 3-4). *12_Rational - slide 22*
        Unknown: Lecture 12, slide 5 and Lecture 12 - slide 6 and Lecture 12 slide 7. Landslide 8.
        """
        #expect(ClaudeAnswer.linkingSlides(in: answer, current: pdf, pdfs: [pdf], noteFolder: folder) == """
        ### [Slide 21](12_Rational.pdf#page=21): Utility
        - [Slide 9](12_Rational.pdf#page=9)
        As on [slide 20](12_Rational.pdf#page=20) (see [slides 3-4](12_Rational.pdf#page=3)). *[12_Rational - slide 22](12_Rational.pdf#page=22)*
        Unknown: Lecture 12, slide 5 and Lecture 12 - slide 6 and Lecture 12 slide 7. Landslide 8.
        """)
        #expect(ClaudeAnswer.linkingSlides(in: "Slide 2", current: pdf, pdfs: [], noteFolder: folder) == "[Slide 2](12_Rational.pdf#page=2)")
    }

    @Test func removesOneFenceAroundEverything() {
        let text = ClaudeAnswer.markdown("```markdown\nQ: a\nA: b\n```", pdfs: [], noteFolder: folder)
        #expect(text.hasPrefix("## From Claude, "))
        #expect(text.hasSuffix("\n\nQ: a\nA: b\n"))
        let code = "```\nx\n```\nand\n```\ny\n```"
        #expect(ClaudeAnswer.markdown(code, pdfs: [], noteFolder: folder).contains(code))
    }

    @Test func promptsComeFromTheFileWhenThereIsOne() throws {
        let folder = try TestFolder()
        let file = folder.url.appending(path: "Prompts.md")
        let store = PromptStore(file: file)
        #expect(store.prompts.map(\.title) == ["Explain So I Understand", "Find the Gaps in My Notes", "Write Exam Questions", "Make Cards"])
        #expect(!FileManager.default.fileExists(atPath: file.path))

        try Data("Intro\n\n## Mine\n\nCheck: {note}\n\n## Empty\n".utf8).write(to: file)
        store.reload()
        #expect(store.prompts == [Prompt(title: "Mine", text: "Check: {note}")])
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        store.copy(store.prompts[0], note: "My note", to: pasteboard)
        #expect(pasteboard.string(forType: .string) == "Check: My note")
    }

    @Test func savesEditedPrompts() throws {
        let folder = try TestFolder()
        let file = folder.url.appending(path: "Folio/Prompts.md")
        let store = PromptStore(file: file)
        // Opening the window makes no file.
        store.startEditing()
        var edit = try #require(store.editing)
        let standard = edit.prompts
        #expect(!FileManager.default.fileExists(atPath: file.path))

        // Lines that look like headings stay part of the prompt.
        let text = "Compare:\n\n## Slide 1\n\\## Slide 2\n### Slide 3\n\n{note}"
        edit.prompts.append(Prompt(title: "", text: text))
        #expect(edit.problem != nil && isRefused(store, edit))
        edit.prompts[4].title = standard[0].title
        #expect(edit.problem != nil)
        edit.prompts[4].title = " Compare "
        try store.save(edit)
        #expect(store.prompts == standard + [Prompt(title: "Compare", text: text)])
        #expect(PromptStore(file: file).prompts == store.prompts)

        // Saving without a change leaves every character of the file alone.
        let saved = try String(contentsOf: file, encoding: .utf8)
        #expect(saved.hasPrefix("# Folio prompts\n\nEvery"))
        store.startEditing()
        edit = try #require(store.editing)
        try store.save(edit)
        #expect(try String(contentsOf: file, encoding: .utf8) == saved)

        // Another app's change is never replaced.
        try Data("## Other\n\nText\n".utf8).write(to: file)
        #expect(isRefused(store, edit))
        #expect(try String(contentsOf: file, encoding: .utf8) == "## Other\n\nText\n")

        // Nor is a file that Folio can't read.
        try Data([0xFF, 0xFE, 0xFF]).write(to: file)
        store.editing = nil
        store.startEditing()
        #expect(store.editing == nil && store.errorMessage != nil)
    }

    private func isRefused(_ store: PromptStore, _ edit: PromptStore.Edit) -> Bool {
        do { try store.save(edit) } catch { return true }
        return false
    }

    /// Appending goes through the real editor, so that Cmd+Z works on it.
    @Test func addsTextAtTheEndOfTheNote() async throws {
        let folder = try TestFolder()
        let note = NoteModel()
        note.show(for: folder.makePDF("A.pdf"))
        note.start()
        note.text = "Mine"
        note.append("## From Claude\n")
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: MarkdownEditor(note: note) { _ in })
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(200))
        #expect(note.text == "Mine\n\n## From Claude\n")
        #expect(note.pendingInsertion == nil)
    }
}
