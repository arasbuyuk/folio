import AppKit
import PDFKit

/// A temporary folder for one test, removed when the test ends.
final class TestFolder {
    let url: URL
    /// Settings that belong to this test only.
    let defaults: UserDefaults

    init() throws {
        url = FileManager.default.temporaryDirectory.appending(path: "FolioTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        // A path as the name keeps the settings file in this folder, and out of
        // ~/Library/Preferences.
        defaults = UserDefaults(suiteName: url.appending(path: "Settings").path)!
    }

    deinit { try? FileManager.default.removeItem(at: url) }

    /// Makes a PDF whose slides each say "Slide 1", "Slide 2" and so on, plus
    /// a line of your own.
    @discardableResult
    func makePDF(_ name: String, slides: Int = 5, line: (Int) -> String = { "Topic number \($0)" }) -> URL {
        let file = url.appending(path: name)
        var box = CGRect(x: 0, y: 0, width: 960, height: 540)
        let context = CGContext(file as CFURL, mediaBox: &box, nil)!
        for number in 1...slides {
            context.beginPDFPage(nil)
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            ("Slide \(number)" as NSString).draw(at: CGPoint(x: 60, y: 420), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 60)])
            (line(number) as NSString).draw(at: CGPoint(x: 60, y: 80), withAttributes: [.font: NSFont.systemFont(ofSize: 30)])
            context.endPDFPage()
        }
        context.closePDF()
        NSGraphicsContext.current = nil
        return file
    }
}
