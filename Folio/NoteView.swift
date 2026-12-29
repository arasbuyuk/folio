import SwiftUI

/// The notes panel under the slides.
struct NoteView: View {
    @Bindable var note: NoteModel

    var body: some View {
        Group {
            if note.exists {
                MarkdownEditor(note: note)
            } else {
                ContentUnavailableView {
                    Label("No note yet", systemImage: "square.and.pencil")
                } description: {
                    if let url = note.url { Text("Starting one creates “\(url.lastPathComponent)” next to the PDF.") }
                } actions: {
                    Button("Start a Note") { note.start() }
                        .disabled(note.url == nil)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background)
        .alert("Couldn’t use the note", isPresented: hasError) {
            Button("OK") {}
        } message: {
            Text(note.errorMessage ?? "")
        }
        .alert("The note was changed in another app", isPresented: $note.hasConflict) {
            Button("Keep My Version") { note.keepMyVersion() }
            Button("Use the Other Version", role: .destructive) { note.useFileVersion() }
        } message: {
            Text("Keeping yours replaces the file. Using the other one discards what you just typed in Folio.")
        }
    }

    private var hasError: Binding<Bool> {
        Binding { note.errorMessage != nil } set: { if !$0 { note.errorMessage = nil } }
    }
}
