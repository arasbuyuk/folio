import SwiftUI

/// The window for adding, changing and deleting prompts. It works on a copy, so
/// nothing changes until Save.
struct PromptsEditor: View {
    let store: PromptStore
    private let original: PromptStore.Edit
    @State private var edit: PromptStore.Edit
    @State private var selection: Prompt.ID?
    @State private var isAskingToDiscard = false
    @State private var errorMessage: String?
    @FocusState private var isNameFocused: Bool
    @Environment(\.dismiss) private var dismiss

    init(store: PromptStore, edit: PromptStore.Edit) {
        self.store = store
        original = edit
        _edit = State(initialValue: edit)
        _selection = State(initialValue: edit.prompts.first?.id)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                list.frame(width: 220)
                Divider()
                if let index = edit.prompts.firstIndex(where: { $0.id == selection }) {
                    // A new identity for each prompt, so that Cmd+Z can't put
                    // one prompt's text into another.
                    fields(for: $edit.prompts[index]).id(selection)
                } else {
                    ContentUnavailableView("No prompt selected", systemImage: "text.quote",
                                           description: Text("Choose one on the left, or add your own."))
                }
            }
            Divider()
            HStack {
                Text(edit.problem ?? "").foregroundStyle(.secondary)
                Spacer()
                Button("Cancel", role: .cancel) {
                    if edit == original { dismiss() } else { isAskingToDiscard = true }
                }
                .keyboardShortcut(.cancelAction)
                // Not the Return key, which is needed for typing.
                Button("Save", action: save)
                    .keyboardShortcut("s")
                    .buttonStyle(.borderedProminent)
                    .disabled(edit.problem != nil || edit == original)
            }
            .padding(12)
        }
        .frame(width: 780, height: 520)
        .onAppear { if store.startsWithNewPrompt { add() } }
        .confirmationDialog("Discard your changes to the prompts?", isPresented: $isAskingToDiscard) {
            Button("Discard Changes", role: .destructive) { dismiss() }
            Button("Keep Editing", role: .cancel) {}
        }
        .alert("The prompts were not saved", isPresented: Binding { errorMessage != nil } set: { if !$0 { errorMessage = nil } }) {
            Button("OK") {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var list: some View {
        List(selection: $selection) {
            ForEach(edit.prompts) { prompt in
                Text(prompt.title.isEmpty ? "No name" : prompt.title)
                    .foregroundStyle(prompt.title.isEmpty ? .secondary : .primary)
                    .lineLimit(1)
            }
            // Drag to change the order in the menu.
            .onMove { edit.prompts.move(fromOffsets: $0, toOffset: $1) }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack {
                Button("Add Prompt", systemImage: "plus", action: add)
                Spacer()
                Button("Delete Prompt", systemImage: "trash", action: delete)
                    .labelStyle(.iconOnly)
                    .disabled(selection == nil)
                    .help("Delete the selected prompt")
            }
            .buttonStyle(.borderless)
            .padding(10)
            .background(.bar)
        }
    }

    private func fields(for prompt: Binding<Prompt>) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Name", text: prompt.title, prompt: Text("Name, such as Compare Two Slides"))
                .textFieldStyle(.roundedBorder)
                .font(.headline)
                .focused($isNameFocused)
            TextEditor(text: prompt.text)
                .font(.body)
                .padding(6)
                .background(.background, in: .rect(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(.separator))
            Text("Write {note} where your note for the open lecture should go.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(14)
    }

    private func add() {
        let prompt = Prompt(title: "", text: "")
        edit.prompts.append(prompt)
        selection = prompt.id
        // The name field exists only after the window is drawn again.
        Task { isNameFocused = true }
    }

    private func delete() {
        guard let index = edit.prompts.firstIndex(where: { $0.id == selection }) else { return }
        edit.prompts.remove(at: index)
        selection = edit.prompts.isEmpty ? nil : edit.prompts[min(index, edit.prompts.count - 1)].id
    }

    private func save() {
        do {
            try store.save(edit)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
