import SwiftUI

/// The left column: page thumbnails, the lectures folder, search, or highlights.
struct SidebarView: View {
    enum Tab: String { case slides, folder, search, highlights }

    let reader: ReaderModel
    let folder: FolderModel
    let index: LibraryIndex
    let note: NoteModel
    let onOpenResult: (SearchResult) -> Void
    let onAddToNote: (String) -> Void
    /// `@AppStorage` remembers the value between launches.
    @AppStorage("sidebarTab") private var tab = Tab.slides

    var body: some View {
        ZStack {
            // Hidden rather than removed: a new thumbnail list would start at
            // the top instead of at the current slide.
            ThumbnailsView(pdfView: reader.pdfView)
                .opacity(tab == .slides ? 1 : 0)
                .allowsHitTesting(tab == .slides)
            if tab == .folder {
                FolderView(folder: folder, openPath: reader.document?.documentURL?.path) { reader.open($0) }
            }
            if tab == .search {
                SearchView(index: index, folder: folder, onOpen: onOpenResult)
            }
            if tab == .highlights {
                HighlightsView(reader: reader, note: note, onAddToNote: onAddToNote)
            }
        }
        .frame(maxHeight: .infinity)
        .safeAreaInset(edge: .top, spacing: 0) {
            Picker("Sidebar", selection: $tab) {
                Label("Slides", systemImage: "rectangle.grid.1x2").tag(Tab.slides).help("Slides")
                Label("Folder", systemImage: "folder").tag(Tab.folder).help("Lectures folder")
                Label("Search", systemImage: "magnifyingglass").tag(Tab.search).help("Search all lectures (⇧⌘F)")
                Label("Highlights", systemImage: "highlighter").tag(Tab.highlights).help("Highlights")
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .labelStyle(.iconOnly)
            .padding(8)
        }
    }
}
