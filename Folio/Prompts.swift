import AppKit

/// A ready-made request to paste into Claude after the slides.
struct Prompt: Identifiable, Equatable {
    let title: String
    let text: String
    var id: String { title }
}

/// The prompts in the Prompts menu. They come from a Markdown file, where every
/// "## Heading" starts a new prompt. The file is made only when you choose
/// "Edit Prompts"; until then Folio uses the ones below.
@Observable
final class PromptStore {
    private(set) var prompts: [Prompt] = []
    private let file: URL

    init(file: URL = URL.applicationSupportDirectory.appending(path: "Folio/Prompts.md")) {
        self.file = file
        reload()
    }

    func reload() {
        let text = (try? String(contentsOf: file, encoding: .utf8)) ?? Self.standardText
        let found = Self.parse(text)
        if found != prompts { prompts = found }
    }

    /// Opens the file in your Markdown or text editor.
    func edit() {
        let files = FileManager.default
        if !files.fileExists(atPath: file.path) {
            try? files.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? Data(Self.standardText.utf8).write(to: file, options: .withoutOverwriting)
        }
        if !NSWorkspace.shared.open(file) {
            NSWorkspace.shared.activateFileViewerSelecting([file])
        }
    }

    /// Puts a prompt on the clipboard. `{note}` in it becomes your note.
    func copy(_ prompt: Prompt, note: String, to pasteboard: NSPasteboard = .general) {
        let note = note.isEmpty ? "(I have no notes for this lecture yet.)" : note
        pasteboard.clearContents()
        pasteboard.setString(prompt.text.replacing("{note}", with: note), forType: .string)
    }

    static func parse(_ text: String) -> [Prompt] {
        // Everything before the first heading is an introduction.
        ("\n" + text).components(separatedBy: "\n## ").dropFirst().compactMap { section in
            let lines = section.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
            let body = lines.count > 1 ? lines[1].trimmingCharacters(in: .whitespacesAndNewlines) : ""
            return body.isEmpty ? nil : Prompt(title: lines[0].trimmingCharacters(in: .whitespaces), text: body)
        }
    }

    static let standardText = """
    # Folio prompts

    Every "## Heading" below is one prompt in Folio's Prompts menu. Change them, \
    delete them or add your own. {note} is replaced with your note for the open \
    lecture. Folio reads this file again when you come back to it.

    ## Explain So I Understand

    Teach me these slides. I'm seeing the topic for the first time and want to understand everything on them well enough to explain it to someone else. Don't just summarize or repeat the slides.

    Go through the slides one by one, in order. Start each explanation with the slide's number and topic as a heading, exactly like this:

    ### Slide 14: Stable sorting

    Take the number from the small line under the slide, which ends in "slide 14". It is also at the end of the file name. Ignore any other number printed on the slide, because some slides have none or a different one. Don't write the name of the lecture, and don't comment on numbers, file names or labels. If you mention another slide, write only "slide 12".

    For each slide:

    1. Start with the problem: what are we trying to do, and why do we need this? Connect it to the slide before.
    2. Give the idea in everyday words first, with a picture or comparison if it helps. Only then show the formula, definition or code.
    3. Explain every technical word and every symbol when it first appears, also the ones the slide takes for granted. Go through formulas part by part and code line by line, and read diagrams and tables with me.
    4. Say why it works, not only what it does. Don't skip steps. If a step seems obvious, still say in one sentence why it follows.
    5. Work through a small example with real numbers, one step at a time, showing where each number comes from. If the slide has numbers, show how to get one of them, or say what is missing to calculate it.
    6. Point out what is easy to mix up or get wrong.
    7. End with one question I should be able to answer now. Don't give the answer.

    Use short sentences and plain words, but don't leave anything out to keep it short. A title or overview slide needs only a sentence or two. If you add something that isn't on the slides, say so briefly. Write formulas as plain text, such as U(s) = max Q(s, a), not as LaTeX.

    If this gets too long for one answer, stop after a finished slide and tell me to write "continue".

    ## Find the Gaps in My Notes

    Compare my notes with these slides. List what is missing, what is wrong and \
    what is unclear, most important first. Don't rewrite my notes.

    Name the slide for each point, written exactly like the label under the slide, \
    for example: Lecture 03, slide 14.

    My notes:

    {note}

    ## Write Exam Questions

    Write five exam questions about these slides, from easy to hard. Ask for \
    understanding, not only for definitions. Wait for my answers. Then tell me \
    what was right, what was missing and which slide to read again, written \
    exactly like the label under the slide, for example: Lecture 03, slide 14.

    ## Make Cards

    Make question and answer cards from these slides, for testing myself later. \
    Cover the ideas that matter most, one idea per card, with short answers. \
    Write only the cards, in exactly this format, with an empty line between them:

    Q: What does a stable sort guarantee?
    A: Equal items keep their order. (Lecture 03, slide 14)

    End every answer with its slide in brackets, written exactly like the label \
    under the slide.

    If a card needs code, put the code in a ``` block, and the slide on the line \
    after it.

    """
}
