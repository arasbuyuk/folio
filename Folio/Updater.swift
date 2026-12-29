import AppKit

/// Swaps in a newer Folio. `scripts/install.sh` leaves it in a folder on this
/// Mac when Folio is open; nothing is downloaded.
@Observable
final class Updater {
    private let app: URL
    private let update: URL
    private(set) var isReady = false

    init(app: URL, update: URL = URL.applicationSupportDirectory.appending(path: "Folio/Update.noindex/Folio.app")) {
        self.app = app
        self.update = update
    }

    /// Nil for a copy started from Xcode, which must not replace itself.
    static let forInstalledApp: Updater? = {
        let app = Bundle.main.bundleURL
        return app.deletingLastPathComponent().path == "/Applications" ? Updater(app: app) : nil
    }()

    func check() {
        let id = Self.identifier(of: update)
        let isNowReady = id != nil && id == Self.identifier(of: app)
        // Setting it redraws the window, so only do that for a change.
        if isReady != isNowReady { isReady = isNowReady }
    }

    /// Puts the new version where this one is. That is safe while Folio runs,
    /// as long as it quits right afterwards. If it fails, this version stays.
    func install() throws {
        _ = try FileManager.default.replaceItemAt(app, withItemAt: update, options: .usingNewMetadataOnly)
        isReady = false
    }

    /// Quits, and opens Folio again. An app can't start itself after quitting,
    /// so a small shell command waits for that and does it.
    func reopen() throws {
        let command = #"while kill -0 "$1" 2>/dev/null; do sleep 0.1; done; open "$2""#
        let shell = Process()
        shell.executableURL = URL(filePath: "/bin/sh")
        shell.arguments = ["-c", command, "sh", String(ProcessInfo.processInfo.processIdentifier), app.path]
        try shell.run()
        NSApp.terminate(nil)
    }

    /// Read from the file, because `Bundle` remembers what it read before.
    private static func identifier(of app: URL) -> String? {
        let info = try? NSDictionary(contentsOf: app.appending(path: "Contents/Info.plist"), error: ())
        return info?["CFBundleIdentifier"] as? String
    }
}
