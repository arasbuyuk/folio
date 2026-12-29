import SwiftUI

/// The panel under the slides during practice: a question, then its answer.
struct PracticeView: View {
    let practice: PracticeModel
    let onReveal: () -> Void
    let onStop: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            if let card = practice.card {
                HStack {
                    Text("\(practice.queue.count) left").foregroundStyle(.secondary)
                    Spacer()
                    Button("Stop", action: onStop).help("Stop practicing (Esc)")
                }
                .font(.callout)
                ScrollView {
                    VStack(spacing: 12) {
                        content(card.question).font(.title2.weight(.semibold))
                        if practice.isRevealed {
                            Divider()
                            content(card.answer).font(.title3)
                        }
                    }
                    .multilineTextAlignment(.center)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity)
                }
                if practice.isRevealed {
                    HStack {
                        ForEach(Grade.allCases) { grade in
                            Button("\(grade.name) (\(grade.rawValue))") { practice.grade(grade) }
                        }
                    }
                } else {
                    Button("Show Answer (Space)", action: onReveal).buttonStyle(.borderedProminent)
                }
            } else {
                Text(practice.summary).font(.title3).multilineTextAlignment(.center)
                HStack {
                    if practice.canPracticeAnyway {
                        Button("Practice Anyway") { practice.practiceAnyway() }
                    }
                    Button("Done (Esc)", action: onStop).buttonStyle(.borderedProminent)
                }
            }
        }
        .controlSize(.large)
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background)
    }

    private func content(_ text: String) -> some View {
        ForEach(Array(Card.parts(of: text).enumerated()), id: \.offset) { _, part in
            if part.isCode {
                Text(part.text)
                    .font(.system(size: 14, design: .monospaced))
                    .multilineTextAlignment(.leading)
                    .padding(10)
                    .background(.quaternary, in: .rect(cornerRadius: 6))
            } else {
                Text(styled(part.text))
            }
        }
    }

    /// Shows bold text, code and links, and keeps the line breaks.
    private func styled(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        var result = (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
        // The slide is already on screen, so its link doesn't need to work.
        result.link = nil
        return result
    }
}

/// Asks for the exam date of a folder.
struct ExamDateView: View {
    let practice: PracticeModel
    let folder: URL
    @State private var date: Date
    @Environment(\.dismiss) private var dismiss

    init(practice: PracticeModel, folder: URL) {
        self.practice = practice
        self.folder = folder
        _date = State(initialValue: practice.examDate(ofFolder: folder) ?? .now.addingTimeInterval(14 * 24 * 60 * 60))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Exam date for “\(folder.lastPathComponent)”").font(.headline)
            Text("Every card in this folder comes up at least once more before the exam.")
                .foregroundStyle(.secondary)
            DatePicker("Exam date", selection: $date, in: Date.now..., displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
            HStack {
                if practice.examDate(ofFolder: folder) != nil {
                    Button("Remove Date") {
                        practice.setExamDate(nil, ofFolder: folder)
                        dismiss()
                    }
                }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Set Date") {
                    practice.setExamDate(date, ofFolder: folder)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 340)
    }
}
