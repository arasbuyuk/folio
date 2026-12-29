import SwiftUI

/// Claude's explanations of the current slide, above the tray.
struct ExplanationView: View {
    let explanations: [Explanation]
    let onEdit: (Explanation) -> Void
    let onRemove: (Explanation) -> Void
    /// Called with the address of a clicked link.
    let onOpenLink: (String) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(explanations.enumerated()), id: \.offset) { _, explanation in
                    HStack {
                        Text("Slide \(explanation.slideNumber) explained").font(.headline)
                        Spacer()
                        Menu("More", systemImage: "ellipsis") {
                            Button("Edit in Note") { onEdit(explanation) }
                            Button("Remove") { onRemove(explanation) }
                        }
                        .labelStyle(.iconOnly)
                        .menuStyle(.button)
                        .buttonStyle(.plain)
                        .menuIndicator(.hidden)
                        .fixedSize()
                    }
                    MarkdownText(text: explanation.text)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .textSelection(.enabled)
        .environment(\.openURL, OpenURLAction { url in
            onOpenLink(url.relativeString)
            return .handled
        })
    }
}

/// Shows the Markdown that Claude's answers use most: headings, lists, bold
/// text, links and code. Tables become one line per row.
struct MarkdownText: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(Card.parts(of: text).enumerated()), id: \.offset) { _, part in
                if part.isCode {
                    Text(part.text)
                        .font(.system(size: 12, design: .monospaced))
                        .padding(8)
                        .background(.quaternary, in: .rect(cornerRadius: 6))
                } else {
                    Text(Self.styled(part.text))
                }
            }
        }
    }

    static func styled(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        var result = AttributedString()
        for line in text.trimmingCharacters(in: .newlines).components(separatedBy: "\n") {
            var line = line
            let indent = line.prefix { $0 == " " }
            let content = line.dropFirst(indent.count)
            let level = Explanation.headingLevel(of: line)
            if let level {
                line = String(line.dropFirst(level + 1))
            } else if content.hasPrefix("- ") || content.hasPrefix("* ") {
                line = indent + "•  " + content.dropFirst(2)
            } else if content.hasPrefix("|") {
                // The line under a table's first row only draws a border.
                if content.allSatisfy({ "|-: ".contains($0) }) { continue }
                line = content.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }.joined(separator: "  |  ")
            }
            var styled = (try? AttributedString(markdown: line, options: options)) ?? AttributedString(line)
            if level != nil { styled.font = .headline }
            if !result.characters.isEmpty { result += AttributedString("\n") }
            result += styled
        }
        return result
    }
}
