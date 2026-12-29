import SwiftUI

@main
struct FolioApp: App {
    // `@State` keeps one model alive for as long as the app runs.
    @State private var reader: ReaderModel
    @State private var tray: TrayModel
    @State private var folder = FolderModel()
    @State private var note = NoteModel()
    @State private var index = LibraryIndex()
    @State private var prompts = PromptStore()
    @State private var practice = PracticeModel()
    @AppStorage("showsNotes") private var isNoteShown = false

    init() {
        SlideExporter.removeOldExports()
        // Both need the same memory of files, so they are made here together.
        let memory = FileMemory()
        let reader = ReaderModel(memory: memory)
        let tray = TrayModel(memory: memory)
        tray.saveHighlights = { reader.saveHighlights() }
        _reader = State(initialValue: reader)
        _tray = State(initialValue: tray)
    }

    var body: some Scene {
        // `Window` (not `WindowGroup`) means it can't be opened twice.
        Window("Folio", id: "main") {
            ContentView(reader: reader, tray: tray, folder: folder, note: note, index: index, prompts: prompts, practice: practice,
                        updater: .forInstalledApp)
                .onAppear { reader.openLast() }
        }
        .defaultSize(width: 1200, height: 780)
        .commands {
            if let updater = Updater.forInstalledApp, OnlineUpdates.standard != nil {
                CommandGroup(after: .appInfo) {
                    Button("Check for Updates…") { Task { await updater.checkOnline(isAsked: true) } }
                }
            }
            CommandGroup(replacing: .newItem) {
                Button("Open…") { reader.showOpenPanel() }
                    .keyboardShortcut("o")
                Menu("Open Recent") {
                    ForEach(reader.memory.recent, id: \.self) { url in
                        Button(url.deletingPathExtension().lastPathComponent) { reader.open(url) }
                    }
                }
                Button("Rename PDF…") {
                    if let url = reader.document?.documentURL { folder.renaming = FolderItem(url: url, isFolder: false) }
                }
                .disabled(reader.document == nil || practice.isPracticing)
                Button("Choose Lectures Folder…") { folder.showChoosePanel() }
                    .keyboardShortcut("o", modifiers: [.command, .shift])
            }
            CommandGroup(after: .pasteboard) {
                Button("Copy All Slides as One PDF") { tray.copyAll(asPDF: true) }
                    .keyboardShortcut("c", modifiers: [.command, .option])
                    .disabled(tray.slides.isEmpty)
                Button("Copy All Slides as Images") { tray.copyAll() }
                    .keyboardShortcut("c", modifiers: [.command, .shift])
                    .disabled(tray.slides.isEmpty)
                Button("Paste AI Answer into Note") { note.pasting = .answer }
                    .keyboardShortcut("v", modifiers: [.command, .shift])
                    .disabled(reader.document == nil)
                Button("Save AI Explanation to Its Slide (E)") { note.pasting = .explanation }
                    .keyboardShortcut("v", modifiers: [.command, .option])
                    .disabled(reader.document == nil)
                Button("Add Slides to Tray…") { reader.slidePrompt = .addToTray }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
                    .disabled(reader.document == nil)
            }
            CommandMenu("Practice") {
                Button("Practice This Lecture") { practice.start(note: note.url) }
                    .keyboardShortcut("r")
                    .disabled(note.url == nil)
                Button("Practice All Lectures") { practice.start(note: nil) }
                    .keyboardShortcut("r", modifiers: [.command, .shift])
                Divider()
                Button("Exam Date…") { practice.examFolder = note.folder }
                    .disabled(note.url == nil)
            }
            CommandMenu("Go") {
                Button("Previous Slide") { reader.showPreviousSlide() }
                Button("Next Slide") { reader.showNextSlide() }
                Button("Go to Slide…") { reader.slidePrompt = .goTo }
                    .keyboardShortcut("g", modifiers: [.command, .option])
                Divider()
                Button("Back") { reader.goBack() }
                    .keyboardShortcut("[")
                    .disabled(!reader.canGoBack)
                Button("Forward") { reader.goForward() }
                    .keyboardShortcut("]")
                    .disabled(!reader.canGoForward)
            }
            CommandGroup(after: .textEditing) {
                Button("Insert Link to Slide") { note.insertLink(to: reader) }
                    .keyboardShortcut("l")
                    .disabled(!isNoteShown || !note.exists)
                Button("Search All Lectures") { index.requestFocus() }
                    .keyboardShortcut("f", modifiers: [.command, .shift])
                Button("Find") { reader.isSearching = true }
                    .keyboardShortcut("f")
                Button("Find Next") { reader.showNextMatch() }
                    .keyboardShortcut("g")
                Button("Find Previous") { reader.showPreviousMatch() }
                    .keyboardShortcut("g", modifiers: [.command, .shift])
            }
            CommandGroup(replacing: .help) { HelpButton() }
            CommandGroup(before: .sidebar) {
                Button("Zoom In") { reader.zoomIn() }
                    .keyboardShortcut("+")
                Button("Zoom Out") { reader.zoomOut() }
                    .keyboardShortcut("-")
                Button("Zoom to Fit") { reader.zoomToFit() }
                    .keyboardShortcut("0")
                Divider()
                Toggle("Notes", isOn: $isNoteShown)
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                Divider()
            }
        }

        Window("Folio Help", id: "help") { HelpView() }
            .defaultSize(width: 820, height: 620)
            // PDFs from Finder belong in the main window.
            .handlesExternalEvents(matching: [])
    }
}
