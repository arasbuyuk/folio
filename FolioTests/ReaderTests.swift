import PDFKit
import Testing

struct ReaderTests {
    let folder: TestFolder
    let reader: ReaderModel
    let window: NSWindow

    init() throws {
        folder = try TestFolder()
        let defaults = UserDefaults(suiteName: "FolioTests-\(UUID().uuidString)")!
        reader = ReaderModel(memory: FileMemory(defaults: defaults))
        // Tall and narrow, so that several slides are visible at once.
        window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 500, height: 900), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = reader.pdfView
    }

    private func settle() async {
        window.layoutIfNeeded()
        try? await Task.sleep(for: .milliseconds(150))
        reader.updatePageIndex()
    }

    @Test func tallWindowOpensAtTheFirstSlide() async {
        reader.open(folder.makePDF("A.pdf", slides: 10))
        await settle()
        #expect(reader.pageIndex == 0)
        reader.showNextSlide()
        await settle()
        #expect(reader.pageIndex == 1)

        // Scrolling away hands the choice back to PDFKit.
        reader.pdfView.go(to: reader.document!.page(at: 6)!)
        await settle()
        #expect(reader.pageIndex >= 6)

        for _ in 0..<12 { reader.showNextSlide() }
        await settle()
        #expect(reader.pageIndex == 9)
        reader.showPreviousSlide()
        await settle()
        #expect(reader.pageIndex == 8)
    }

    @Test func reopensAtTheLastSlideAfterARename() async throws {
        let old = folder.makePDF("A.pdf", slides: 10)
        reader.open(old, slideNumber: 5)
        await settle()
        reader.open(folder.makePDF("B.pdf"))
        await settle()
        let new = folder.url.appending(path: "Renamed.pdf")
        try FileManager.default.moveItem(at: old, to: new)
        reader.open(new)
        await settle()
        #expect(reader.pageIndex == 4)
    }
}

extension ReaderTests {
    @Test func marksOnlyTheCurrentSlide() {
        reader.open(folder.makePDF("A.pdf") { _ in "Quick sort" }, slideNumber: 2)
        reader.mark("sort quick")
        #expect(reader.pdfView.highlightedSelections?.count == 2)
        reader.mark("quick sort")
        #expect(reader.pdfView.highlightedSelections?.count == 1)
    }

    @Test func backReturnsToWhereYouWere() {
        let a = folder.makePDF("A.pdf", slides: 10), b = folder.makePDF("B.pdf")
        reader.open(a)
        reader.showNextSlide()
        reader.goToSlide(8)
        reader.open(b, slideNumber: 3)
        reader.goBack()
        #expect(reader.title == "A" && reader.pageIndex == 7)
        reader.goBack()
        #expect(reader.pageIndex == 1)
        #expect(!reader.canGoBack)
        reader.goForward()
        reader.goForward()
        #expect(reader.title == "B" && reader.pageIndex == 2)
        #expect(!reader.canGoForward)
    }
}
