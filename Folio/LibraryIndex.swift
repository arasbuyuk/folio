import Foundation

/// The text of every PDF and note in the lectures folder, for searching all of
/// them at once. Each file is read once, and again only after it changes.
@Observable
final class LibraryIndex {
    var query = ""
    private(set) var groups: [SearchGroup] = []
    /// The query that `groups` answers.
    private(set) var answeredQuery = ""
    /// What is being read, such as "Reading pictures of slides, 40 left".
    private(set) var progress: String?
    /// Goes up when Cmd+Shift+F asks for the search field.
    private(set) var focusRequests = 0
    /// Goes up when the text of a file changes.
    private(set) var version = 0

    @ObservationIgnored private(set) var files: [String: IndexedFile] = [:]
    private var root: URL?
    private var updateTask: Task<Void, Never>?
    /// The index is only a copy, so it lives in Caches: macOS may delete it, and
    /// Folio then reads the files again.
    private let storage: URL

    init(storage: URL = URL.cachesDirectory.appending(path: Bundle.main.bundleIdentifier ?? "Folio").appending(path: "index.json")) {
        self.storage = storage
        if let data = try? Data(contentsOf: storage),
           let saved = try? JSONDecoder().decode([String: IndexedFile].self, from: data) {
            files = saved
        }
    }

    func requestFocus() { focusRequests += 1 }

    /// Reads whatever is new or changed in the folder.
    func update(root: URL?) {
        self.root = root
        updateTask?.cancel()
        updateTask = Task { await readFolder() }
    }

    /// Call after Folio renames a PDF or folder. Files keep the text already
    /// read from them, because reading pictures of slides again takes long.
    func didRename(_ rename: Rename) {
        updateTask?.cancel()
        files = Dictionary(files.values.map { file in
            var file = file
            file.path = rename.path(file.path)
            return (file.path, file)
        }, uniquingKeysWith: { first, _ in first })
        save()
        update(root: root)
    }

    func waitUntilUpdated() async { await updateTask?.value }

    private func readFolder() async {
        progress = nil
        guard let root else { return }
        let found = await TextReader.files(in: root)
        if Task.isCancelled { return }

        let paths = Set(found.keys.map(\.path))
        let gone = files.keys.filter { !paths.contains($0) }
        for path in gone { files[path] = nil }
        let changed = found.filter { files[$0.key.path]?.date != $0.value }

        for (position, (url, date)) in changed.enumerated() {
            progress = "Reading files, \(changed.count - position) left"
            let file = await TextReader.read(url, date: date)
            if Task.isCancelled { return }
            files[url.path] = file
        }
        progress = nil
        if !changed.isEmpty || !gone.isEmpty { save() }
        await recognizePictures()
    }

    private func recognizePictures() async {
        var left = files.values.reduce(0) { $0 + $1.unreadPages.count }
        for path in files.keys.sorted() {
            guard let unread = files[path]?.unreadPages, !unread.isEmpty else { continue }
            for index in unread {
                progress = "Reading pictures of slides, \(left) left"
                let text = await TextReader.recognizeText(in: URL(filePath: path), pageIndex: index)
                if Task.isCancelled { return }
                files[path]?.pages[index] += "\n" + text
                files[path]?.unreadPages.removeAll { $0 == index }
                left -= 1
            }
            save()
        }
        progress = nil
    }

    private func save() {
        version += 1
        try? FileManager.default.createDirectory(at: storage.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(files).write(to: storage, options: .atomic)
    }

    func search() async {
        let query = query, files = Array(files.values)
        let found = await Task.detached { TextSearch.search(query, in: files) }.value
        guard !Task.isCancelled else { return }
        groups = found
        answeredQuery = query.trimmingCharacters(in: .whitespaces)
    }
}
