import SwiftUI

/// The left column: page thumbnails or the lectures folder.
struct SidebarView: View {
    enum Tab: String { case slides, folder }

    let reader: ReaderModel
    let folder: FolderModel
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
        }
        .frame(maxHeight: .infinity)
        .safeAreaInset(edge: .top, spacing: 0) {
            Picker("Sidebar", selection: $tab) {
                Text("Slides").tag(Tab.slides)
                Text("Folder").tag(Tab.folder)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(8)
        }
    }
}
