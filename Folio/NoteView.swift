import SwiftUI

/// The notes panel under the slides.
struct NoteView: View {
    @Bindable var note: NoteModel
    let reader: ReaderModel
    let folder: FolderModel
    /// A link whose PDF was found under another name or in another folder.
    @State private var movedLink: MovedLink?

    private struct MovedLink {
        let old: URL
        let new: URL
        let slideNumber: Int?
    }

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
                    if let earlier = note.earlierNote {
                        Text("“\(earlier.lastPathComponent)” is the note from before this PDF was renamed or moved.")
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        Button("Use That Note") { note.useEarlierNote() }
                            .buttonStyle(.borderedProminent)
                            .help("Renames the note to match the PDF")
                    } else if let url = note.url {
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
        .alert("The PDF was moved or renamed", isPresented: isLinkMoved, presenting: movedLink) { link in
            Button("Update Links") {
                note.updateLinks(to: link.old, with: link.new)
                reader.openLink(link.new, slideNumber: link.slideNumber)
            }
            Button("Only Open It") { reader.openLink(link.new, slideNumber: link.slideNumber) }
            Button("Cancel", role: .cancel) {}
        } message: { link in
            Text("“\(link.old.lastPathComponent)” is now “\(link.new.lastPathComponent)” in “\(link.new.deletingLastPathComponent().lastPathComponent)”. Folio can update every link to it in this note.")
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
            Button("Paste Answer", systemImage: "doc.on.clipboard") { note.pasting = .answer }
                .controlSize(.small)
                .help("Add the answer you copied from your AI chat, with links to its slides (⇧⌘V)")
            Button("Link to Slide \(reader.pageIndex + 1)", systemImage: "link") { note.insertLink(to: reader) }
                .controlSize(.small)
                .help("Insert a link to the current slide (⌘L)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private func openLink(_ address: String) {
        guard let noteFolder = note.folder else { return }
        if let target = SlideLink.target(of: address, noteFolder: noteFolder) {
            if FileManager.default.fileExists(atPath: target.pdf.path) {
                reader.openLink(target.pdf, slideNumber: target.slideNumber)
            } else if let new = reader.memory.locate(target.pdf.path) ?? folder.find(target.pdf.lastPathComponent) {
                movedLink = MovedLink(old: target.pdf, new: new, slideNumber: target.slideNumber)
            } else {
                note.errorMessage = "“\(target.pdf.lastPathComponent)” could not be found."
            }
        } else if let url = URL(string: address), ["http", "https"].contains(url.scheme?.lowercased()) {
            NSWorkspace.shared.open(url)
        }
    }

    private var isLinkMoved: Binding<Bool> {
        Binding { movedLink != nil } set: { if !$0 { movedLink = nil } }
    }

    private var hasError: Binding<Bool> {
        Binding { note.errorMessage != nil } set: { if !$0 { note.errorMessage = nil } }
    }
}
