import Foundation
import Testing

struct PracticeTests {
    let folder: TestFolder
    let note: URL
    let start = Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: 2, hour: 22))!

    init() throws {
        folder = try TestFolder()
        note = folder.url.appending(path: "Course/Lecture 03.md")
    }

    private func day(_ number: Int) -> Date { Calendar.current.date(byAdding: .day, value: number, to: start)! }

    private func makePractice(_ text: String) -> PracticeModel {
        let practice = PracticeModel(storage: folder.url.appending(path: "practice.json"))
        practice.now = { start }
        practice.readNote(text, at: note)
        return practice
    }

    @Test func readsCards() {
        let cards = Card.cards(in: """
        # Lecture 03
        Q: What is a pivot?
        A: The item others are compared with.
        It can be random. ([Lecture 03, slide 14](Lecture%2003.pdf#page=14))
        Not a card: this follows directly.

        Normal text, A: not a card.

        **Q:** Bold?

        **A:** Yes
        - Q: In a list?
          A: Also
        ## Heading
        Q: No answer
        Q:
        A: No question
        """, note: note)
        #expect(cards.map(\.question) == ["What is a pivot?", "Bold?", "In a list?"])
        #expect(cards[0].slideNumber == 14)
        #expect(cards[0].pdf?.lastPathComponent == "Lecture 03.pdf")
        #expect(cards[0].answer.contains("random"))
        #expect(cards[1].answer == "Yes" && cards[1].pdf == nil)
    }

    @Test func keepsCodeInCards() throws {
        let code = "```python\ndef f(x):\n    # Not a heading\n    if x:\n        return 3\n\nprint(f(1))\n```"
        let indented = code.components(separatedBy: "\n").map { "  " + $0 }.joined(separator: "\n")
        let cards = Card.cards(in: """
        Q: What does this print?
        \(code)
        A: It prints 3:

        \(code)

        ([Lecture 03, slide 4](Lecture%2003.pdf#page=4))

        Not part of the card.

        - Q: In a list?
          A: Yes
        \(indented)

        Q: Never closed?
        A: ```python
        Q: Still found?
        A: Yes
        """, note: note)
        try #require(cards.count == 3, "An answer that is only an open ``` has no text")
        #expect(Card.cards(in: "Q: One?\nA: \(code)\n\nQ: Two?\nA: 2\n\n```\nx\n```", note: note).map(\.answer) == ["\n\(code)\n", "2\n```\nx\n```\n"])
        #expect(cards[0].question == "What does this print?\n\(code)\n")
        #expect(cards[0].answer == "It prints 3:\n\(code)\n([Lecture 03, slide 4](Lecture%2003.pdf#page=4))")
        #expect(cards[0].slideNumber == 4)
        #expect(cards[1].answer == "Yes\n\(code)\n")
        #expect(cards[2].question == "Still found?")

        let parts = Card.parts(of: cards[0].answer)
        #expect(parts.map(\.isCode) == [false, true, false])
        #expect(parts[1].text.hasPrefix("def f(x):\n    # Not") && parts[1].text.hasSuffix("return 3\n\nprint(f(1))"))

        // All cards in one block, twice.
        let block = "```\nQ: One\nA: 1\n\nQ: Two\nA: 2\n```\n"
        #expect(Card.cards(in: block + "\nText\n\n" + block, note: note).map(\.answer) == ["1", "2", "1", "2"])
    }

    @Test func wrongCardsComeBackAndTheScheduleIsKept() {
        let text = "Q: One\nA: 1\n\nQ: Two\nA: 2"
        let practice = makePractice(text)
        practice.start(note: note)
        #expect(practice.queue.count == 2)
        practice.grade(.easy)
        #expect(practice.queue.count == 2, "Grading needs the answer to be shown first")
        practice.reveal()
        practice.grade(.wrong)
        #expect(practice.queue.count == 2)
        practice.reveal()
        practice.grade(.easy)
        practice.reveal()
        practice.grade(.easy)
        #expect(practice.card == nil)
        #expect(practice.summary == "2 cards done, 1 wrong. Next: 1 card tomorrow.")
        #expect(practice.dueCards().isEmpty)

        // As after quitting and coming back.
        let later = makePractice(text)
        #expect(later.dueCards().isEmpty)
        later.now = { day(1) }
        #expect(later.dueCards().count == 1)
        later.now = { day(3) }
        #expect(later.dueCards().count == 2)
    }

    @Test func gapsGrowAndShrink() {
        var schedule: CardSchedule?
        var gaps: [Int] = []
        for grade in [Grade.easy, .easy, .easy, .hard, .wrong, .hard, .easy] {
            schedule = .next(after: schedule, grade: grade, now: start, exam: nil)
            gaps.append(schedule!.gap)
        }
        #expect(gaps == [3, 7, 17, 20, 1, 1, 2])
    }

    @Test func everyCardComesUpBeforeTheExam() {
        let practice = makePractice("Q: One\nA: 1")
        for _ in 0..<4 {
            practice.start(note: nil, includingNotDue: true)
            practice.reveal()
            practice.grade(.easy)
        }
        practice.now = { day(5) }
        #expect(practice.dueCards().isEmpty)
        practice.setExamDate(day(6), ofFolder: note.deletingLastPathComponent())
        #expect(practice.dueCards().count == 1)
        #expect(practice.examText(ofFolder: note.deletingLastPathComponent()) == "Exam tomorrow")
        practice.start(note: nil)
        practice.reveal()
        practice.grade(.easy)
        #expect(practice.dueCards().isEmpty, "Not twice on one day")
        #expect(practice.exam(for: folder.url.appending(path: "Other/A.md")) == nil)

        // With ten days left, no gap is longer than five.
        #expect(CardSchedule.next(after: CardSchedule(gap: 40, lastSeen: start), grade: .easy, now: start, exam: day(10)).gap == 5)
    }

    @Test func keepsAScheduleItCannotRead() throws {
        let file = folder.url.appending(path: "practice.json")
        try Data("not JSON".utf8).write(to: file)
        let practice = makePractice("")
        #expect(practice.errorMessage != nil)
        let kept = try FileManager.default.contentsOfDirectory(atPath: folder.url.path).filter { $0.hasPrefix("practice-unreadable") }
        #expect(kept.count == 1)
    }
}
