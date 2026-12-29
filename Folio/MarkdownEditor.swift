import SwiftUI

/// A plain-text editor for the note. It is AppKit's `NSTextView`, because
/// SwiftUI's `TextEditor` can't insert at the cursor or make links clickable.
struct MarkdownEditor: NSViewRepresentable {
    let note: NoteModel

    func makeCoordinator() -> Coordinator { Coordinator(note: note) }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        let textView = scrollView.documentView as! NSTextView
        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.allowsUndo = true
        textView.font = Coordinator.font
        textView.textContainerInset = NSSize(width: 12, height: 12)
        // Markdown needs the plain characters that were typed.
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        return scrollView
    }

    /// SwiftUI calls this when a value read here changes in the model.
    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        let textView = scrollView.documentView as! NSTextView
        if textView.string != note.text {
            textView.string = note.text
            // Undo must not bring back text from another PDF's note.
            context.coordinator.undoManager.removeAllActions()
        }
        if let insertion = note.pendingInsertion {
            // Wait until SwiftUI is done updating before changing the model.
            Task {
                guard note.pendingInsertion == insertion else { return }
                note.pendingInsertion = nil
                textView.insertText(insertion, replacementRange: textView.selectedRange())
                textView.window?.makeFirstResponder(textView)
            }
        }
    }

    /// The text view reports back to this object, its "delegate".
    final class Coordinator: NSObject, NSTextViewDelegate {
        static let font = NSFont.systemFont(ofSize: 14)
        let undoManager = UndoManager()
        private let note: NoteModel

        init(note: NoteModel) {
            self.note = note
        }

        func undoManager(for view: NSTextView) -> UndoManager? { undoManager }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            note.text = textView.string
        }
    }
}
