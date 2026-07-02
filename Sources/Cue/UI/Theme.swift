import SwiftUI

/// Selectable accent, Arc-"spaces" style: a gradient plus a solid lead color.
/// The base UI stays restrained; the accent adds tasteful color to primary
/// actions and hero/onboarding surfaces.
enum AccentPreset: String, CaseIterable, Identifiable {
    case graphite, blue, violet, sunset, forest, rose

    var id: String { rawValue }

    var name: String {
        switch self {
        case .graphite: return "Graphite"
        case .blue:     return "Blue"
        case .violet:   return "Violet"
        case .sunset:   return "Sunset"
        case .forest:   return "Forest"
        case .rose:     return "Rose"
        }
    }

    /// Two-stop gradient colors.
    var stops: [Color] {
        switch self {
        case .graphite: return [c(0.36, 0.36, 0.34), c(0.22, 0.22, 0.21)]
        case .blue:     return [c(0.25, 0.52, 0.96), c(0.14, 0.36, 0.86)]
        case .violet:   return [c(0.55, 0.42, 0.98), c(0.72, 0.40, 0.86)]
        case .sunset:   return [c(1.00, 0.56, 0.36), c(0.98, 0.34, 0.52)]
        case .forest:   return [c(0.28, 0.72, 0.47), c(0.16, 0.55, 0.42)]
        case .rose:     return [c(0.97, 0.42, 0.56), c(0.78, 0.40, 0.84)]
        }
    }

    var solid: Color { stops[0] }

    var gradient: LinearGradient {
        LinearGradient(colors: stops, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private func c(_ r: Double, _ g: Double, _ b: Double) -> Color {
        Color(.sRGB, red: r, green: g, blue: b, opacity: 1)
    }
}

/// A restrained, editorial palette with a configurable accent, plus motion
/// primitives tuned for Arc-like fluidity.
enum Theme {
    /// Warm graphite for brand marks.
    static let ink = Color(red: 0.23, green: 0.22, blue: 0.20)

    /// Neutral icon color in lists and fields.
    static let icon = Color.secondary

    /// Very subtle row hover / selection background.
    static let selection = Color.primary.opacity(0.06)

    /// Hairline borders / separators.
    static let hairline = Color.primary.opacity(0.08)

    static let panelRadius: CGFloat = 12

    /// The active accent (reads the user's choice).
    static var accent: AccentPreset { AppSettings.shared.accentPreset }

    /// A soft accent tint for selected rows — a touch of color, still subtle.
    static var accentSoft: Color { accent.solid.opacity(0.15) }

    // MARK: - Motion

    static let spring = Animation.spring(response: 0.42, dampingFraction: 0.82)
    static let snappy = Animation.spring(response: 0.28, dampingFraction: 0.86)
    static let smooth = Animation.easeInOut(duration: 0.28)
    static let bouncy = Animation.spring(response: 0.5, dampingFraction: 0.68)
}
