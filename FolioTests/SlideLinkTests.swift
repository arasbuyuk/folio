import Foundation
import Testing

struct SlideLinkTests {
    @Test(arguments: ["Lecture 03.pdf", "Week (1) é.pdf", "C# & 100%.pdf"])
    func linksLeadBackToTheSlide(name: String) throws {
        let folder = URL(filePath: "/Users/someone/Lectures", directoryHint: .isDirectory)
        let pdf = folder.appending(path: name)
        let markdown = SlideLink.markdown(pdf: pdf, slideNumber: 14)
        let link = try #require(SlideLink.links(in: "See \(markdown).").first)
        let target = try #require(SlideLink.target(of: link.address, noteFolder: folder))
        #expect(target.pdf.path == pdf.path)
        #expect(target.slideNumber == 14)
    }

    @Test func ignoresOtherLinks() {
        let folder = URL(filePath: "/tmp")
        #expect(SlideLink.target(of: "https://example.com/a.pdf", noteFolder: folder) == nil)
        #expect(SlideLink.target(of: "other.md", noteFolder: folder) == nil)
    }
}
