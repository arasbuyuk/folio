import PDFKit
import Testing

struct ReaderTests {
    let folder: TestFolder
    let reader: ReaderModel
    let window: NSWindow

    init() throws {
        folder = try TestFolder()
        reader = ReaderModel(memory: FileMemory(defaults: folder.defaults))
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

extension ReaderTests {
    @Test func snipCoversTheSamePartOfThePage() throws {
        reader.open(folder.makePDF("A.pdf"))
        window.layoutIfNeeded()
        let page = try #require(reader.document?.page(at: 0))
        let part = CGRect(x: 100, y: 50, width: 200, height: 80)
        let result = try #require(SnipView.area(of: reader.pdfView.convert(part, from: page), in: reader.pdfView))
        #expect(result.page === page)
        #expect(abs(result.box.minX - 100) < 1 && abs(result.box.height - 80) < 1)
        #expect(SnipView.area(of: .zero, in: reader.pdfView) == nil)

        var slides: [Slide] = []
        reader.snip { slides.append($0) }
        #expect(reader.isSnipping)
        reader.cancelSnip()
        #expect(!reader.isSnipping && slides.isEmpty)
        #expect(reader.pdfView.subviews.allSatisfy { !($0 is SnipView) })

        // The same, with a mouse.
        reader.snip { slides.append($0) }
        let layer = try #require(reader.pdfView.subviews.last as? SnipView)
        let box = layer.convert(reader.pdfView.convert(part, from: page), from: reader.pdfView)
        func mouse(_ type: NSEvent.EventType, _ point: CGPoint) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: layer.convert(point, to: nil), modifierFlags: [], timestamp: 0,
                               windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        layer.mouseDown(with: mouse(.leftMouseDown, CGPoint(x: box.maxX, y: box.minY)))
        layer.mouseDragged(with: mouse(.leftMouseDragged, CGPoint(x: box.minX, y: box.maxY)))
        layer.mouseUp(with: mouse(.leftMouseUp, CGPoint(x: box.minX, y: box.maxY)))
        #expect(slides.count == 1 && slides.first?.number == 1)
        #expect(abs((slides.first?.area?.width ?? 0) - 200) < 1)
    }

    /// Whether all of the current slide is in the window, on every side.
    private var showsWholeSlide: Bool {
        guard let page = reader.document?.page(at: reader.pageIndex) else { return false }
        let slide = reader.pdfView.convert(page.bounds(for: .cropBox), from: page)
        return reader.pdfView.bounds.insetBy(dx: -1, dy: -1).contains(slide)
    }

    @Test func keepsTheSlideVisibleBesideAnExplanation() async {
        reader.open(folder.makePDF("Lecture 03.pdf"), slideNumber: 3)
        await settle()
        reader.pdfView.scaleFactor = 1.5
        await settle()
        #expect(!showsWholeSlide)

        reader.keepSlideVisible()
        await settle()
        #expect(showsWholeSlide && reader.pageIndex == 2)
        // The column opens, or a note takes some of the height.
        for size in [CGSize(width: 300, height: 900), CGSize(width: 900, height: 250), CGSize(width: 500, height: 900)] {
            window.setContentSize(size)
            await settle()
            #expect(showsWholeSlide && reader.pageIndex == 2, "\(size)")
        }
        reader.showNextSlide()
        await settle()
        #expect(showsWholeSlide && reader.pageIndex == 3)

        reader.stopKeepingSlideVisible()
        await settle()
        #expect(abs(reader.pdfView.scaleFactor - 1.5) < 0.01 && reader.pageIndex == 3)

        // Zooming by hand counts more than the earlier zoom.
        reader.keepSlideVisible()
        reader.zoomIn()
        let chosen = reader.pdfView.scaleFactor
        reader.stopKeepingSlideVisible()
        #expect(abs(reader.pdfView.scaleFactor - chosen) < 0.01)
    }

    @Test func offersTheWayBackAfterALink() async throws {
        let lecture = folder.makePDF("Lecture 03.pdf", slides: 9)
        let other = folder.makePDF("Lecture 04.pdf")
        reader.open(lecture, slideNumber: 8)
        await settle()
        reader.openLink(lecture, slideNumber: 8)
        #expect(reader.linkStart == nil)

        // Looking at slides around the target doesn't lose the way back.
        reader.openLink(lecture, slideNumber: 2)
        await settle()
        reader.showNextSlide()
        await settle()
        #expect(reader.pageIndex == 2 && reader.linkStart?.pageIndex == 7)
        reader.returnToLink()
        await settle()
        #expect(reader.pageIndex == 7 && reader.linkStart == nil)

        // Links into another PDF, and links inside the PDF itself.
        reader.openLink(other, slideNumber: 4)
        #expect(reader.linkStart?.url.path == lecture.path)
        reader.returnToLink()
        await settle()
        #expect(reader.document?.documentURL?.path == lecture.path && reader.pageIndex == 7 && reader.linkStart == nil)
        let page = try #require(reader.document?.page(at: 1))
        reader.pdfView.perform(PDFActionGoTo(destination: PDFDestination(page: page, at: CGPoint(x: 0, y: 540))))
        await settle()
        #expect(reader.pageIndex == 1 && reader.linkStart?.pageIndex == 7)

        // Getting back in another way counts too, and so does another PDF.
        reader.goToSlide(8)
        #expect(reader.linkStart == nil)
        reader.openLink(lecture, slideNumber: 2)
        reader.open(other)
        #expect(reader.linkStart == nil)
    }
}
