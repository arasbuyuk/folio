import SwiftUI

/// Searches every lecture and note in the folder.
struct SearchView: View {
    @Bindable var index: LibraryIndex
    let folder: FolderModel
    let onOpen: (SearchResult) -> Void
    @FocusState private var isFocused: Bool

    /// Searching again when any of these changes keeps the results current.
    private struct Trigger: Equatable {
        let query: String
        let version: Int
    }

    var body: some View {
        VStack(spacing: 0) {
            TextField("Search all lectures", text: $index.query)
                .textFieldStyle(.roundedBorder)
                .focused($isFocused)
                .padding([.horizontal, .bottom], 8)
            results
            if let progress = index.progress {
                Text(progress)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .padding(6)
            }
        }
        .onAppear { isFocused = true }
        .onChange(of: index.focusRequests) { isFocused = true }
        .task(id: Trigger(query: index.query, version: index.version)) {
            try? await Task.sleep(for: .milliseconds(200))
            if !Task.isCancelled { await index.search() }
        }
    }

    @ViewBuilder private var results: some View {
        if folder.root == nil {
            ContentUnavailableView {
                Label("No folder chosen", systemImage: "folder")
            } description: {
                Text("Choose the folder that holds your lectures to search all of them.")
            } actions: {
                Button("Choose Folder…") { folder.showChoosePanel() }
            }
        } else if index.groups.isEmpty {
            if index.answeredQuery.isEmpty {
                ContentUnavailableView("Search all lectures", systemImage: "magnifyingglass",
                                       description: Text("Finds slides and notes that contain every word you type."))
            } else {
                ContentUnavailableView.search(text: index.answeredQuery)
            }
        } else {
            List {
                ForEach(index.groups) { group in
                    Section(group.file.isNote ? "\(group.file.name) (note)" : group.file.name) {
                        ForEach(group.results) { result in
                            Button { onOpen(result) } label: { row(result) }
                                .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private func row(_ result: SearchResult) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            if let number = result.slideNumber {
                Text("Slide \(number)").font(.caption).foregroundStyle(.secondary)
            }
            Text(emphasized(result.line)).lineLimit(3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }

    /// The line with the words that were searched for in bold.
    private func emphasized(_ line: String) -> AttributedString {
        var text = AttributedString(line)
        for word in index.answeredQuery.split(separator: " ") {
            if let range = text.range(of: word, options: [.caseInsensitive, .diacriticInsensitive]) {
                text[range].inlinePresentationIntent = .stronglyEmphasized
            }
        }
        return text
    }
}
