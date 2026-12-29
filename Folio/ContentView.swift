import PDFKit
import SwiftUI

struct ContentView: View {
    /// `@Bindable` lets controls such as the search field write to the model.
    @Bindable var reader: ReaderModel
    let tray: TrayModel
    let folder: FolderModel
    @State private var isTrayShown = true
    @State private var keys = KeyListener()

    var body: some View {
        NavigationSplitView {
            SidebarView(reader: reader, folder: folder)
                .navigationSplitViewColumnWidth(min: 170, ideal: 210, max: 400)
        } detail: {
            PDFReaderView(pdfView: reader.pdfView)
                .overlay {
                    if reader.document == nil { emptyState }
                }
        }
        .inspector(isPresented: $isTrayShown) {
            TrayView(tray: tray)
                .inspectorColumnWidth(min: 170, ideal: 210, max: 320)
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
        // Files may have changed in Finder while another app was in front.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            folder.refresh()
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first(where: { $0.pathExtension.lowercased() == "pdf" }) else { return false }
            reader.open(url)
            return true
        }
        .onAppear {
            keys.start(for: reader.pdfView,
                       onAddSlide: addCurrentSlide,
                       onPreviousSlide: reader.showPreviousSlide,
                       onNextSlide: reader.showNextSlide)
        }
        .alert("Something went wrong", isPresented: hasError) {
            Button("OK") {}
        } message: {
            Text(reader.errorMessage ?? "")
        }
        .frame(minWidth: 900, minHeight: 560)
    }

    private func addCurrentSlide() {
        guard let slide = reader.currentSlide else { return }
        tray.add(slide)
        isTrayShown = true
    }

    private var isCurrentSlideInTray: Bool {
        guard let id = reader.currentSlideID else { return false }
        return tray.contains(id)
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
        if reader.hasNoMatches { return page + ", no matches" }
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
        ToolbarItemGroup {
            Button(action: addCurrentSlide) {
                Label(isCurrentSlideInTray ? "In Tray" : "Add Slide",
                      systemImage: isCurrentSlideInTray ? "checkmark" : "plus")
                    .labelStyle(.titleAndIcon)
            }
            .disabled(reader.document == nil || isCurrentSlideInTray)
            .help("Add the current slide to the tray (S)")

            Button("Show or Hide Tray", systemImage: "sidebar.trailing") { isTrayShown.toggle() }
        }
    }
}
