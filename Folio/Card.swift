import Foundation

/// A question and its answer, written in a note as
///
///     Q: What does a stable sort guarantee?
///     A: Equal items keep their order. ([slide 14](Lecture%2003.pdf#page=14))
struct Card: Identifiable, Equatable {
    let question: String
    let answer: String
    let note: URL
    /// The slide linked in the card, if any.
    let pdf: URL?
    let slideNumber: Int?

    /// Capitals and spaces don't matter, so small corrections to a question
    /// keep its schedule. A new wording counts as a new card.
    let id: String

    /// The answer ends at an empty line, a heading or the next question. Blocks
    /// of code between ``` lines are kept exactly as they are.
    static func cards(in text: String, note: URL) -> [Card] {
        var cards: [Card] = []
        var question: String?
        var answer: String?
        /// True inside a ``` block that isn't part of a card. AI chats sometimes
        /// puts all the cards in one.
        var isInOuterBlock = false

        func finish() {
            if let question, let answer, !answer.isEmpty {
                cards.append(Card(question: question, answer: answer, note: note))
            }
            question = nil
            answer = nil
        }

        var lines = text.components(separatedBy: .newlines)
        var index = 0
        while index < lines.count {
            let line = lines[index]
            index += 1
            if isFence(line) {
                if isInOuterBlock {
                    finish()
                    isInOuterBlock = false
                } else if question == nil {
                    isInOuterBlock = true
                } else if let end = lines[index...].firstIndex(where: isFenceEnd) {
                    let code = "\n" + withoutIndent(lines[index - 1...end]).joined(separator: "\n") + "\n"
                    if answer == nil { question? += code } else { answer? += code }
                    index = end + 1
                }
            } else if let start = content(of: line, after: "Q") {
                finish()
                if !start.isEmpty { question = start }
            } else if question != nil, answer == nil, let start = content(of: line, after: "A") {
                answer = start
                // "A: ```python": read the rest of the line as the start of a block.
                if isFence(start) {
                    answer = ""
                    index -= 1
                    lines[index] = start
                }
            } else if line.allSatisfy(\.isWhitespace) {
                // An empty line may stand between a question and its answer, and
                // before a block of code or a slide in brackets.
                let next = lines[index...].first { !$0.allSatisfy(\.isWhitespace) }?.trimmingCharacters(in: .whitespaces) ?? ""
                let goesOn = !isInOuterBlock && isFence(next) || answer?.hasSuffix("```\n") == true && next.hasPrefix("(")
                if answer != nil, !goesOn { finish() }
            } else if line.hasPrefix("#") {
                finish()
            } else {
                let more = line.trimmingCharacters(in: .whitespaces)
                if let start = answer {
                    answer = start.isEmpty || start.hasSuffix("\n") ? start + more : start + "\n" + more
                } else if let start = question {
                    question = start.hasSuffix("\n") ? start + more : start + " " + more
                }
            }
        }
        finish()
        return cards
    }

    private static func isFence(_ line: String) -> Bool {
        line.trimmingCharacters(in: .whitespaces).hasPrefix("```")
    }

    private static func isFenceEnd(_ line: String) -> Bool {
        line.trimmingCharacters(in: .whitespaces) == "```"
    }

    /// Takes away the spaces that the first line starts with, because a block in
    /// a list is indented as a whole.
    private static func withoutIndent(_ lines: ArraySlice<String>) -> [String] {
        let indent = lines.first?.prefix { $0 == " " }.count ?? 0
        return lines.map { String($0.dropFirst(min(indent, $0.prefix { $0 == " " }.count))) }
    }

    /// A question or answer split into normal text and blocks of code, for
    /// showing each in its own style.
    static func parts(of text: String) -> [(text: String, isCode: Bool)] {
        var parts: [(text: String, isCode: Bool)] = []
        var lines: [String] = []
        var isCode = false
        func finish() {
            let text = lines.joined(separator: "\n")
            if !text.isEmpty { parts.append((text, isCode)) }
            lines = []
        }
        for line in text.components(separatedBy: "\n") {
            if isCode ? line == "```" : line.hasPrefix("```") {
                finish()
                isCode.toggle()
            } else {
                lines.append(line)
            }
        }
        finish()
        return parts
    }

    private init(question: String, answer: String, note: URL) {
        id = TextSearch.words(in: question).joined(separator: " ")
        self.question = question
        self.answer = answer
        self.note = note
        let target = SlideLink.links(in: answer + "\n" + question).lazy
            .compactMap { SlideLink.target(of: $0.address, noteFolder: note.deletingLastPathComponent()) }.first
        pdf = target?.pdf
        slideNumber = target?.slideNumber
    }

    /// The text after "Q:", also when it is written "**Q:**" or "- Q:".
    private static func content(of line: String, after letter: String) -> String? {
        var rest = line.trimmingCharacters(in: .whitespaces)[...]
        for bullet in ["- ", "* "] where rest.hasPrefix(bullet) { rest = rest.dropFirst(2) }
        for start in ["**\(letter):**", "**\(letter)**:", "\(letter):"] where rest.hasPrefix(start) {
            return rest.dropFirst(start.count).trimmingCharacters(in: .whitespaces)
        }
        return nil
    }
}
