import Foundation

/// The cards in your notes, their schedule, and the practice session.
@Observable
final class PracticeModel {
    /// What is saved: only dates and gaps. The cards themselves stay in the notes.
    private struct Saved: Codable {
        var schedules: [Card.ID: CardSchedule] = [:]
        /// Exam dates by folder path.
        var exams: [String: Date] = [:]
    }

    private var saved = Saved()
    private var cardsByNote: [String: [Card]] = [:]
    private let storage: URL
    /// The current time. Tests replace it to jump ahead in time.
    @ObservationIgnored var now: () -> Date = { .now }
    var errorMessage: String?
    /// The folder whose exam date is being chosen.
    var examFolder: URL?

    init(storage: URL = URL.applicationSupportDirectory.appending(path: "Folio/practice.json")) {
        self.storage = storage
        guard let data = try? Data(contentsOf: storage) else { return }
        do {
            saved = try JSONDecoder().decode(Saved.self, from: data)
        } catch {
            // Keep a file that can't be read, instead of saving over it.
            let copy = storage.deletingLastPathComponent().appending(path: "practice-unreadable-\(Int(Date.now.timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: storage, to: copy)
            errorMessage = "The practice schedule could not be read, so every card starts as new. The old file was kept as “\(copy.lastPathComponent)”."
        }
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: storage.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(saved).write(to: storage, options: .atomic)
        } catch {
            errorMessage = "The practice schedule could not be saved. \(error.localizedDescription)"
        }
    }

    // MARK: Cards

    /// Takes the cards from every note in the lectures folder.
    func readNotes(_ files: some Sequence<IndexedFile>) {
        cardsByNote = [:]
        for file in files where file.isNote { readNote(file.pages.joined(), at: URL(filePath: file.path)) }
    }

    /// Takes the cards from one note, such as the one being edited.
    func readNote(_ text: String, at note: URL) {
        let cards = Card.cards(in: text, note: note)
        if cardsByNote[note.path] ?? [] != cards { cardsByNote[note.path] = cards.isEmpty ? nil : cards }
    }

    /// The cards of one note, or of all notes. The same question in two notes
    /// counts once.
    func cards(in note: URL? = nil) -> [Card] {
        let all = note.map { cardsByNote[$0.path] ?? [] }
            ?? cardsByNote.sorted { $0.key.localizedStandardCompare($1.key) == .orderedAscending }.flatMap(\.value)
        var seen: Set<Card.ID> = []
        return all.filter { seen.insert($0.id).inserted }
    }

    func dueCards(in note: URL? = nil) -> [Card] {
        cards(in: note).filter { daysUntilDue($0) <= 0 }
    }

    private func daysUntilDue(_ card: Card) -> Int {
        saved.schedules[card.id]?.daysUntilDue(now: now(), exam: exam(for: card.note)) ?? 0
    }

    /// Call after Folio renames a PDF or folder. Exam dates belong to a folder.
    func didRename(_ rename: Rename) {
        guard !rename.cardIDs.isEmpty || saved.exams.keys.contains(where: { rename.path($0) != $0 }) else { return }
        for (path, date) in saved.exams where rename.path(path) != path {
            saved.exams[path] = nil
            saved.exams[rename.path(path)] = date
        }
        let schedules = saved.schedules
        for (old, new) in rename.cardIDs where schedules[old] != nil {
            saved.schedules[old] = nil
            saved.schedules[new] = schedules[old]
        }
        save()
    }

    // MARK: Exams

    /// The exam date of the closest folder around a file that has one.
    func exam(for file: URL) -> Date? {
        var folder = file.deletingLastPathComponent()
        while folder.path != "/" {
            if let date = saved.exams[folder.path] { return date }
            folder.deleteLastPathComponent()
        }
        return nil
    }

    func examDate(ofFolder folder: URL) -> Date? { saved.exams[folder.path] }

    func setExamDate(_ date: Date?, ofFolder folder: URL) {
        saved.exams[folder.path] = date
        save()
    }

    /// For example "Exam in 12 days". Nil without a date, or after the exam.
    func examText(ofFolder folder: URL) -> String? {
        guard let date = saved.exams[folder.path] else { return nil }
        switch CardSchedule.days(from: now(), to: date) {
        case ..<0: return nil
        case 0: return "Exam today"
        case 1: return "Exam tomorrow"
        case let days: return "Exam in \(days) days"
        }
    }

    // MARK: Session

    private(set) var isPracticing = false
    private(set) var isRevealed = false
    /// The cards still to come. The first one is on screen.
    private(set) var queue: [Card] = []
    private(set) var gradedCount = 0
    private(set) var wrongCount = 0
    /// Nil for all notes.
    private var sessionNote: URL?
    /// Cards that were wrong in this session.
    private var missed: Set<Card.ID> = []

    var card: Card? { queue.first }

    /// Starts with the cards that are due, or with every card.
    func start(note: URL?, includingNotDue: Bool = false) {
        sessionNote = note
        queue = (includingNotDue ? cards(in: note) : dueCards(in: note)).shuffled()
        missed = []
        gradedCount = 0
        wrongCount = 0
        isRevealed = false
        isPracticing = true
    }

    func practiceAnyway() { start(note: sessionNote, includingNotDue: true) }

    func reveal() { if card != nil { isRevealed = true } }

    func grade(_ grade: Grade) {
        guard isRevealed, let card else { return }
        queue.removeFirst()
        isRevealed = false
        if missed.insert(card.id).inserted {
            if grade != .wrong { missed.remove(card.id) }
            gradedCount += 1
            if grade == .wrong { wrongCount += 1 }
            saved.schedules[card.id] = .next(after: saved.schedules[card.id], grade: grade, now: now(), exam: exam(for: card.note))
            save()
        }
        // Wrong cards come back at the end until they go well. They stay due
        // tomorrow, however well the second try goes.
        if grade == .wrong { queue.append(card) }
    }

    func stop() {
        isPracticing = false
        isRevealed = false
        queue = []
    }

    /// What to say when no card is left.
    var summary: String {
        let all = cards(in: sessionNote)
        if all.isEmpty {
            return "There are no cards yet. Write “Q:” and “A:” lines in a note, or use the “Make Cards” prompt in your AI chat and paste the answer into your note."
        }
        var text = gradedCount == 0 ? "Nothing is due." : "\(gradedCount) card\(gradedCount == 1 ? "" : "s") done, \(wrongCount) wrong."
        if let next = all.map(daysUntilDue).filter({ $0 > 0 }).min() {
            let count = all.count { daysUntilDue($0) == next }
            text += " Next: \(count) card\(count == 1 ? "" : "s") \(next == 1 ? "tomorrow" : "in \(next) days")."
        }
        return text
    }

    var canPracticeAnyway: Bool { !cards(in: sessionNote).isEmpty }
}
