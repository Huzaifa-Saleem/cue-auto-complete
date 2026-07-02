import SwiftUI

/// A restrained, editorial palette (Notion-like): near-monochrome with warm
/// graphite ink, subtle gray highlights, and a muted accent used sparingly.
enum Theme {
    /// Warm graphite for brand marks and primary icons.
    static let ink = Color(red: 0.23, green: 0.22, blue: 0.20)

    /// Muted accent — used sparingly (active states), never as a flashy fill.
    static let accent = Color(red: 0.16, green: 0.47, blue: 0.80)

    /// Neutral icon color in lists and fields.
    static let icon = Color.secondary

    /// Very subtle row hover / selection background.
    static let selection = Color.primary.opacity(0.06)

    /// Hairline borders / separators.
    static let hairline = Color.primary.opacity(0.08)

    /// Corner radius for panels.
    static let panelRadius: CGFloat = 12
}
