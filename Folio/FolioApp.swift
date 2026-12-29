import SwiftUI

@main
struct FolioApp: App {
    // `@State` keeps one model alive for as long as the app runs.
    @State private var reader = ReaderModel()
    @State private var tray = TrayModel()

    init() {
        SlideExporter.removeOldExports()
    }

    var body: some Scene {
        // `Window` (not `WindowGroup`) means there is exactly one window.
        Window("Folio", id: "main") {
            ContentView(reader: reader, tray: tray)
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open…") { reader.showOpenPanel() }
                    .keyboardShortcut("o")
            }
            CommandGroup(after: .pasteboard) {
                Button("Copy All Slides") { tray.copyAll() }
                    .keyboardShortcut("c", modifiers: [.command, .shift])
                    .disabled(tray.slides.isEmpty)
            }
            CommandGroup(after: .textEditing) {
                Button("Find") { reader.isSearching = true }
                    .keyboardShortcut("f")
                Button("Find Next") { reader.showNextMatch() }
                    .keyboardShortcut("g")
                Button("Find Previous") { reader.showPreviousMatch() }
                    .keyboardShortcut("g", modifiers: [.command, .shift])
            }
            CommandGroup(before: .sidebar) {
                Button("Zoom In") { reader.zoomIn() }
                    .keyboardShortcut("+")
                Button("Zoom Out") { reader.zoomOut() }
                    .keyboardShortcut("-")
                Button("Zoom to Fit") { reader.zoomToFit() }
                    .keyboardShortcut("0")
                Divider()
            }
        }
    }
}
