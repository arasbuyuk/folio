import PDFKit
import SwiftUI

struct ContentView: View {
    /// `@Bindable` lets controls such as the search field write to the model.
    @Bindable var reader: ReaderModel

    var body: some View {
        NavigationSplitView {
            ThumbnailsView(pdfView: reader.pdfView)
                .navigationSplitViewColumnWidth(min: 150, ideal: 190, max: 280)
        } detail: {
            PDFReaderView(pdfView: reader.pdfView)
                .overlay {
                    if reader.document == nil { emptyState }
                }
        }
        .navigationTitle(reader.title)
        .navigationSubtitle(subtitle)
        .toolbar { toolbar }
        .searchable(text: $reader.searchText, isPresented: $reader.isSearching, prompt: "Search slides")
        .onSubmit(of: .search) { reader.showNextMatch() }
        // Restarts on every keystroke, so the search runs once typing pauses.
        .task(id: reader.searchText) {
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled { reader.search() }
        }
        .onChange(of: reader.isSearching) { _, isSearching in
            if !isSearching { reader.focusPDF() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .PDFViewPageChanged, object: reader.pdfView)) { _ in
            reader.pageDidChange()
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first(where: { $0.pathExtension.lowercased() == "pdf" }) else { return false }
            reader.open(url)
            return true
        }
        .alert("Something went wrong", isPresented: hasError) {
            Button("OK") {}
        } message: {
            Text(reader.errorMessage ?? "")
        }
        .frame(minWidth: 900, minHeight: 560)
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No PDF open", systemImage: "doc.richtext")
        } description: {
            Text("Drag a PDF here, or open one.")
        } actions: {
            Button("Open PDF…") { reader.showOpenPanel() }
        }
    }

    private var subtitle: String {
        guard let document = reader.document else { return "" }
        let page = "Slide \(reader.pageIndex + 1) of \(document.pageCount)"
        guard !reader.matches.isEmpty else { return page }
        return page + ", match \(reader.matchIndex + 1) of \(reader.matches.count)"
    }

    private var hasError: Binding<Bool> {
        Binding { reader.errorMessage != nil } set: { if !$0 { reader.errorMessage = nil } }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItemGroup {
            Button("Zoom Out", systemImage: "minus.magnifyingglass") { reader.zoomOut() }
            Button("Zoom In", systemImage: "plus.magnifyingglass") { reader.zoomIn() }
        }
    }
}
