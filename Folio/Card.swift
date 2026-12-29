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

    /// The answer ends at an empty line, a heading or the next question.
    static func cards(in text: String, note: URL) -> [Card] {
        var cards: [Card] = []
        var question: String?
        var answer: [String]?

        func finish() {
            if let question, let answer, !answer.joined().isEmpty {
                cards.append(Card(question: question, answer: answer.joined(separator: "\n"), note: note))
            }
            question = nil
            answer = nil
        }

        for line in text.components(separatedBy: .newlines) {
            if let start = content(of: line, after: "Q") {
                finish()
                if !start.isEmpty { question = start }
            } else if question != nil, answer == nil, let start = content(of: line, after: "A") {
                answer = [start]
            } else if line.allSatisfy(\.isWhitespace) {
                // An empty line may stand between a question and its answer.
                if answer != nil { finish() }
            } else if line.hasPrefix("#") {
                finish()
            } else if answer != nil {
                answer?.append(line.trimmingCharacters(in: .whitespaces))
            } else if let start = question {
                question = start + " " + line.trimmingCharacters(in: .whitespaces)
            }
        }
        finish()
        return cards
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
