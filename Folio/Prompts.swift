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

    Teach me these slides. I'm seeing the topic for the first time and want to understand it, not only read a summary. Be clear and brief, and make the answer easy to scan.

    Begin with one sentence that says how the slides belong together. Then go through the slides one by one, in order. Give each a heading with its number and topic, exactly like "### Slide 14: Merging".

    Take the number from the small line under the slide, which ends in "slide 14". It is also at the end of the file name. Ignore any other number printed on the slide, because some slides have none or a different one. Don't write the name of the lecture. If you mention another slide, write only "slide 12".

    For each slide, use what fits:

    - One or two short sentences with the idea in everyday words, before any formula.
    - Bullet points for terms, symbols and formulas: the term or formula first, then what it means in plain words. Explain each one only once.
    - Numbered steps for a procedure or algorithm.
    - How to read a diagram or table, using numbers from the slide.
    - A sentence on why it works or why it is useful, and how it connects to an earlier slide.
    - A short example only where the idea is hard to understand without it. You decide which slides need one.

    Aim for 80 to 150 words per slide. A difficult slide may take up to 250, and a title or overview slide needs one sentence. Leave out long proofs. If numbers on a slide can't be worked out from what it shows, say so in one sentence.

    End with the heading "### For the exam": say in a sentence what I should be able to do, and give me one small exercise with its result, so that I can check myself.

    Write formulas as plain text, such as U(s) = max Q(s, a), not as LaTeX. Don't comment on file names or labels.

    This is the style I like, shown for another topic:

    These slides go from merging two lists to sorting a whole one.

    ### Slide 14: Merging

    Merging turns two sorted lists into one. You only compare the two front items, because nothing behind them is smaller.

    - **merge(a, b)**: take the smaller front item, again and again
    - **n**: the number of items in both lists together

    On the slide, 2 and 5 are at the front, so 2 goes first.

    ### Slide 15: Merge sort

    A list with one item is already sorted. So:

    1. Split the list in half until every part has one item.
    2. Merge the parts two at a time, as on slide 14.

    **Why it is fast:** there are about log n rounds, and each one merges all n items. Together that is about n log n steps.

    ### For the exam

    Be able to sort a short list by hand. Try 4, 1, 3, 2: you should get 1, 4 and 2, 3 after the first round, then 1, 2, 3, 4.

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
