import CryptoKit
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
        updater = Updater(app: app, update: update, online: nil, defaults: folder.defaults)
        try makeApp(at: app, version: "old")
    }

    private func makeApp(at url: URL, version: String, identifier: String = "local.folio.Folio", number: String = "1.9") throws {
        let contents = url.appending(path: "Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        try (["CFBundleIdentifier": identifier, "CFBundleShortVersionString": number] as NSDictionary).write(to: contents.appending(path: "Info.plist"))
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

    @Test func announcesEachVersionOnce() throws {
        updater.check()
        #expect(!updater.isNews)
        try makeApp(at: update, version: "new", number: "2.0")
        updater.check()
        #expect(updater.isNews && updater.newsTitle == "Folio 2.0 is ready")
        updater.didSeeNews()
        updater.check()
        #expect(!updater.isNews && updater.isReady)
        // Also after a restart, until there is another version.
        let later = Updater(app: app, update: update, online: nil, defaults: folder.defaults)
        later.check()
        #expect(!later.isNews && later.isReady)
        try makeApp(at: update, version: "new", number: "2.1")
        later.check()
        #expect(later.isNews)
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

    // MARK: Online

    /// Puts a release into a folder that is laid out like the page on GitHub.
    private func publish(_ version: String, signedBy key: Curve25519.Signing.PrivateKey, minimumSystem: String = "15.0",
                         identifier: String = "local.folio.Folio", numberInApp: String? = nil) throws -> URL {
        let page = folder.url.appending(path: "releases")
        let source = folder.url.appending(path: "Source \(UUID())/Folio.app")
        try makeApp(at: source, version: "online", identifier: identifier, number: numberInApp ?? version)
        let latest = page.appending(path: "latest/download"), download = page.appending(path: "download/v\(version)")
        for folder in [latest, download] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        let zip = download.appending(path: "Folio.zip")
        try Process.run(URL(filePath: "/usr/bin/ditto"), arguments: ["-c", "-k", "--keepParent", source.path, zip.path]).waitUntilExit()
        let sha256 = SHA256.hash(data: try Data(contentsOf: zip)).map { String(format: "%02x", $0) }.joined()
        var release = OnlineUpdates.Release(version: version, minimumSystem: minimumSystem, sha256: sha256)
        release.signature = try key.signature(for: release.signedText)
        try JSONEncoder().encode(release).write(to: latest.appending(path: "release.json"))
        return page
    }

    @Test func downloadsAndInstallsAGenuineRelease() async throws {
        let key = Curve25519.Signing.PrivateKey()
        let online = OnlineUpdates(page: try publish("1.9", signedBy: key), key: key.publicKey)
        let updater = Updater(app: app, update: update, online: online, defaults: folder.defaults)
        #expect(await updater.checkOnline(isAsked: true))
        #expect(!updater.isReady && updater.message?.contains("newest version, 1.9") == true)

        _ = try publish("1.10", signedBy: key)
        await updater.checkOnline()
        #expect(updater.isReady)
        // Nothing but the update stays in its folder.
        #expect(try FileManager.default.contentsOfDirectory(atPath: update.deletingLastPathComponent().path) == ["Folio.app"])
        try updater.install()
        #expect(try files(in: app) == ["Info.plist", "online"])
        await updater.checkOnline()
        #expect(!updater.isReady)
    }

    @Test func refusesEverythingElse() async throws {
        let key = Curve25519.Signing.PrivateKey()
        func isRefused(_ page: URL) async -> Bool {
            let updater = Updater(app: app, update: update, online: OnlineUpdates(page: page, key: key.publicKey), defaults: folder.defaults)
            // Silent unless somebody asked.
            guard await !updater.checkOnline(), updater.message == nil else { return false }
            await updater.checkOnline(isAsked: true)
            return !updater.isReady && updater.message != nil && !FileManager.default.fileExists(atPath: update.path)
        }
        // Signed by somebody else.
        #expect(await isRefused(try publish("2.0", signedBy: .init())))
        // Another app, another version than promised, or too new for this Mac.
        #expect(await isRefused(try publish("2.0", signedBy: key, identifier: "com.example.Other")))
        #expect(await isRefused(try publish("2.0", signedBy: key, numberInApp: "1.0")))
        #expect(await isRefused(try publish("2.0", signedBy: key, minimumSystem: "99.0")))
        // Changed after signing.
        let page = try publish("2.0", signedBy: key)
        let zip = try FileHandle(forWritingTo: page.appending(path: "download/v2.0/Folio.zip"))
        try zip.seekToEnd()
        try zip.write(contentsOf: Data("x".utf8))
        try zip.close()
        #expect(await isRefused(page))
        #expect(await isRefused(folder.url.appending(path: "nothing here")))
    }
}
