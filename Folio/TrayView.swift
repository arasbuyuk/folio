import SwiftUI

struct TrayView: View {
    @Bindable var tray: TrayModel
    let prompts: PromptStore
    /// The open lecture's note, for prompts that include it.
    let note: NoteModel
    let onShow: (Slide) -> Void
    /// The name of the prompt last copied together with the tray.
    @AppStorage("promptWithTray") private var promptWithTray = ""

    var body: some View {
        ScrollViewReader { proxy in
            List {
                ForEach(tray.slides) { slide in
                    TraySlideView(slide: slide, thumbnail: tray.thumbnail(of: slide),
                                  onShow: { onShow(slide) }, onRemove: { tray.remove(slide) })
                        .listRowSeparator(.hidden)
                        .contextMenu { menu(for: slide) }
                }
                // Makes the rows draggable.
                .onMove(perform: tray.move)
            }
            .scrollContentBackground(.hidden)
            .onChange(of: tray.slides.count) { old, new in
                if new > old, let last = tray.slides.last {
                    withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }
        }
        .overlay {
            if tray.slides.isEmpty {
                ContentUnavailableView("Tray is empty", systemImage: "tray",
                                       description: Text("Press S to add the current slide."))
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { footer }
    }

    @ViewBuilder private func menu(for slide: Slide) -> some View {
        let index = tray.slides.firstIndex(of: slide) ?? 0
        Button("Show in Lecture") { onShow(slide) }
        Divider()
        Button("Move Up") { tray.move(from: [index], to: index - 1) }
            .disabled(index == 0)
        // The destination counts positions before the row is taken out.
        Button("Move Down") { tray.move(from: [index], to: index + 2) }
            .disabled(index == tray.slides.count - 1)
        Divider()
        Button("Remove") { tray.remove(slide) }
    }

    /// Clicking copies the tray with the prompt named on the button. The arrow
    /// offers the others, and the one chosen there stays on the button.
    @ViewBuilder private var copyWithPrompt: some View {
        if let current = prompts.prompts.first(where: { $0.title == promptWithTray }) ?? prompts.prompts.first {
            Menu(tray.justCopied == .slidesAndPrompt ? "Copied" : "Tray + \(current.title)") {
                ForEach(prompts.prompts) { prompt in
                    Button(prompt.title) { copyTray(with: prompt) }
                }
            } primaryAction: {
                copyTray(with: current)
            }
            .menuStyle(.button)
            .disabled(tray.slides.isEmpty)
            .help("Copy all slides together with “\(current.title)”, for one paste into your AI chat. The arrow offers your other prompts.")
        }
    }

    private func copyTray(with prompt: Prompt) {
        promptWithTray = prompt.title
        tray.copyAll(with: prompt.filledIn(note: note.text))
    }

    private var footer: some View {
        VStack(spacing: 8) {
            if let hint = tray.hint {
                Text(hint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            copyWithPrompt
            Menu("Copy a Prompt") {
                ForEach(prompts.prompts) { prompt in
                    Button(prompt.title) { prompts.copy(prompt, note: note.text) }
                }
                Divider()
                Button("Add Prompt…") { prompts.startEditing(addingNew: true) }
                Button("Edit Prompts…") { prompts.startEditing() }
            }
            .help("Paste the slides into your AI chat first, then the prompt")
            HStack {
                Button("Clear") { tray.clear() }
                Spacer()
                Menu(tray.justCopied == .slides ? "Copied" : "Copy All") {
                    Button("As Separate Images") { tray.copyAll() }
                    Button("As One PDF") { tray.copyAll(asPDF: true) }
                } primaryAction: {
                    tray.copyAll()
                }
                .menuStyle(.button)
                .buttonStyle(.borderedProminent)
                .fixedSize()
                .help("Copy all slides as images (⇧⌘C) or as one PDF (⌥⌘C)")
            }
            .disabled(tray.slides.isEmpty)
        }
        .padding(12)
        .background(.bar)
    }
}

private struct TraySlideView: View {
    let slide: Slide
    /// Nil if the PDF can't be read any more.
    let thumbnail: NSImage?
    let onShow: () -> Void
    let onRemove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            picture
                .clipShape(.rect(cornerRadius: 4))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(.separator))
                .overlay(alignment: .topTrailing) {
                    Button("Remove slide \(slide.number)", systemImage: "xmark.circle.fill", action: onRemove)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.plain)
                        .font(.title3)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .black.opacity(0.6))
                        .padding(5)
                        .help("Remove from tray")
                }
            Button(slide.area == nil ? "Slide \(slide.number)" : "Part of slide \(slide.number)", action: onShow)
                .buttonStyle(.link)
                .font(.callout)
                .help("Show this slide in its lecture")
            Text(slide.lectureName)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.vertical, 5)
    }

    @ViewBuilder private var picture: some View {
        if let thumbnail {
            Image(nsImage: thumbnail).resizable().scaledToFit()
        } else {
            Label("PDF not found", systemImage: "questionmark.folder")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 80)
                .background(.quaternary)
        }
    }
}
