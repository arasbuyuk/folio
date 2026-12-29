import SwiftUI

/// A plain-text editor for the note. It is AppKit's `NSTextView`, because
/// SwiftUI's `TextEditor` can't insert at the cursor or make links clickable.
struct MarkdownEditor: NSViewRepresentable {
    let note: NoteModel
    /// Called with the address of a clicked link.
    let onOpenLink: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(note: note, onOpenLink: onOpenLink) }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        let textView = scrollView.documentView as! NSTextView
        textView.delegate = context.coordinator
        context.coordinator.watchUndo(in: textView)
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
            context.coordinator.styleLinks(in: textView)
            // Undo must not bring back text from another PDF's note.
            context.coordinator.undoManager.removeAllActions()
        }
        if let line = note.pendingSearch {
            Task {
                guard note.pendingSearch == line else { return }
                note.pendingSearch = nil
                if note.isEditingFoundText { textView.window?.makeFirstResponder(textView) }
                note.isEditingFoundText = false
                let range = (textView.string as NSString).range(of: line)
                guard range.location != NSNotFound else { return }
                textView.setSelectedRange(range)
                textView.scrollRangeToVisible(range)
                textView.showFindIndicator(for: range)
            }
        }
        if let insertion = note.pendingInsertion {
            // Wait until SwiftUI is done updating before changing the model.
            Task {
                guard note.pendingInsertion == insertion else { return }
                note.pendingInsertion = nil
                let end = NSRange(location: (textView.string as NSString).length, length: 0)
                textView.insertText(insertion.text, replacementRange: insertion.isAtEnd ? end : textView.selectedRange())
                textView.scrollRangeToVisible(textView.selectedRange())
                textView.window?.makeFirstResponder(textView)
            }
        }
    }

    /// The text view reports back to this object, its "delegate".
    final class Coordinator: NSObject, NSTextViewDelegate {
        static let font = NSFont.systemFont(ofSize: 14)
        let undoManager = UndoManager()
        private weak var textView: NSTextView?
        private let note: NoteModel
        private let onOpenLink: (String) -> Void

        init(note: NoteModel, onOpenLink: @escaping (String) -> Void) {
            self.note = note
            self.onOpenLink = onOpenLink
        }

        func undoManager(for view: NSTextView) -> UndoManager? { undoManager }

        /// Undo and redo don't always report a text change, which would leave
        /// the undone text in the saved note. So listen for them as well.
        func watchUndo(in textView: NSTextView) {
            self.textView = textView
            for name in [Notification.Name.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
                NotificationCenter.default.addObserver(
                    self, selector: #selector(didUndoOrRedo), name: name, object: undoManager)
            }
        }

        @objc private func didUndoOrRedo() {
            guard let textView else { return }
            note.text = textView.string
            styleLinks(in: textView)
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            note.text = textView.string
            styleLinks(in: textView)
        }

        /// Marks Markdown links as clickable. This only changes how the text
        /// looks; the file still holds plain Markdown.
        func styleLinks(in textView: NSTextView) {
            guard let storage = textView.textStorage else { return }
            storage.beginEditing()
            storage.removeAttribute(.link, range: NSRange(location: 0, length: storage.length))
            for link in SlideLink.links(in: textView.string) {
                storage.addAttribute(.link, value: link.address, range: link.range)
            }
            storage.endEditing()
            // Text typed right after a link must not become part of it.
            textView.typingAttributes = [.font: Self.font, .foregroundColor: NSColor.textColor]
        }

        func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
            guard let address = link as? String else { return false }
            onOpenLink(address)
            return true
        }
    }
}
