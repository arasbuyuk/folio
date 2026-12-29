import AppKit

/// Handles the reader's single-key shortcuts: S, H, left arrow and right arrow.
///
/// A "local monitor" sees each key press before the window does. Returning
/// `nil` uses up the key press; returning the event passes it on as usual.
final class KeyListener {
    private var monitor: Any?

    func start(
        for view: NSView,
        onAddSlide: @escaping () -> Void,
        onHighlight: @escaping () -> Void,
        onPreviousSlide: @escaping () -> Void,
        onNextSlide: @escaping () -> Void
    ) {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.modifierFlags.isDisjoint(with: [.command, .control, .option]),
                  // Ignore other windows, such as the Open dialog.
                  let window = view.window, event.window === window, window.attachedSheet == nil,
                  // While a text field is being edited, the focused view is an
                  // NSText, so the keys must reach it as normal typing.
                  !(window.firstResponder is NSText)
            else { return event }

            // Holding an arrow key keeps moving; holding S or H acts only once.
            if event.specialKey == .leftArrow {
                onPreviousSlide()
            } else if event.specialKey == .rightArrow {
                onNextSlide()
            } else if event.charactersIgnoringModifiers?.lowercased() == "s" {
                if !event.isARepeat { onAddSlide() }
            } else if event.charactersIgnoringModifiers?.lowercased() == "h" {
                if !event.isARepeat { onHighlight() }
            } else {
                return event
            }
            return nil
        }
    }
}
