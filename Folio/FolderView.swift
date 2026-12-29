import SwiftUI

/// The folder tree. Clicking a PDF opens it.
struct FolderView: View {
    let folder: FolderModel
    let openPath: String?
    let onOpen: (URL) -> Void
    @Environment(PracticeModel.self) private var practice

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
            if let exam = practice.examText(ofFolder: root) {
                Text(exam).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Button("Choose Another Folder", systemImage: "folder.badge.gearshape") { folder.showChoosePanel() }
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .help("Choose another folder")
        }
        .padding(.trailing, 8)
        .contextMenu { FolderMenu(folder: root) }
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
                Label(item.name, systemImage: "doc.richtext")
                    .lineLimit(1)
                    .help(item.url.lastPathComponent)
                    .contextMenu { RenameButton(folder: folder, item: item) }
                    .tag(item.id)
            }
        }
    }
}

private struct SubfolderRow: View {
    let folder: FolderModel
    let item: FolderItem
    @Environment(PracticeModel.self) private var practice

    private var isExpanded: Bool { folder.expanded.contains(item.id) }

    private func setExpanded(_ isExpanded: Bool) {
        if isExpanded { folder.expanded.insert(item.id) } else { folder.expanded.remove(item.id) }
    }

    var body: some View {
        DisclosureGroup(isExpanded: Binding { isExpanded } set: { setExpanded($0) }) {
            // Read the subfolder only once it is opened.
            if isExpanded {
                FolderRows(folder: folder, items: folder.items(in: item.url) ?? [])
            }
        } label: {
            Label {
                VStack(alignment: .leading, spacing: 0) {
                    Text(item.url.lastPathComponent).lineLimit(1)
                    if let exam = practice.examText(ofFolder: item.url) {
                        Text(exam).font(.caption).foregroundStyle(.secondary)
                    }
                }
            } icon: {
                Image(systemName: "folder")
            }
            .contextMenu {
                RenameButton(folder: folder, item: item)
                FolderMenu(folder: item.url)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
            .onTapGesture { withAnimation { setExpanded(!isExpanded) } }
            // On the label only: on the whole group, it would also stop
            // the PDFs inside from being chosen.
            .selectionDisabled()
        }
    }
}

private struct RenameButton: View {
    let folder: FolderModel
    let item: FolderItem
    @Environment(PracticeModel.self) private var practice

    var body: some View {
        // The cards of a running practice still have the old names.
        Button("Rename…") { folder.renaming = item }.disabled(practice.isPracticing)
    }
}

private struct FolderMenu: View {
    let folder: URL
    @Environment(PracticeModel.self) private var practice
    @Environment(TrayModel.self) private var tray

    var body: some View {
        Button("Add Unclear Slides to Tray") { Task { await tray.addUnclear(inFolder: folder) } }
        Button("Exam Date…") { practice.examFolder = folder }
    }
}
