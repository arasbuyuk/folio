import SwiftUI

/// The slides collected for copying, in the order they were added.
@Observable
final class TrayModel {
    private(set) var slides: [Slide] = []

    func add(_ slide: Slide) {
        guard !contains(slide.id) else { return }
        slides.append(slide)
    }

    func contains(_ id: Slide.ID) -> Bool {
        slides.contains { $0.id == id }
    }

    func remove(_ slide: Slide) {
        slides.removeAll { $0.id == slide.id }
    }

    func clear() {
        slides = []
    }
}
