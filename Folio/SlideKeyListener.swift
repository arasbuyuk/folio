import AppKit

/// Runs an action when S is pressed on its own in the reader window.
///
/// A "local monitor" sees each key press before the window does. Returning
/// `nil` uses up the key press; returning the event passes it on as usual.
final class SlideKeyListener {
    private var monitor: Any?

    func start(for view: NSView, action: @escaping () -> Void) {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.charactersIgnoringModifiers?.lowercased() == "s",
                  event.modifierFlags.isDisjoint(with: [.command, .control, .option]),
                  // Ignore other windows, such as the Open dialog.
                  let window = view.window, event.window === window, window.attachedSheet == nil,
                  // While a text field is being edited, the focused view is an
                  // NSText, so S must reach it as a normal letter.
                  !(window.firstResponder is NSText)
            else { return event }

            if !event.isARepeat { action() }
            return nil
        }
    }
}
