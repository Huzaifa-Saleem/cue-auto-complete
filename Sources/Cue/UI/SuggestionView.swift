import SwiftUI

/// The ghost-text suggestion rendered inside the overlay panel. Styled as dimmed
/// inline text so it reads like a natural continuation of what the user typed.
/// A faint shadow keeps it legible over both light and dark app backgrounds.
struct SuggestionView: View {
    let text: String
    let fontSize: CGFloat

    var body: some View {
        Text(text)
            .font(.system(size: fontSize))
            .foregroundStyle(Color.primary.opacity(0.5))
            .shadow(color: Color.black.opacity(0.18), radius: 0.5, x: 0, y: 0.5)
            .lineLimit(1)
            .truncationMode(.tail)
            .fixedSize()
            .allowsHitTesting(false)
            .padding(.horizontal, 1)
    }
}
