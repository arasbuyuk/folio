import AppKit

/// Makes the lines between the panels easier to drag. macOS lets you grab them
/// only within about 3 points. SwiftUI owns these split views and has no setting
/// for that, so this moves a click near a line onto the line.
final class DividerGrip {
    /// How far from the line it can still be grabbed, on both sides.
    static let reach: CGFloat = 7
    private var monitor: Any?
    private var isShowingCursor = false

    func start(for view: NSView) {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .mouseMoved, .cursorUpdate]) { [weak self, weak view] event in
            guard let self, let window = view?.window, event.window === window else { return event }
            // Not all panels report mouse movements by themselves.
            window.acceptsMouseMovedEvents = true
            let divider = window.attachedSheet == nil ? Self.divider(at: event.locationInWindow, in: window) : nil
            if event.type == .leftMouseDown {
                return divider.flatMap { Self.event(event, movedTo: $0.point) } ?? event
            }
            if let divider {
                (divider.isVertical ? NSCursor.resizeLeftRight : .resizeUpDown).set()
                isShowingCursor = true
                // Used up, or the slide or text below would set its own cursor.
                return nil
            }
            if isShowingCursor {
                isShowingCursor = false
                NSCursor.arrow.set()
            }
            return event
        }
    }

    /// The line near a point, and the closest point on it. All in the window's
    /// coordinates.
    static func divider(at point: CGPoint, in window: NSWindow) -> (point: CGPoint, isVertical: Bool)? {
        // The buttons at the top of the window need all of their space.
        guard window.contentLayoutRect.contains(point), let root = window.contentView?.superview,
              let hit = root.hitTest(root.convert(point, from: nil)), !(hit is NSScroller) else { return nil }
        // Only split views around the point: a sidebar lies on top of others.
        var view: NSView? = hit
        while let current = view {
            if let split = current as? NSSplitView, let found = divider(at: point, in: split) { return found }
            view = current.superview
        }
        return nil
    }

    private static func divider(at point: CGPoint, in split: NSSplitView) -> (point: CGPoint, isVertical: Bool)? {
        let panes = split.arrangedSubviews
        var local = split.convert(point, from: nil)
        for (first, second) in zip(panes, panes.dropFirst()) where !split.isSubviewCollapsed(first) && !split.isSubviewCollapsed(second) {
            let line = split.isVertical
                ? position(first.frame.minX, first.frame.maxX, second.frame.minX)
                : position(first.frame.minY, first.frame.maxY, second.frame.minY)
            guard abs((split.isVertical ? local.x : local.y) - line) <= reach else { continue }
            if split.isVertical { local.x = line } else { local.y = line }
            return (split.convert(local, to: nil), split.isVertical)
        }
        return nil
    }

    /// Slides continue behind the columns beside them, so the line is where the
    /// column ends and not always where both panels meet.
    private static func position(_ firstStart: CGFloat, _ firstEnd: CGFloat, _ secondStart: CGFloat) -> CGFloat {
        secondStart <= firstStart ? firstEnd : secondStart
    }

    private static func event(_ event: NSEvent, movedTo point: CGPoint) -> NSEvent? {
        NSEvent.mouseEvent(with: event.type, location: point, modifierFlags: event.modifierFlags, timestamp: event.timestamp,
                           windowNumber: event.windowNumber, context: nil, eventNumber: event.eventNumber,
                           clickCount: event.clickCount, pressure: event.pressure)
    }
}
