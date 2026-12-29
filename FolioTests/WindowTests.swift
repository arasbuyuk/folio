import PDFKit
import SwiftUI
import Testing

/// Drives the whole window with key presses, the way a person does.
struct WindowTests {
    let folder: TestFolder
    let reader: ReaderModel, tray: TrayModel, note = NoteModel(), practice: PracticeModel
    let lectures = FolderModel()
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
            reader: reader, tray: tray, folder: lectures, note: note,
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

    private func find<V: NSView>(_ type: V.Type, in view: NSView?, where matches: @escaping (V) -> Bool = { _ in true }) -> V? {
        guard let view else { return nil }
        if let found = view as? V, matches(found) { return found }
        return view.subviews.lazy.compactMap { find(type, in: $0, where: matches) }.first
    }

    /// Drags from one place to another, both in the window's coordinates.
    private func drag(from start: CGPoint, to end: CGPoint) async {
        for (type, point) in [(NSEvent.EventType.leftMouseDown, start), (.leftMouseDragged, end), (.leftMouseDragged, end), (.leftMouseUp, end)] {
            NSApp.postEvent(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                               windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!, atStart: false)
        }
        while let next = NSApp.nextEvent(matching: .any, until: .now + 0.05, inMode: .default, dequeue: true) { NSApp.sendEvent(next) }
        try? await Task.sleep(for: .milliseconds(200))
    }

    private var splits: [NSSplitView] {
        func all(in view: NSView) -> [NSSplitView] { ((view as? NSSplitView).map { [$0] } ?? []) + view.subviews.flatMap(all) }
        return all(in: window.contentView!)
    }

    /// Grabs each line between two panels a few points away from it.
    @Test func draggingBesideTheDividers() async throws {
        defer {
            window.close()
            pasteboard.releaseGlobally()
        }
        reader.open(pdf)
        practice.start(note: nil)
        try await Task.sleep(for: .milliseconds(1000))
        // The right column, the left column, and the panel below the slides.
        try #require(splits.map(\.isVertical) == [true, true, false])
        let right = splits[0].arrangedSubviews[1], left = splits[1].arrangedSubviews[0], bottom = splits[2].arrangedSubviews[1]
        func frame(_ view: NSView) -> CGRect { view.convert(view.bounds, to: nil) }

        for offset in [-6.0, 6] {
            var before = frame(left)
            await drag(from: CGPoint(x: before.maxX + offset, y: 300), to: CGPoint(x: before.maxX + 40, y: 300))
            #expect(abs(frame(left).maxX - before.maxX - 40) < 3, "left \(offset)")

            before = frame(right)
            await drag(from: CGPoint(x: before.minX + offset, y: 300), to: CGPoint(x: before.minX - 40, y: 300))
            #expect(abs(frame(right).minX - before.minX + 40) < 3, "right \(offset)")

            before = frame(bottom)
            await drag(from: CGPoint(x: 600, y: before.maxY + offset), to: CGPoint(x: 600, y: before.maxY - 30))
            #expect(abs(frame(bottom).maxY - before.maxY + 30) < 3, "bottom \(offset)")
        }
        // Further away, clicks belong to the panels.
        #expect(DividerGrip.divider(at: CGPoint(x: frame(left).maxX + 9, y: 300), in: window) == nil)
        // The line above the bottom panel ends at the left column.
        #expect(DividerGrip.divider(at: CGPoint(x: 60, y: frame(bottom).maxY), in: window) == nil)
        #expect(DividerGrip.divider(at: CGPoint(x: 600, y: frame(bottom).maxY), in: window)?.isVertical == false)
    }

    /// Fills in the rename dialog and presses its button.
    @Test func renamingTheOpenPDF() async throws {
        defer {
            window.close()
            pasteboard.releaseGlobally()
        }
        reader.open(pdf, slideNumber: 3)
        try await Task.sleep(for: .milliseconds(500))
        note.text += "\nNot saved yet"
        reader.pdfView.setCurrentSelection(reader.document?.findString("Topic number 3").first, animate: false)
        reader.toggleHighlight()

        lectures.renaming = FolderItem(url: pdf, isFolder: false)
        try await Task.sleep(for: .milliseconds(700))
        let sheet = try #require(window.attachedSheet)
        let field = try #require(find(NSTextField.self, in: sheet.contentView) { $0.isEditable })
        #expect(field.stringValue == "Lecture 03")
        sheet.makeFirstResponder(field)
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.insertText("Sorting 1.5", replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
        let button = try #require(find(NSButton.self, in: sheet.contentView) { $0.title == "Rename" })
        button.performClick(nil)
        try await Task.sleep(for: .milliseconds(700))

        #expect(reader.errorMessage == nil && reader.title == "Sorting 1.5" && reader.pageIndex == 2)
        #expect(Highlighter.items(in: reader.document!).count == 1)
        #expect(note.url?.lastPathComponent == "Sorting 1.5.md" && note.text.hasSuffix("Not saved yet"))
        #expect(note.text.contains("(Sorting%201.5.pdf#page=6)"))
        // Later changes must not bring the old files back.
        note.text += "!"
        note.save()
        #expect(!FileManager.default.fileExists(atPath: pdf.path) && !FileManager.default.fileExists(atPath: folder.url.path + "/Lecture 03.md"))
        #expect(practice.cards().count == 1)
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
        // An answer about several slides is shared out, and the first is shown.
        pasteboard.clearContents()
        pasteboard.setString("### Slide 4: A\nFour\n\n### Slide 5: B\nFive, see slide 4", forType: .string)
        await press("e")
        #expect(reader.pageIndex == 3 && note.explanations(ofSlide: 2).count == 1)
        #expect(note.explanations(ofSlide: 4).count == 1)
        #expect(note.explanations(ofSlide: 5).first?.text.hasSuffix("Five, see [slide 4](Lecture%2003.pdf#page=4)") == true)
        await press("e")
        #expect(note.explanations(ofSlide: 5).count == 1)
        reader.goBack()
        #expect(reader.pageIndex == 1)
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
