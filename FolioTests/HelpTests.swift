import Foundation
import Testing

struct HelpTests {
    @Test func everyEntryIsCompleteAndReadsAsMarkdown() throws {
        #expect(Set(HelpTopic.all.map(\.id)).count == HelpTopic.all.count)
        for topic in HelpTopic.all {
            #expect(!topic.items.isEmpty && Set(topic.items.map(\.id)).count == topic.items.count)
            for item in topic.items {
                let shown = String(try AttributedString(markdown: item.text).characters)
                #expect(!shown.isEmpty && !shown.contains("**"), "\(item.title)")
            }
        }
    }

    @Test func findsEntriesByWordOrKey() {
        #expect(HelpTopic.matching("exam DATE").map(\.title) == ["Practice"])
        #expect(HelpTopic.matching("⇧⌘F").flatMap(\.items).map(\.title) == ["Search all lectures"])
        #expect(HelpTopic.matching("zebra").isEmpty)
    }
}
