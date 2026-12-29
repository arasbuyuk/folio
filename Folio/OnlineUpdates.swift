import CryptoKit
import Foundation

/// Finds and downloads new versions from a public GitHub page.
///
/// Every release is signed with a private key that only the maker of Folio has.
/// The app knows the matching public key, so it can tell a genuine version from
/// one that somebody else put there, but it can't sign one itself.
nonisolated struct OnlineUpdates: Sendable {
    /// `release.json`, which `scripts/release.sh` puts next to the download.
    struct Release: Codable {
        let version: String
        let minimumSystem: String
        /// A fingerprint of Folio.zip: any change to the file changes it.
        let sha256: String
        var signature = Data()

        /// What the signature vouches for.
        var signedText: Data { Data("Folio \(version)\n\(minimumSystem)\n\(sha256)".utf8) }
    }

    enum UpdateError: LocalizedError {
        case notGenuine, notReachable, needsNewerSystem(String)

        var errorDescription: String? {
            switch self {
            case .notGenuine: "The new version could not be verified, so it was not installed."
            case .notReachable: "The page with new versions could not be reached. Check your internet connection, or try again later."
            case .needsNewerSystem(let version): "The newest Folio needs macOS \(version) or later."
            }
        }
    }

    /// The "releases" page of the public repository.
    let page: URL
    let key: Curve25519.Signing.PublicKey

    /// Online updates are off while the key is empty. `scripts/sign.swift` makes
    /// Made by `scripts/sign.swift`. After the first release it must never change, or the copies that
    /// people have will refuse every later version.
    static let repository = "arasbuyuk/folio"
    static let publicKey = "KLbdjIRYb8F4rjXvizI6GNlH4HzgZaN2+/phccQGCwo="

    static let standard: OnlineUpdates? = {
        guard let page = URL(string: "https://github.com/\(repository)/releases"),
              let key = Data(base64Encoded: publicKey).flatMap({ try? Curve25519.Signing.PublicKey(rawRepresentation: $0) })
        else { return nil }
        return OnlineUpdates(page: page, key: key)
    }()

    /// Downloads the newest version to `destination` if it is newer than
    /// `version`. Returns whether it did. Without an internet connection it
    /// fails, or goes on by itself once there is one.
    func download(newerThan version: String, identifier: String, to destination: URL, waitsForInternet: Bool = false) async throws -> Bool {
        let settings = URLSessionConfiguration.ephemeral
        settings.waitsForConnectivity = waitsForInternet
        let session = URLSession(configuration: settings)
        defer { session.finishTasksAndInvalidate() }

        let release = try JSONDecoder().decode(Release.self, from: await load(page.appending(path: "latest/download/release.json"), with: session))
        guard key.isValidSignature(release.signature, for: release.signedText) else { throw UpdateError.notGenuine }
        guard Self.isVersion(release.version, newerThan: version) else { return false }
        let system = ProcessInfo.processInfo.operatingSystemVersion
        guard !Self.isVersion(release.minimumSystem, newerThan: "\(system.majorVersion).\(system.minorVersion).\(system.patchVersion)") else {
            throw UpdateError.needsNewerSystem(release.minimumSystem)
        }

        let zip = try await load(page.appending(path: "download/v\(release.version)/Folio.zip"), with: session)
        guard SHA256.hash(data: zip).map({ String(format: "%02x", $0) }).joined() == release.sha256 else { throw UpdateError.notGenuine }

        // Unpacked beside its destination, so that a half-finished copy is
        // never mistaken for an update.
        let files = FileManager.default
        let folder = destination.deletingLastPathComponent().appending(path: UUID().uuidString)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: folder) }
        let packed = folder.appending(path: "Folio.zip"), app = folder.appending(path: "Folio.app")
        try zip.write(to: packed)
        let unpack = try Process.run(URL(filePath: "/usr/bin/ditto"), arguments: ["-x", "-k", packed.path, folder.path])
        unpack.waitUntilExit()
        guard AppInfo(of: app) == AppInfo(identifier: identifier, version: release.version) else { throw UpdateError.notGenuine }
        try? files.removeItem(at: destination)
        try files.moveItem(at: app, to: destination)
        return true
    }

    private func load(_ url: URL, with session: URLSession) async throws -> Data {
        guard let (data, response) = try? await session.data(from: url),
              (response as? HTTPURLResponse)?.statusCode ?? 200 == 200 else { throw UpdateError.notReachable }
        return data
    }

    /// Compares number by number, so that 1.10 is newer than 1.9.
    static func isVersion(_ a: String, newerThan b: String) -> Bool {
        let a = a.split(separator: ".").map { Int($0) ?? 0 }, b = b.split(separator: ".").map { Int($0) ?? 0 }
        for index in 0..<max(a.count, b.count) {
            let left = index < a.count ? a[index] : 0, right = index < b.count ? b[index] : 0
            if left != right { return left > right }
        }
        return false
    }
}

/// Which app and version a bundle holds. Read from the file, because `Bundle`
/// remembers what it read before.
nonisolated struct AppInfo: Equatable {
    let identifier: String
    let version: String

    init(identifier: String, version: String) {
        self.identifier = identifier
        self.version = version
    }

    init?(of app: URL) {
        guard let info = try? NSDictionary(contentsOf: app.appending(path: "Contents/Info.plist"), error: ()),
              let identifier = info["CFBundleIdentifier"] as? String else { return nil }
        self.init(identifier: identifier, version: info["CFBundleShortVersionString"] as? String ?? "0")
    }
}
