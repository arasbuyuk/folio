import AppKit

/// The three highlight colors, each with a meaning.
nonisolated enum HighlightColor: String, CaseIterable, Identifiable {
    case important, unclear, definition

    var id: Self { self }
    var name: String { rawValue.capitalized }
    /// The key that highlights in this color: 1, 2 or 3.
    var key: String { String(Self.allCases.firstIndex(of: self)! + 1) }

    var color: NSColor {
        switch self {
        case .important: NSColor(srgbRed: 1, green: 0.85, blue: 0.2, alpha: 1)
        case .unclear: NSColor(srgbRed: 1, green: 0.6, blue: 0.6, alpha: 1)
        case .definition: NSColor(srgbRed: 0.55, green: 0.8, blue: 1, alpha: 1)
        }
    }

    /// The closest of the three, because PDFs store colors slightly rounded and
    /// other apps use colors of their own.
    init(closestTo color: NSColor) {
        func distance(_ other: HighlightColor) -> CGFloat {
            guard let a = color.usingColorSpace(.sRGB), let b = other.color.usingColorSpace(.sRGB) else { return 0 }
            return abs(a.redComponent - b.redComponent) + abs(a.greenComponent - b.greenComponent) + abs(a.blueComponent - b.blueComponent)
        }
        self = Self.allCases.min { distance($0) < distance($1) }!
    }
}
