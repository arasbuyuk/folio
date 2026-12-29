import Foundation
import Testing

struct SlideLinkTests {
    @Test(arguments: ["Lecture 03.pdf", "Week (1) é.pdf", "C# & 100%.pdf"])
    func linksLeadBackToTheSlide(name: String) throws {
        let folder = URL(filePath: "/Users/someone/Lectures", directoryHint: .isDirectory)
        let pdf = folder.appending(path: name)
        let markdown = SlideLink.markdown(pdf: pdf, slideNumber: 14, noteFolder: folder)
        let link = try #require(SlideLink.links(in: "See \(markdown).").first)
        let target = try #require(SlideLink.target(of: link.address, noteFolder: folder))
        #expect(target.pdf.path == pdf.path)
        #expect(target.slideNumber == 14)
    }

    @Test func reachesOtherFolders() throws {
        let notes = URL(filePath: "/Users/someone/Lectures/Week 1", directoryHint: .isDirectory)
        let pdf = URL(filePath: "/Users/someone/Lectures/Week 2/B.pdf")
        let address = SlideLink.address(of: pdf, noteFolder: notes)
        #expect(address == "../Week%202/B.pdf")
        #expect(SlideLink.target(of: address, noteFolder: notes)?.pdf.path == pdf.path)
    }

    @Test func updatesLinksToAMovedPDF() {
        let folder = URL(filePath: "/Users/someone/Lectures", directoryHint: .isDirectory)
        let text = "[slide 1](A.pdf#page=1) [A.pdf](A.pdf) [slide 2](B.pdf#page=2) A.pdf"
        let new = SlideLink.replacingLinks(in: text, to: folder.appending(path: "A.pdf"),
                                           with: folder.appending(path: "Old/C.pdf"), noteFolder: folder)
        #expect(new == "[slide 1](Old/C.pdf#page=1) [A.pdf](Old/C.pdf) [slide 2](B.pdf#page=2) A.pdf")
    }

    @Test func ignoresOtherLinks() {
        let folder = URL(filePath: "/tmp")
        #expect(SlideLink.target(of: "https://example.com/a.pdf", noteFolder: folder) == nil)
        #expect(SlideLink.target(of: "other.md", noteFolder: folder) == nil)
    }
}
