import AppKit

/// Passes on single keys, such as S or an arrow, pressed while reading.
///
/// A "local monitor" sees each key press before the window does. Returning
/// `nil` uses up the key press; returning the event passes it on as usual.
final class KeyListener {
    enum Key: Equatable {
        case left, right, space, escape
        /// A letter or digit, in lowercase.
        case character(String)
    }

    private var monitor: Any?

    /// `onKey` returns whether it used the key. Its second value is true while
    /// a key is held down.
    func start(for view: NSView, onKey: @escaping (Key, Bool) -> Bool) {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.modifierFlags.isDisjoint(with: [.command, .control, .option]),
                  // Ignore other windows, such as the Open dialog.
                  let window = view.window, event.window === window, window.attachedSheet == nil,
                  // While a text field is being edited, the focused view is an
                  // NSText, so the keys must reach it as normal typing.
                  !(window.firstResponder is NSText),
                  let key = Self.key(for: event)
            else { return event }
            return onKey(key, event.isARepeat) ? nil : event
        }
    }

    private static func key(for event: NSEvent) -> Key? {
        switch event.specialKey {
        case .leftArrow: return .left
        case .rightArrow: return .right
        default: break
        }
        switch event.charactersIgnoringModifiers {
        case " ": return .space
        case "\u{1b}": return .escape
        case let text?: return .character(text.lowercased())
        case nil: return nil
        }
    }
}
