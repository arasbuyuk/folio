import SwiftUI

/// The left column: page thumbnails or the lectures folder.
struct SidebarView: View {
    enum Tab: String { case slides, folder }

    let reader: ReaderModel
    let folder: FolderModel
    /// `@AppStorage` remembers the value between launches.
    @AppStorage("sidebarTab") private var tab = Tab.slides

    var body: some View {
        Group {
            switch tab {
            case .slides:
                ThumbnailsView(pdfView: reader.pdfView)
            case .folder:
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
