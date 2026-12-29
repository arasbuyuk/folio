// Signs releases, so that Folio can tell a genuine update from a fake one.
//
//     swift scripts/sign.swift key                         makes the key, prints its public half
//     swift scripts/sign.swift release <zip> <version> <minimum macOS> <key file>
//
// `scripts/release.sh` calls the second one.
import CryptoKit
import Foundation

func stop(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

let arguments = Array(CommandLine.arguments.dropFirst())
let standardKey = URL.applicationSupportDirectory.appending(path: "Folio Release/private-key")

switch arguments.first {
case "key":
    // Losing this file means that nobody's Folio accepts an update any more, and
    // anybody who has it can sign one. It never goes into the repository.
    if !FileManager.default.fileExists(atPath: standardKey.path) {
        try FileManager.default.createDirectory(at: standardKey.deletingLastPathComponent(), withIntermediateDirectories: true)
        let key = Curve25519.Signing.PrivateKey().rawRepresentation.base64EncodedData()
        guard FileManager.default.createFile(atPath: standardKey.path, contents: key, attributes: [.posixPermissions: 0o600]) else {
            stop("The key could not be saved.")
        }
        print("Made \(standardKey.path). Keep a copy of it somewhere safe.")
    }
    let key = try Curve25519.Signing.PrivateKey(rawRepresentation: Data(base64Encoded: Data(contentsOf: standardKey))!)
    print("Public key: \(key.publicKey.rawRepresentation.base64EncodedString())")

case "release" where arguments.count == 5:
    let keyFile = arguments[4].isEmpty ? standardKey : URL(filePath: arguments[4])
    guard let secret = (try? Data(contentsOf: keyFile)).flatMap({ Data(base64Encoded: $0) }) else { stop("There is no key at \(keyFile.path).") }
    let key = try Curve25519.Signing.PrivateKey(rawRepresentation: secret)
    let sha256 = SHA256.hash(data: try Data(contentsOf: URL(filePath: arguments[1]))).map { String(format: "%02x", $0) }.joined()
    let (version, minimumSystem) = (arguments[2], arguments[3])
    // The same text as `OnlineUpdates.Release.signedText`.
    let signature = try key.signature(for: Data("Folio \(version)\n\(minimumSystem)\n\(sha256)".utf8))
    let release = ["version": version, "minimumSystem": minimumSystem, "sha256": sha256, "signature": signature.base64EncodedString()]
    print(String(decoding: try JSONSerialization.data(withJSONObject: release, options: [.prettyPrinted, .sortedKeys]), as: UTF8.self))

default:
    stop("Usage: swift scripts/sign.swift key | release <zip> <version> <minimum macOS> <key file>")
}
