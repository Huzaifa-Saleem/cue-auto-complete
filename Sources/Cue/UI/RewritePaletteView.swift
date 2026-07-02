import SwiftUI

/// State for the rewrite palette.
final class RewritePaletteModel: ObservableObject {
    enum State: Equatable {
        case actions
        case loading(RewriteAction)
        case error(String)
    }

    @Published var state: State = .actions
    @Published var preview: String = ""

    var onPick: (RewriteAction) -> Void = { _ in }
    var onCancel: () -> Void = {}
}

/// A Spotlight-style palette listing text transformations.
struct RewritePaletteView: View {
    @ObservedObject var model: RewritePaletteModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if !model.preview.isEmpty {
                Text(model.preview)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 8)
            }
            Divider()
            content
        }
        .frame(width: 330)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.hairline))
        .tint(Theme.accent.solid)
        // Esc cancels.
        .background(
            Button("", action: model.onCancel).keyboardShortcut(.cancelAction).hidden()
        )
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "text.cursor").foregroundStyle(Theme.ink)
            Text("Rewrite with \(AppInfo.name)").font(.headline)
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    @ViewBuilder private var content: some View {
        switch model.state {
        case .actions:
            VStack(spacing: 0) {
                ForEach(Array(RewriteAction.allCases.enumerated()), id: \.element.id) { index, action in
                    actionRow(action, number: index + 1)
                }
            }
            .padding(.vertical, 6)
        case .loading(let action):
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text("\(action.title)…").foregroundStyle(.secondary)
                Spacer()
            }
            .padding(14)
        case .error(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
                .font(.callout)
                .padding(14)
        }
    }

    private func actionRow(_ action: RewriteAction, number: Int) -> some View {
        Button {
            model.onPick(action)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: action.icon)
                    .frame(width: 22)
                    .foregroundStyle(Theme.icon)
                Text(action.title)
                Spacer()
                if number <= 9 {
                    Text("\(number)")
                        .font(.caption.monospaced())
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 4))
                }
            }
            .contentShape(Rectangle())
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
        }
        .buttonStyle(HoverRowStyle())
        .keyboardShortcut(number <= 9 ? KeyEquivalent(Character("\(number)")) : .init(" "), modifiers: [])
    }
}

/// A row button that highlights on hover/press.
private struct HoverRowStyle: ButtonStyle {
    @State private var hovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background((hovering || configuration.isPressed) ? Theme.accentSoft : .clear)
            .onHover { h in withAnimation(Theme.snappy) { hovering = h } }
    }
}
