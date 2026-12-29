import PDFKit
import Testing

struct TrayTests {
    let folder: TestFolder
    let defaults = UserDefaults(suiteName: "FolioTests-\(UUID().uuidString)")!

    init() throws { folder = try TestFolder() }

    private func makeTray() -> (TrayModel, FileMemory) {
        let memory = FileMemory(defaults: defaults)
        return (TrayModel(memory: memory, defaults: defaults), memory)
    }

    private func add(_ pages: [Int], of url: URL, to tray: TrayModel) throws {
        let document = try #require(PDFDocument(url: url))
        tray.add(pages.map { Slide(path: url.path, pageIndex: $0) }, from: document)
    }

    @Test func keepsOrderAndSkipsDuplicatesAfterRestart() throws {
        let (tray, _) = makeTray()
        let url = folder.makePDF("A.pdf")
        try add([3, 1, 3], of: url, to: tray)
        try add([1, 0], of: url, to: tray)
        tray.move(from: [2], to: 0)
        #expect(tray.slides.map(\.number) == [1, 4, 2])
        let (later, _) = makeTray()
        #expect(later.slides == tray.slides)
        #expect(later.thumbnail(of: later.slides[0]) != nil)
    }

    @Test func followsRenamedFilesAndReportsMissingOnes() throws {
        let (tray, memory) = makeTray()
        let old = folder.makePDF("A.pdf")
        memory.didOpen(old)
        try add([1], of: old, to: tray)
        let new = folder.url.appending(path: "B.pdf")
        try FileManager.default.moveItem(at: old, to: new)
        tray.refresh()
        #expect(tray.slides[0].lectureName == "B")
        #expect(tray.page(of: tray.slides[0]) != nil)

        try FileManager.default.removeItem(at: new)
        tray.refresh()
        #expect(tray.slides.count == 1)
        #expect(tray.thumbnail(of: tray.slides[0]) == nil)
    }

    @Test func showsHighlightsAddedLater() throws {
        let (tray, _) = makeTray()
        let url = folder.makePDF("A.pdf")
        try add([1], of: url, to: tray)
        let before = tray.thumbnail(of: tray.slides[0])?.tiffRepresentation

        let document = try #require(PDFDocument(url: url))
        Highlighter.change(for: try #require(document.findString("Topic number 2").first))?.apply()
        try Highlighter.save(document, to: url, lastKnownDate: Highlighter.modificationDate(of: url))
        tray.refresh()
        #expect(tray.page(of: tray.slides[0])?.annotations.count == 1)
        #expect(tray.thumbnail(of: tray.slides[0])?.tiffRepresentation != before)
    }

    @Test func copiesOneImagePerSlide() throws {
        let (tray, _) = makeTray()
        try add([2, 0], of: folder.makePDF("Lecture 03.pdf"), to: tray)
        // A clipboard of its own, so the test leaves yours alone.
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        try SlideExporter.copyImages(of: tray.slides.map { ($0, tray.page(of: $0)) }, to: pasteboard)
        let files = try #require(pasteboard.readObjects(forClasses: [NSURL.self]) as? [URL])
        #expect(files.map(\.lastPathComponent) == ["01 - Lecture 03 - slide 3.png", "02 - Lecture 03 - slide 1.png"])
        let image = try #require(NSBitmapImageRep(data: Data(contentsOf: files[0])))
        #expect(max(image.pixelsWide, image.pixelsHigh) == 2000)
        try FileManager.default.removeItem(at: files[0].deletingLastPathComponent())
    }

    @Test(arguments: [
        ("14", [14]), ("12-14, 20", [12, 13, 14, 20]), ("3–5", [3, 4, 5]), (" 7 , 2 ", [7, 2]),
        ("0", nil), ("41", nil), ("5-3", nil), ("a", nil), ("", nil), ("1-2-3", nil), ("-4", [4]),
    ] as [(String, [Int]?)])
    func readsSlideNumbers(text: String, expected: [Int]?) {
        #expect(Slide.numbers(in: text, slideCount: 40) == expected)
    }
}
