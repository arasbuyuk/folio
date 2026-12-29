import SwiftUI

struct TrayView: View {
    @Bindable var tray: TrayModel
    let onShow: (Slide) -> Void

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
        .alert("Copying failed", isPresented: hasError) {
            Button("OK") {}
        } message: {
            Text(tray.errorMessage ?? "")
        }
    }

    private var hasError: Binding<Bool> {
        Binding { tray.errorMessage != nil } set: { if !$0 { tray.errorMessage = nil } }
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

    private var footer: some View {
        HStack {
            Button("Clear") { tray.clear() }
            Spacer()
            Button(tray.justCopied ? "Copied" : "Copy All") { tray.copyAll() }
                .buttonStyle(.borderedProminent)
                .help("Copy all slides as PNG files (⇧⌘C)")
        }
        .disabled(tray.slides.isEmpty)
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
            Button("Slide \(slide.number)", action: onShow)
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
