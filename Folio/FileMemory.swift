import Foundation

/// Remembers each PDF you open: the last slide, when you opened it, and where
/// the file is now, even after it is renamed or moved.
///
/// It follows files with a "bookmark", a small piece of data macOS makes for a
/// file, which still leads to it after a rename.
@Observable
final class FileMemory {
    private struct Record: Codable {
        var pageIndex = 0
        var lastOpened = Date.now
        var bookmark: Data?
        /// Paths the file had before it was renamed or moved.
        var formerPaths: [String]?
    }

    /// By file path.
    private var records: [String: Record] = [:]
    private let defaults: UserDefaults
    private static let key = "openedPDFs"
    private static let limit = 300

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key) {
            records = (try? JSONDecoder().decode([String: Record].self, from: data)) ?? [:]
        } else {
            // Older versions of Folio kept only the last slide.
            let pages = defaults.dictionary(forKey: "lastPages") as? [String: Int] ?? [:]
            records = pages.mapValues { Record(pageIndex: $0, lastOpened: .distantPast) }
        }
    }

    /// Call when a PDF opens.
    func didOpen(_ url: URL) {
        let oldPath = records[url.path] == nil ? previousPath(of: url) : nil
        var record = records[oldPath ?? url.path] ?? Record()
        if let oldPath {
            records[oldPath] = nil
            record.formerPaths = [oldPath] + (record.formerPaths ?? [])
        }
        record.lastOpened = .now
        record.bookmark = try? url.bookmarkData()
        records[url.path] = record
        removeOldest()
        save()
    }

    /// Where a PDF was before it was renamed or moved, newest first.
    func formerPaths(of url: URL) -> [String] { records[url.path]?.formerPaths ?? [] }

    /// Call after Folio replaces the file, because a bookmark follows one
    /// particular file and not its name.
    func didReplaceFile(at url: URL) {
        records[url.path]?.bookmark = try? url.bookmarkData()
        save()
    }

    /// Call after Folio renames a PDF or a folder with PDFs in it.
    func didRename(_ rename: Rename) {
        for (path, record) in records where rename.path(path) != path {
            var record = record
            let newPath = rename.path(path)
            record.formerPaths = [path] + (record.formerPaths ?? [])
            record.bookmark = (try? URL(filePath: newPath).bookmarkData()) ?? record.bookmark
            records[path] = nil
            records[newPath] = record
        }
        save()
    }

    func pageIndex(for url: URL) -> Int? { records[url.path]?.pageIndex }

    func setPageIndex(_ index: Int, for url: URL) {
        guard let record = records[url.path], record.pageIndex != index else { return }
        records[url.path]?.pageIndex = index
        save()
    }

    /// Where a PDF is now: at `path`, or wherever it was moved. Nil if it can't
    /// be found.
    func locate(_ path: String) -> URL? {
        if FileManager.default.fileExists(atPath: path) { return URL(filePath: path) }
        // Folio may have opened the PDF under its new name already.
        let record = records[path] ?? records.values.first { $0.formerPaths?.contains(path) == true }
        guard let bookmark = record?.bookmark else { return nil }
        var isStale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: [.withoutUI, .withoutMounting], bookmarkDataIsStale: &isStale),
              FileManager.default.fileExists(atPath: url.path),
              // A PDF in the Trash was thrown away, not moved.
              !url.pathComponents.contains(".Trash")
        else { return nil }
        return url
    }

    /// Recently opened PDFs that still exist, newest first.
    var recent: [URL] {
        records.filter { $0.value.lastOpened > .distantPast }
            .sorted { $0.value.lastOpened > $1.value.lastOpened }
            .prefix(10)
            .compactMap { locate($0.key) }
    }

    private func previousPath(of url: URL) -> String? {
        // One folder can have two paths, through a symbolic link.
        let newPath = url.resolvingSymlinksInPath().path
        return records.keys.first { path in
            !FileManager.default.fileExists(atPath: path) && locate(path)?.resolvingSymlinksInPath().path == newPath
        }
    }

    private func removeOldest() {
        guard records.count > Self.limit else { return }
        let oldest = records.sorted { $0.value.lastOpened < $1.value.lastOpened }.prefix(records.count - Self.limit)
        for (path, _) in oldest { records[path] = nil }
    }

    private func save() {
        defaults.set(try? JSONEncoder().encode(records), forKey: Self.key)
    }
}
