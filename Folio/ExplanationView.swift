import SwiftUI

/// Claude's explanations of the current slide, above the tray.
struct ExplanationView: View {
    let explanations: [Explanation]
    let onEdit: (Explanation) -> Void
    let onRemove: (Explanation) -> Void
    /// Called with the address of a clicked link.
    let onOpenLink: (String) -> Void

    // `AppStorage` keeps these in the app's settings, so they survive a restart.
    @AppStorage("explanationTextSize") private var textSize = ExplanationFont.defaultSize
    @AppStorage("explanationFont") private var font = ExplanationFont.standard
    @State private var isChoosingFont = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(explanations.enumerated()), id: \.offset) { index, explanation in
                    HStack {
                        Text("Slide \(explanation.slideNumber) explained").font(.headline)
                        Spacer()
                        // One button is enough, because it changes all of them.
                        if index == 0 {
                            Button("Text Size and Font", systemImage: "textformat.size") {
                                isChoosingFont = true
                            }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.plain)
                            .help("Text size and font")
                            .popover(isPresented: $isChoosingFont, arrowEdge: .bottom) { fontOptions }
                        }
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
                    MarkdownText(text: explanation.text, size: textSize, design: font.design)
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

    private var fontOptions: some View {
        Form {
            Stepper("Size: \(Int(textSize))", value: $textSize, in: ExplanationFont.sizes)
            Picker("Font", selection: $font) {
                ForEach(ExplanationFont.allCases, id: \.self) { Text($0.rawValue) }
            }
            Button("Use Default") {
                textSize = ExplanationFont.defaultSize
                font = .standard
            }
        }
        .padding()
        .frame(width: 220)
    }
}

/// The fonts to choose from. All three come with macOS.
enum ExplanationFont: String, CaseIterable {
    case standard = "Standard", serif = "Serif", rounded = "Rounded"

    static let defaultSize = 13.0
    static let sizes = 10.0...28.0

    var design: Font.Design {
        switch self {
        case .standard: .default
        case .serif: .serif
        case .rounded: .rounded
        }
    }
}

/// Shows the Markdown that Claude's answers use most: headings, lists, bold
/// text, links and code. Tables become one line per row.
struct MarkdownText: View {
    let text: String
    var size = ExplanationFont.defaultSize
    var design = Font.Design.default

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(Card.parts(of: text).enumerated()), id: \.offset) { _, part in
                if part.isCode {
                    Text(part.text)
                        .font(.system(size: size - 1, design: .monospaced))
                        .padding(8)
                        .background(.quaternary, in: .rect(cornerRadius: 6))
                } else {
                    Text(Self.styled(part.text, headingFont: .system(size: size, weight: .bold, design: design)))
                }
            }
        }
        .font(.system(size: size, design: design))
    }

    static func styled(_ text: String, headingFont: Font = .headline) -> AttributedString {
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
            if level != nil { styled.font = headingFont }
            if !result.characters.isEmpty { result += AttributedString("\n") }
            result += styled
        }
        return result
    }
}
