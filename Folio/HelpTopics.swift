import Foundation

/// The text of the help window. A new feature gets an entry here.
struct HelpTopic: Identifiable {
    struct Item: Identifiable {
        let title: String
        /// `**bold**` works here.
        let text: String
        var keys = ""
        var id: String { title }

        init(_ title: String, _ text: String, keys: String = "") {
            self.title = title
            self.text = text
            self.keys = keys
        }
    }

    let title: String
    let symbol: String
    let items: [Item]
    var id: String { title }

    /// The entries that contain every word, in the topics they belong to.
    static func matching(_ query: String) -> [HelpTopic] {
        let words = TextSearch.words(in: query)
        return all.compactMap { topic in
            let items = topic.items.filter { item in
                let text = TextSearch.simplify("\(topic.title) \(item.title) \(item.text) \(item.keys)")
                return words.allSatisfy { text.contains($0) }
            }
            return items.isEmpty ? nil : HelpTopic(title: topic.title, symbol: topic.symbol, items: items)
        }
    }

    static let all: [HelpTopic] = [
        HelpTopic(title: "Getting Started", symbol: "sparkles", items: [
            Item("1. Open a lecture", "Drag a PDF into the window, or choose **File > Open…** in the menu bar.", keys: "⌘O"),
            Item("2. Collect slides", "Press S on every slide you want to ask your AI about. It goes to the tray on the right.", keys: "S"),
            Item("3. Copy them with a prompt", "Click the **Tray + …** button in the tray. It copies all slides and the prompt named on it."),
            Item("4. Paste into your AI chat", "Paste once and send it. The AI app has to accept files.", keys: "⌘V"),
            Item("5. Save the explanation", "Copy the answer, come back to Folio and press E. Each part appears beside the slide it explains.", keys: "E"),
        ]),
        HelpTopic(title: "Reading Slides", symbol: "doc.richtext", items: [
            Item("Turn pages", "Use the arrow keys, scroll, or click a slide in the left column. Hold an arrow key to keep going.", keys: "← →"),
            Item("Go to a slide", "Type a slide number. Folio counts the pages of the PDF, so it can differ from a number printed on the slide.", keys: "⌥⌘G"),
            Item("Back and Forward", "After a jump, go back to where you were.", keys: "⌘[  ⌘]"),
            Item("Zoom", "Pinch on the trackpad, or use the buttons at the top. ⌘0 fits the slide to the width of the window.", keys: "⌘+  ⌘−  ⌘0"),
            Item("Resize the panels", "Drag the line between two panels. You can grab it a little beside the line, where the pointer turns into two arrows."),
            Item("Find in this lecture", "Type in the search field at the top. ⌘G goes to the next match and ⇧⌘G to the one before.", keys: "⌘F"),
            Item("Open a recent lecture", "**File > Open Recent** lists them. Folio opens every lecture at the slide where you stopped."),
        ]),
        HelpTopic(title: "Lectures Folder", symbol: "folder", items: [
            Item("Choose your folder", "Click the folder symbol above the left column and choose the folder that holds your lectures. Click a PDF there to open it.", keys: "⇧⌘O"),
            Item("Rename a PDF or folder", "Right-click it and choose **Rename…**. The PDF’s note is renamed too, and links to its slides in the notes in this folder are updated."),
            Item("Search all lectures", "Finds slides and notes that contain every word you type. Folio also reads text inside pictures, which takes a while the first time.", keys: "⇧⌘F"),
        ]),
        HelpTopic(title: "Highlights", symbol: "highlighter", items: [
            Item("Highlight text", "Select text on a slide and press a number: 1 for **important**, 2 for **unclear**, 3 for **definition**.", keys: "1  2  3"),
            Item("Use the last color", "H highlights in the color you used last. The highlighter button at the top does the same, and its arrow offers all three.", keys: "H"),
            Item("Change or remove a highlight", "Select its text again. Another number changes the color, and H removes it. ⌘Z undoes your last change.", keys: "⌘Z"),
            Item("See all highlights", "Click the highlighter symbol above the left column. Click a highlight to go to its slide. **Copy** and **Add to Note** take the whole list."),
            Item("Collect what is unclear", "**Unclear to Tray**, below that list, adds every slide with an unclear highlight to the tray. You can do it for one lecture or for all in its folder."),
            Item("Where they are saved", "Highlights are saved into the PDF itself, so you also see them in Preview and other apps."),
        ]),
        HelpTopic(title: "Tray", symbol: "tray", items: [
            Item("Add the current slide", "The tray can hold slides from several lectures, and keeps them when you quit.", keys: "S"),
            Item("Add part of a slide", "Press X and drag a box around it. Esc cancels.", keys: "X"),
            Item("Add several slides", "Type numbers such as 12-18, 20.", keys: "⇧⌘S"),
            Item("Change the order", "Drag the slides up or down. The cross on a slide removes it, and **Clear** empties the tray."),
            Item("Copy the tray with a prompt", "Click **Tray + …**. Its arrow offers your other prompts, and Folio remembers the one you choose. The prompt arrives in your AI chat as a file called Prompt.txt. If the chat needs text to send, type something short such as “follow Prompt.txt”."),
            Item("Copy only the slides", "**Copy All** copies one picture per slide. Its arrow offers one PDF instead, which is better for more than 20 slides, because AI apps limit the number of files. Some take only 10 at once.", keys: "⇧⌘C  ⌥⌘C"),
            Item("Slide labels", "Every copied slide has a line under it, such as “Lecture 03, slide 14”, so that the AI can name the slide."),
            Item("Make room", "Beside an explanation, click the **Tray** bar to close or open the tray. The button at the top right hides the whole column."),
        ]),
        HelpTopic(title: "Prompts", symbol: "text.quote", items: [
            Item("Copy a prompt", "**Copy a Prompt** in the tray copies only the prompt, as text. Paste it after your slides."),
            Item("Add a prompt", "Choose **Copy a Prompt > Add Prompt…**, type a name and the text, and save.", keys: "⌘S"),
            Item("Change your prompts", "**Copy a Prompt > Edit Prompts…** shows all of them. You can change, delete or drag them. Nothing changes until you save."),
            Item("Include your note", "Write {note} in a prompt where your note for the open lecture should go."),
        ]),
        HelpTopic(title: "AI Explanations", symbol: "text.bubble", items: [
            Item("Save an explanation", "Copy the answer from your AI chat and press E. If it has headings such as “Slide 14: Merging”, each part goes to its own slide. Otherwise all of it goes to the slide on screen.", keys: "E"),
            Item("Read it", "It appears on the right whenever its slide is on screen, and the slide shrinks to stay fully visible. The exam part of an answer is shown at its last slide."),
            Item("Change text size and font", "Click the letters above the explanation."),
            Item("Edit or remove it", "Click the three dots above the explanation. It is saved in the lecture’s note, so you edit it there."),
            Item("Follow a slide link", "Click a link such as “slide 31” to go there. A **Back to slide …** button then takes you back."),
        ]),
        HelpTopic(title: "Notes", symbol: "square.and.pencil", items: [
            Item("Show the note", "Notes are optional. The panel opens below the slides, and **Start a Note** makes a text file next to the PDF. It saves by itself while you type.", keys: "⇧⌘N"),
            Item("Link to a slide", "Puts a link to the current slide where the cursor is.", keys: "⌘L"),
            Item("Paste an AI answer", "Adds the answer you copied to the end of the note. Slides it mentions become links.", keys: "⇧⌘V"),
            Item("Use other apps", "Notes are Markdown files, so apps such as Obsidian can open them. If both apps changed a note, Folio asks which version to keep."),
        ]),
        HelpTopic(title: "Practice", symbol: "graduationcap", items: [
            Item("Make cards", "Use the **Make Cards** prompt and paste the answer into your note. You can also write cards yourself: a line that starts with “Q:” and below it a line that starts with “A:”."),
            Item("Practice", "Click the graduation cap at the top, for this lecture or for all. It is filled when cards are due.", keys: "⌘R  ⇧⌘R"),
            Item("Answer a card", "Answer in your head, press Space, then grade yourself: 1 for wrong, 2 for hard, 3 for easy. Esc stops.", keys: "Space  1  2  3"),
            Item("When cards return", "Wrong cards return in the same session and the next day. Easy ones wait longer each time."),
            Item("Set an exam date", "Choose **Practice > Exam Date…**, or right-click a folder. Every card then returns at least once before the exam."),
        ]),
        HelpTopic(title: "Updates", symbol: "arrow.down.circle", items: [
            Item("Install an update", "When a new version is ready, a message points at the blue **Update** button at the top. The button saves your work and opens Folio again at the same slide."),
            Item("See your version", "The version number is at the bottom left of this window. **Folio > About Folio** shows it too."),
            Item("Update later", "Click **Later** to hide the message. The button stays, and the new version is then installed when you quit Folio."),
        ] + (OnlineUpdates.standard == nil ? [] : [
            Item("Where updates come from", "Folio looks for a new version when it opens and a few times a day. **Folio > Check for Updates…** looks right away. Without an internet connection everything else works as usual, and Folio looks again once you are online. It installs only versions signed by the maker of Folio."),
        ])),
    ]
}
