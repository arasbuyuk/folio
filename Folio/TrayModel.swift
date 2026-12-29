import SwiftUI

/// The slides collected for copying, in the order they were added.
@Observable
final class TrayModel {
    private(set) var slides: [Slide] = []
    /// True for a moment after copying, so the button can confirm it.
    private(set) var justCopied = false
    var errorMessage: String?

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

    func copyAll() {
        guard !slides.isEmpty else { return }
        do {
            try SlideExporter.copy(slides)
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        justCopied = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            justCopied = false
        }
    }
}
