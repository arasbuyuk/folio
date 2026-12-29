import SwiftUI

struct TrayView: View {
    @Bindable var tray: TrayModel

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 14) {
                    ForEach(tray.slides) { slide in
                        TraySlideView(slide: slide) { tray.remove(slide) }
                    }
                }
                .padding(12)
            }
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
    let onRemove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(nsImage: slide.thumbnail)
                .resizable()
                .scaledToFit()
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
            Text("Slide \(slide.number)").font(.callout)
            Text(slide.lectureName)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }
}
