import AppKit

/// The lectures folder shown in the sidebar. It is an ordinary folder on disk:
/// Folio lists it, and changes a name in it only when asked to.
@Observable
final class FolderModel {
    private(set) var root: URL?
    /// Goes up when the folder should be read again. Views that list files
    /// read it, so SwiftUI redraws them when it changes.
    private(set) var version = 0

    /// The PDF or folder whose new name is being asked for.
    var renaming: FolderItem?
    /// The paths of the folders that are open in the list.
    var expanded: Set<String> = []

    private static let rootKey = "folderPath"

    init() {
        if let path = UserDefaults.standard.string(forKey: Self.rootKey) {
            root = URL(filePath: path, directoryHint: .isDirectory)
        }
    }

    func showChoosePanel() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Choose"
        panel.message = "Choose the folder that holds your lectures."
        if panel.runModal() == .OK, let url = panel.url {
            root = url
            UserDefaults.standard.set(url.path, forKey: Self.rootKey)
        }
    }

    func refresh() { version += 1 }

    func didRename(_ rename: Rename) {
        expanded = Set(expanded.map(rename.path))
        refresh()
    }

    /// Every note in the lectures folder.
    var notes: [URL] { root.map { Self.files(in: $0, extensions: ["md"]) } ?? [] }

    /// Every file with one of these extensions in the folder and the folders
    /// inside it.
    nonisolated static func files(in root: URL, extensions: Set<String>) -> [URL] {
        let walker = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles, .skipsPackageDescendants])
        return (walker?.compactMap { $0 as? URL } ?? []).filter { extensions.contains($0.pathExtension.lowercased()) }
    }

    /// A PDF anywhere in the folder, by its file name.
    func find(_ name: String) -> URL? {
        guard let root else { return nil }
        return Self.files(in: root, extensions: ["pdf"]).first { $0.lastPathComponent == name }
    }

    /// The folders and PDFs directly inside `folder`, or nil if it can't be
    /// read, for example because it was moved. Reading one level at a time
    /// keeps large folders fast.
    func items(in folder: URL) -> [FolderItem]? {
        _ = version
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey],
            options: .skipsHiddenFiles
        ) else { return nil }

        return urls.compactMap { url in
            let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
            // A "package" is a folder that Finder shows as one file, like an app.
            let isFolder = values?.isDirectory == true && values?.isPackage != true
            guard isFolder || url.pathExtension.lowercased() == "pdf" else { return nil }
            return FolderItem(url: url, isFolder: isFolder)
        }
        .sorted { a, b in
            if a.isFolder != b.isFolder { return a.isFolder }
            // Finder's order, where "Lecture 2" comes before "Lecture 10".
            return a.url.lastPathComponent.localizedStandardCompare(b.url.lastPathComponent) == .orderedAscending
        }
    }
}

struct FolderItem: Identifiable {
    let url: URL
    let isFolder: Bool
    var id: String { url.path }
    /// The name people see, without ".pdf".
    var name: String { (isFolder ? url : url.deletingPathExtension()).lastPathComponent }
}
