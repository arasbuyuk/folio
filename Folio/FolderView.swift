import SwiftUI

/// The folder tree. Clicking a PDF opens it.
struct FolderView: View {
    let folder: FolderModel
    let openPath: String?
    let onOpen: (URL) -> Void

    var body: some View {
        if let root = folder.root {
            if let items = folder.items(in: root) {
                List(selection: selection) {
                    Section {
                        FolderRows(folder: folder, items: items)
                    } header: {
                        header(root)
                    }
                }
                .overlay {
                    if items.isEmpty {
                        ContentUnavailableView("No PDFs here", systemImage: "folder")
                    }
                }
            } else {
                chooser("Folder not found", "“\(root.lastPathComponent)” was moved or can't be read.")
            }
        } else {
            chooser("No folder chosen", "Choose the folder that holds your lectures.")
        }
    }

    private func header(_ root: URL) -> some View {
        HStack {
            Text(root.lastPathComponent).lineLimit(1)
            Spacer()
            Button("Choose Another Folder", systemImage: "folder.badge.gearshape") { folder.showChoosePanel() }
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .help("Choose another folder")
        }
        .padding(.trailing, 8)
    }

    private func chooser(_ title: String, _ text: String) -> some View {
        ContentUnavailableView {
            Label(title, systemImage: "folder")
        } description: {
            Text(text)
        } actions: {
            Button("Choose Folder…") { folder.showChoosePanel() }
        }
    }

    /// The highlighted row is always the open PDF; choosing a row opens it.
    private var selection: Binding<String?> {
        Binding { openPath } set: { path in
            if let path, path != openPath { onOpen(URL(filePath: path)) }
        }
    }
}

/// One level of the tree. An opened folder shows another `FolderRows` inside
/// itself, which is what makes the tree as deep as the folders on disk.
private struct FolderRows: View {
    let folder: FolderModel
    let items: [FolderItem]

    var body: some View {
        ForEach(items) { item in
            if item.isFolder {
                SubfolderRow(folder: folder, item: item)
            } else {
                Label(item.url.deletingPathExtension().lastPathComponent, systemImage: "doc.richtext")
                    .lineLimit(1)
                    .help(item.url.lastPathComponent)
                    .tag(item.id)
            }
        }
    }
}

private struct SubfolderRow: View {
    let folder: FolderModel
    let item: FolderItem
    @State private var isExpanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            // Read the subfolder only once it is opened.
            if isExpanded {
                FolderRows(folder: folder, items: folder.items(in: item.url) ?? [])
            }
        } label: {
            Label(item.url.lastPathComponent, systemImage: "folder")
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
                .onTapGesture { withAnimation { isExpanded.toggle() } }
                // On the label only: on the whole group, it would also stop
                // the PDFs inside from being chosen.
                .selectionDisabled()
        }
    }
}
