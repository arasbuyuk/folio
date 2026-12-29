import Foundation
import Testing

struct UpdaterTests {
    let folder: TestFolder
    let app: URL, update: URL
    let updater: Updater

    init() throws {
        folder = try TestFolder()
        app = folder.url.appending(path: "Applications/Folio.app")
        update = folder.url.appending(path: "Update.noindex/Folio.app")
        updater = Updater(app: app, update: update)
        try makeApp(at: app, version: "old")
    }

    private func makeApp(at url: URL, version: String, identifier: String = "local.folio.Folio") throws {
        let contents = url.appending(path: "Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        try (["CFBundleIdentifier": identifier] as NSDictionary).write(to: contents.appending(path: "Info.plist"))
        try Data(version.utf8).write(to: contents.appending(path: version))
    }

    private func files(in app: URL) throws -> Set<String> {
        Set(try FileManager.default.contentsOfDirectory(atPath: app.appending(path: "Contents").path))
    }

    @Test func replacesTheApp() throws {
        updater.check()
        #expect(!updater.isReady)

        try makeApp(at: update, version: "new")
        updater.check()
        #expect(updater.isReady)

        try updater.install()
        #expect(try files(in: app) == ["Info.plist", "new"])
        #expect(try FileManager.default.contentsOfDirectory(atPath: app.deletingLastPathComponent().path) == ["Folio.app"])
        updater.check()
        #expect(!updater.isReady)
    }

    @Test func ignoresAnotherApp() throws {
        try makeApp(at: update, version: "new", identifier: "com.example.Other")
        updater.check()
        #expect(!updater.isReady)
    }

    @Test func keepsTheOldVersionIfItFails() throws {
        #expect(throws: (any Error).self) { try updater.install() }
        #expect(try files(in: app) == ["Info.plist", "old"])
    }
}
