import SwiftUI

/// Every highlight in the open PDF. Clicking one shows its slide.
struct HighlightsView: View {
    let reader: ReaderModel
    let note: NoteModel
    let onAddToNote: (String) -> Void
    @State private var items: [HighlightItem] = []

    private struct Trigger: Equatable {
        let path: String?
        let changes: Int
    }

    var body: some View {
        List(items) { item in
            Button { reader.goToSlide(item.slideNumber) } label: { row(item) }
                .buttonStyle(.plain)
        }
        .overlay {
            if items.isEmpty {
                ContentUnavailableView("No highlights", systemImage: "highlighter",
                                       description: Text("Select text on a slide and press 1, 2 or 3."))
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack {
                Button("Copy") { copy() }
                    .help("Copy the highlights as Markdown")
                Spacer()
                Button("Add to Note") { onAddToNote(markdown) }
                    .disabled(!note.exists)
                    .help(note.exists ? "Add the highlights to the end of the note" : "Start a note for this PDF first")
            }
            .disabled(items.isEmpty)
            .padding(8)
            .background(.bar)
        }
        .task(id: Trigger(path: reader.document?.documentURL?.path, changes: reader.highlightChanges)) {
            items = reader.document.map(Highlighter.items) ?? []
        }
    }

    private func row(_ item: HighlightItem) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Circle()
                .fill(Color(nsColor: item.color.color))
                .frame(width: 9, height: 9)
                .help(item.color.name)
            VStack(alignment: .leading, spacing: 1) {
                Text("Slide \(item.slideNumber)").font(.caption).foregroundStyle(.secondary)
                Text(item.text).lineLimit(4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }

    private var markdown: String {
        guard let pdf = reader.document?.documentURL else { return "" }
        return HighlightItem.markdown(items, pdf: pdf)
    }

    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown, forType: .string)
    }
}
