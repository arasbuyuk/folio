import Foundation

/// How well a card went.
enum Grade: Int, CaseIterable, Identifiable {
    case wrong = 1, hard, easy

    var id: Self { self }
    var name: String { ["Wrong", "Hard", "Easy"][rawValue - 1] }
}

/// When a card comes back. Everything counts in whole days, so a card due
/// "tomorrow" is due from midnight and not 24 hours later.
struct CardSchedule: Codable, Equatable {
    /// Days between the last time and the next.
    var gap: Int
    var lastSeen: Date

    private static let longestGap = 180

    /// Wrong cards come back tomorrow, hard ones after about the same gap as
    /// before, and easy ones after a gap that keeps growing: 3 days, 7, 17…
    static func next(after old: CardSchedule?, grade: Grade, now: Date, exam: Date?) -> CardSchedule {
        var gap = switch (grade, old?.gap) {
        case (.wrong, _), (.hard, nil): 1
        case (.easy, nil): 3
        case (.hard, let last?): max(last, Int((Double(last) * 1.2).rounded()))
        case (.easy, let last?): max(last + 1, Int(Double(last) * 2.5))
        }
        gap = min(gap, longestGap)
        // Halving the time that is left makes gaps shrink towards the exam.
        if let exam {
            let daysLeft = days(from: now, to: exam)
            if daysLeft > 0 { gap = min(gap, max(1, daysLeft / 2)) }
        }
        return CardSchedule(gap: gap, lastSeen: now)
    }

    /// Days until the card is due; 0 or less means today.
    func daysUntilDue(now: Date, exam: Date?) -> Int {
        let sinceSeen = Self.days(from: lastSeen, to: now)
        var left = gap - sinceSeen
        if let exam {
            // An exam date set later pulls cards forward to the day before it.
            let daysLeft = Self.days(from: now, to: exam)
            if daysLeft > 0 { left = min(left, daysLeft - 1) }
        }
        // Never twice on one day.
        return sinceSeen == 0 ? max(left, 1) : left
    }

    static func days(from start: Date, to end: Date) -> Int {
        let calendar = Calendar.current
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: end)).day ?? 0
    }
}
