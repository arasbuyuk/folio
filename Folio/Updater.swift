import AppKit

/// Swaps in a newer Folio. It waits in a folder on this Mac, where either
/// `OnlineUpdates` or `scripts/install.sh` puts it.
@Observable
final class Updater {
    private let app: URL
    private let update: URL
    private let online: OnlineUpdates?
    private let defaults: UserDefaults
    private static let seenKey = "seenUpdate"
    /// Set while a newer version waits.
    private(set) var isReady = false
    /// True until the person has seen the message about the waiting version.
    private(set) var isNews = false
    private(set) var waitingVersion = ""
    /// The answer to "Check for Updates…".
    var message: String?

    init(app: URL, update: URL = URL.applicationSupportDirectory.appending(path: "Folio/Update.noindex/Folio.app"),
         online: OnlineUpdates? = .standard, defaults: UserDefaults = .standard) {
        self.app = app
        self.update = update
        self.online = online
        self.defaults = defaults
    }

    /// Nil for a copy started from Xcode, which must not replace itself, and
    /// for one started from the download, which can't be replaced.
    static let forInstalledApp: Updater? = {
        let app = Bundle.main.bundleURL
        let folders = [URL.applicationDirectory, URL.homeDirectory.appending(path: "Applications")].map(\.path)
        return folders.contains(app.deletingLastPathComponent().path) ? Updater(app: app) : nil
    }()

    /// Notices a version that waits on this Mac.
    func check() {
        let waiting = AppInfo(of: update)
        let isNowReady = waiting != nil && waiting?.identifier == AppInfo(of: app)?.identifier
        // Setting it redraws the window, so only do that for a change.
        if isReady != isNowReady { isReady = isNowReady }
        if isNowReady, waitingVersion != waiting?.version { waitingVersion = waiting?.version ?? "" }
        let isNowNews = isNowReady && defaults.string(forKey: Self.seenKey) != waitingID
        if isNews != isNowNews { isNews = isNowNews }
    }

    var newsTitle: String {
        // Versions made on this Mac between two releases share a number.
        waitingVersion == AppInfo(of: app)?.version ? "A new version of Folio is ready" : "Folio \(waitingVersion) is ready"
    }

    /// The date too, for the same reason.
    private var waitingID: String {
        let file = update.appending(path: "Contents/Info.plist").path
        let date = (try? FileManager.default.attributesOfItem(atPath: file))?[.modificationDate] as? Date
        return "\(waitingVersion) \(date?.timeIntervalSince1970 ?? 0)"
    }

    /// The message is shown once for each version. The button stays.
    func didSeeNews() {
        defaults.set(waitingID, forKey: Self.seenKey)
        isNews = false
    }

    /// Looks for a newer version online, and returns false if that failed.
    /// Without `isAsked` it stays silent and waits for an internet connection,
    /// because being offline is no reason to disturb anybody.
    @discardableResult
    func checkOnline(isAsked: Bool = false) async -> Bool {
        guard let online, let current = AppInfo(of: app) else { return true }
        check()
        // A version that waits already counts, so it isn't downloaded twice.
        let newest = isReady ? AppInfo(of: update)?.version ?? current.version : current.version
        do {
            _ = try await online.download(newerThan: newest, identifier: current.identifier, to: update, waitsForInternet: !isAsked)
            check()
            if isAsked {
                message = isReady ? "A new version is ready. Click Update at the top of the window to install it."
                    : "You have the newest version, \(current.version)."
            }
            return true
        } catch {
            if isAsked { message = error.localizedDescription }
            return false
        }
    }

    /// Puts the new version where this one is. That is safe while Folio runs,
    /// as long as it quits right afterwards. If it fails, this version stays.
    func install() throws {
        _ = try FileManager.default.replaceItemAt(app, withItemAt: update, options: .usingNewMetadataOnly)
        isReady = false
        isNews = false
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
}
