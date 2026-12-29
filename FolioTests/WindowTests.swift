import PDFKit
import SwiftUI
import Testing

/// Drives the whole window with key presses, the way a person does.
struct WindowTests {
    let folder: TestFolder
    let reader: ReaderModel, tray: TrayModel, note = NoteModel(), practice: PracticeModel
    let window: NSWindow
    let pasteboard = NSPasteboard.withUniqueName()
    let pdf: URL

    init() throws {
        folder = try TestFolder()
        pdf = folder.makePDF("Lecture 03.pdf", slides: 8)
        try Data("Q: One?\nA: Yes ([slide 6](Lecture%2003.pdf#page=6))\n".utf8)
            .write(to: folder.url.appending(path: "Lecture 03.md"))
        let defaults = folder.defaults
        let memory = FileMemory(defaults: defaults)
        reader = ReaderModel(memory: memory)
        tray = TrayModel(memory: memory, defaults: defaults)
        practice = PracticeModel(storage: folder.url.appending(path: "practice.json"))
        let view = ContentView(
            reader: reader, tray: tray, folder: FolderModel(), note: note,
            index: LibraryIndex(storage: folder.url.appending(path: "index.json")),
            prompts: PromptStore(file: folder.url.appending(path: "Prompts.md")), practice: practice,
            pasteboard: pasteboard)
        // Far off screen, so that nothing flashes up while testing.
        window = NSWindow(contentRect: CGRect(x: -5000, y: -5000, width: 1200, height: 800),
                          styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(rootView: view)
        window.setContentSize(CGSize(width: 1200, height: 800))
        window.orderBack(nil)
    }

    private func press(_ text: String) async {
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                     windowNumber: window.windowNumber, context: nil, characters: text,
                                     charactersIgnoringModifiers: text, isARepeat: false, keyCode: 0)!
        NSApplication.shared.postEvent(event, atStart: false)
        while let next = NSApp.nextEvent(matching: .any, until: .now + 0.02, inMode: .default, dequeue: true) { NSApp.sendEvent(next) }
        try? await Task.sleep(for: .milliseconds(100))
    }

    @Test func readingAndPracticingWithTheKeyboard() async throws {
        defer {
            window.close()
            pasteboard.releaseGlobally()
        }
        reader.open(pdf)
        try await Task.sleep(for: .milliseconds(500))
        reader.focusPDF()

        await press("s")
        await press("\u{F703}")
        await press("s")
        await press("s")
        #expect(tray.slides.map(\.number) == [1, 2])

        reader.pdfView.setCurrentSelection(reader.document?.findString("Topic number 2").first, animate: false)
        await press("3")
        #expect(Highlighter.items(in: reader.document!).map(\.color) == [.definition])
        // The highlight is saved after a second, and the tray then shows it.
        try await Task.sleep(for: .milliseconds(1300))
        #expect(tray.page(of: tray.slides[1])?.annotations.count == 1)

        await press("x")
        #expect(reader.isSnipping)
        await press("\u{1b}")
        #expect(!reader.isSnipping)

        // An explanation goes to the slide on screen, and the keyboard keeps
        // working on the slides afterwards.
        pasteboard.clearContents()
        pasteboard.setString("Because of the pivot.", forType: .string)
        await press("e")
        #expect(note.explanations(ofSlide: 2).map(\.text) == ["Because of the pivot."])
        await press("\u{F702}")
        #expect(reader.pageIndex == 0 && note.explanations(ofSlide: 1).isEmpty)
        await press("\u{F703}")
        // Copied slides are files, not an explanation.
        pasteboard.clearContents()
        pasteboard.writeObjects([pdf as NSURL])
        await press("e")
        #expect(note.explanations(ofSlide: 2).count == 1 && reader.errorMessage != nil)
        reader.errorMessage = nil
        try await Task.sleep(for: .milliseconds(500))
        reader.focusPDF()

        // The note's cards are found although no lectures folder is chosen.
        #expect(practice.dueCards().count == 1)
        practice.start(note: note.url)
        try await Task.sleep(for: .milliseconds(200))
        await press("3")
        #expect(practice.card != nil && !practice.isRevealed)
        await press(" ")
        #expect(practice.isRevealed && reader.pageIndex == 5)
        await press("3")
        #expect(practice.card == nil && practice.dueCards().isEmpty)
        // Grading must not have highlighted anything.
        #expect(reader.highlightColor == .definition && reader.highlightChanges == 1)
        await press("\u{1b}")
        #expect(!practice.isPracticing && reader.pageIndex == 1)
    }
}
