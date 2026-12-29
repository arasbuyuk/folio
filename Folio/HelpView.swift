import SwiftUI

/// The help window: topics on the left, what they explain on the right.
struct HelpView: View {
    @State private var selection: HelpTopic.ID? = HelpTopic.all[0].id
    @State private var query = ""

    private let version = AppInfo(of: Bundle.main.bundleURL)?.version ?? ""

    private var topics: [HelpTopic] {
        let isSearching = !query.allSatisfy(\.isWhitespace)
        return isSearching ? HelpTopic.matching(query) : HelpTopic.all.filter { $0.id == selection }
    }

    var body: some View {
        NavigationSplitView {
            List(HelpTopic.all, selection: $selection) { topic in
                Label(topic.title, systemImage: topic.symbol)
            }
            .navigationSplitViewColumnWidth(210)
            .safeAreaInset(edge: .bottom) {
                Text("Folio \(version)")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .padding(10)
            }
        } detail: {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    ForEach(topics) { section($0) }
                }
                .padding(24)
                .frame(maxWidth: 640, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            // Starts at the top again for another topic.
            .id(selection)
            .overlay {
                if topics.isEmpty { ContentUnavailableView.search(text: query) }
            }
        }
        .searchable(text: $query, prompt: "Search help")
        .onChange(of: selection) { query = "" }
        .frame(minWidth: 640, minHeight: 420)
    }

    private func section(_ topic: HelpTopic) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(topic.title).font(.title.bold())
            ForEach(topic.items) { item in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(item.title).font(.headline)
                        Spacer()
                        if !item.keys.isEmpty {
                            Text(item.keys)
                                .font(.callout.weight(.medium))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(.quaternary, in: .rect(cornerRadius: 5))
                        }
                    }
                    // `LocalizedStringKey` reads the Markdown in the text.
                    Text(LocalizedStringKey(item.text)).foregroundStyle(.secondary)
                }
                Divider()
            }
        }
        .textSelection(.enabled)
    }
}

/// The entry in the Help menu.
struct HelpButton: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Folio Help") { openWindow(id: "help") }
            .keyboardShortcut("?")
    }
}
