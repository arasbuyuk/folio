import PDFKit
import Testing
import Vision

struct TrayTests {
    let folder: TestFolder
    var defaults: UserDefaults { folder.defaults }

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

    @Test func addsUnclearSlidesOfALectureOrAFolder() async throws {
        let (tray, _) = makeTray()
        for (name, marked) in [("Lecture 10.pdf", [2]), ("Lecture 2.pdf", [4, 1]), ("Lecture 3.pdf", [])] {
            let url = folder.makePDF(name)
            let document = try #require(PDFDocument(url: url))
            for number in marked {
                Highlighter.change(for: try #require(document.findString("Topic number \(number)").first), color: .unclear)?.apply()
            }
            Highlighter.change(for: try #require(document.findString("Topic number 5").first))?.apply()
            try Highlighter.save(document, to: url, lastKnownDate: Highlighter.modificationDate(of: url))
        }
        var saves = 0
        tray.saveHighlights = { saves += 1 }
        await tray.addUnclear(inFolder: folder.url)
        #expect(saves == 1)
        #expect(tray.slides.map(\.label) == ["Lecture 2, slide 1", "Lecture 2, slide 4", "Lecture 10, slide 2"])
        #expect(tray.errorMessage == nil)
        await tray.addUnclear(inFolder: folder.url)
        #expect(tray.slides.count == 3 && tray.errorMessage?.contains("already") == true)

        tray.clear()
        let first = try #require(PDFDocument(url: folder.url.appending(path: "Lecture 10.pdf")))
        tray.addUnclear(in: first)
        #expect(tray.slides.map(\.number) == [2])
        tray.addUnclear(in: try #require(PDFDocument(url: folder.url.appending(path: "Lecture 3.pdf"))))
        #expect(tray.slides.count == 1 && tray.errorMessage?.contains("No slide") == true)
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

    @Test func copiesOneImagePerSlide() async throws {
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
        // The picture names its slide too, by Folio's count.
        var request = RecognizeTextRequest()
        request.recognitionLanguages = [Locale.Language(identifier: "en-US")]
        let text = try await request.perform(on: #require(image.cgImage)).compactMap { $0.topCandidates(1).first?.string }
        #expect(text.contains("Lecture 03, slide 3") && text.contains("Topic number 3"), "\(text)")
        try FileManager.default.removeItem(at: files[0].deletingLastPathComponent())
    }

    @Test func copiesTheTrayWithAPrompt() throws {
        let (tray, _) = makeTray()
        let url = folder.makePDF("Lecture 03.pdf", slides: 20)
        try add([2, 0], of: url, to: tray)
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        let prompt = Prompt(title: "Gaps", text: "Compare with:\n{note}").filledIn(note: "Größe")

        tray.copyAll(with: prompt, to: pasteboard)
        #expect(tray.errorMessage == nil && tray.justCopied == .slidesAndPrompt)
        var files = try #require(pasteboard.readObjects(forClasses: [NSURL.self]) as? [URL])
        #expect(files.map(\.lastPathComponent) == ["01 - Lecture 03 - slide 3.png", "02 - Lecture 03 - slide 1.png", "Prompt.txt"])
        #expect(try String(contentsOf: files[2], encoding: .utf8).hasSuffix("\n\nCompare with:\nGröße\n"))
        try FileManager.default.removeItem(at: files[0].deletingLastPathComponent())

        // Twenty slides and the prompt would be 21 files.
        try add(Array(0..<20), of: url, to: tray)
        tray.copyAll(with: prompt, to: pasteboard)
        files = try #require(pasteboard.readObjects(forClasses: [NSURL.self]) as? [URL])
        #expect(files.map(\.lastPathComponent) == ["Lecture 03 - 20 slides.pdf", "Prompt.txt"])
        try FileManager.default.removeItem(at: files[0].deletingLastPathComponent())
    }

    @Test func copiesOnePDFWithLabels() throws {
        let (tray, _) = makeTray()
        let url = folder.makePDF("Lecture 03.pdf")
        try add([2, 0], of: url, to: tray)
        let document = try #require(PDFDocument(url: url))
        // Around the words "Topic number 5" only.
        tray.add([Slide(path: url.path, pageIndex: 4, area: CGRect(x: 50, y: 70, width: 300, height: 50))], from: document)
        #expect(tray.slides.count == 3)

        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        try SlideExporter.copyPDF(of: tray.slides.map { ($0, tray.page(of: $0)) }, to: pasteboard)
        let file = try #require(pasteboard.readObjects(forClasses: [NSURL.self])?.first as? URL)
        #expect(file.lastPathComponent == "Lecture 03 - 3 slides.pdf")
        let copy = try #require(PDFDocument(url: file))
        #expect(copy.pageCount == 3)
        let first = try #require(copy.page(at: 0)?.string)
        #expect(first.contains("Lecture 03, slide 3") && first.contains("Topic number 3"))
        let part = try #require(copy.page(at: 2))
        #expect(part.string?.contains("Lecture 03, slide 5") == true)
        #expect(part.bounds(for: .mediaBox).height < 80)
        try FileManager.default.removeItem(at: file.deletingLastPathComponent())
    }

    @Test(arguments: [0, 90, 180, 270])
    func snipsTheRightPartOfARotatedPage(rotation: Int) throws {
        // A black square on a white page, off center in both directions.
        let url = folder.url.appending(path: "Square.pdf")
        var box = CGRect(x: 0, y: 0, width: 400, height: 300)
        let context = try #require(CGContext(url as CFURL, mediaBox: &box, nil))
        context.beginPDFPage(nil)
        context.fill(CGRect(x: 40, y: 200, width: 60, height: 60))
        context.endPDFPage()
        context.closePDF()
        let document = try #require(PDFDocument(url: url))
        let page = try #require(document.page(at: 0))
        page.setBounds(CGRect(x: 20, y: 10, width: 360, height: 280), for: .cropBox)
        page.rotation = rotation

        func brightness(_ area: CGRect) throws -> CGFloat {
            let image = try #require(SlideExporter.image(of: page, area: area, longSide: 50))
            return try #require(NSBitmapImageRep(cgImage: image).colorAt(x: 25, y: 25)).brightnessComponent
        }
        #expect(try brightness(CGRect(x: 45, y: 205, width: 50, height: 50)) < 0.1)
        #expect(try brightness(CGRect(x: 300, y: 30, width: 50, height: 50)) > 0.9)
    }

    @Test(arguments: [
        ("14", [14]), ("12-14, 20", [12, 13, 14, 20]), ("3–5", [3, 4, 5]), (" 7 , 2 ", [7, 2]),
        ("0", nil), ("41", nil), ("5-3", nil), ("a", nil), ("", nil), ("1-2-3", nil), ("-4", [4]),
    ] as [(String, [Int]?)])
    func readsSlideNumbers(text: String, expected: [Int]?) {
        #expect(Slide.numbers(in: text, slideCount: 40) == expected)
    }
}
