import SwiftUI

/// The notes panel under the slides.
struct NoteView: View {
    @Bindable var note: NoteModel
    let reader: ReaderModel

    var body: some View {
        Group {
            if note.exists {
                VStack(spacing: 0) {
                    header
                    Divider()
                    MarkdownEditor(note: note, onOpenLink: openLink)
                }
            } else {
                VStack(spacing: 8) {
                    if let url = note.url {
                        Text("Starting a note creates “\(url.lastPathComponent)” next to the PDF.")
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    Button("Start a Note") { note.start() }
                        .disabled(note.url == nil)
                }
                .padding()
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

    private var header: some View {
        HStack {
            Text(note.url?.lastPathComponent ?? "")
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer()
            Button("Link to Slide \(reader.pageIndex + 1)", systemImage: "link") { note.insertLink(to: reader) }
                .controlSize(.small)
                .help("Insert a link to the current slide (⌘L)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private func openLink(_ address: String) {
        guard let folder = note.url?.deletingLastPathComponent() else { return }
        if let target = SlideLink.target(of: address, noteFolder: folder) {
            reader.open(target.pdf, slideNumber: target.slideNumber)
        } else if let url = URL(string: address), ["http", "https"].contains(url.scheme?.lowercased()) {
            NSWorkspace.shared.open(url)
        }
    }

    private var hasError: Binding<Bool> {
        Binding { note.errorMessage != nil } set: { if !$0 { note.errorMessage = nil } }
    }
}
