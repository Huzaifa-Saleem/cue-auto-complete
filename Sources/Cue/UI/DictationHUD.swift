import AppKit
import SwiftUI

final class DictationHUDModel: ObservableObject {
    enum State: Equatable {
        case listening
        case preparing
        case transcribing
        case error(String)
    }
    @Published var state: State = .listening
}

struct DictationHUDView: View {
    @ObservedObject var model: DictationHUDModel

    var body: some View {
        HStack(spacing: 9) {
            switch model.state {
            case .listening:
                Image(systemName: "mic.fill").foregroundStyle(.red).symbolEffect(.pulse, options: .repeating)
                Text("Listening… ⌃⌥D to stop")
            case .preparing:
                ProgressView().controlSize(.small)
                Text("Preparing voice model… (one-time download)")
            case .transcribing:
                ProgressView().controlSize(.small)
                Text("Transcribing…")
            case .error(let message):
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                Text(message)
            }
        }
        .font(.callout)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.regularMaterial)
        .clipShape(Capsule())
        .overlay(Capsule().strokeBorder(.primary.opacity(0.08)))
        .fixedSize()
    }
}

/// A small, non-activating status pill shown while dictating, positioned at the
/// bottom-center of the active screen. Never takes focus (so injection into the
/// target field works).
final class DictationHUD {
    private let panel = OverlayPanel()
    private let model = DictationHUDModel()
    private var hosting: NSHostingView<DictationHUDView>?

    func show(_ state: DictationHUDModel.State) {
        model.state = state
        if hosting == nil {
            let view = NSHostingView(rootView: DictationHUDView(model: model))
            panel.contentView = view
            hosting = view
        }
        hosting?.layoutSubtreeIfNeeded()
        let size = hosting?.fittingSize ?? NSSize(width: 240, height: 44)
        panel.setContentSize(size)
        position(size: size)
        panel.orderFrontRegardless()
    }

    func hide() {
        panel.orderOut(nil)
    }

    private func position(size: NSSize) {
        let mouse = NSEvent.mouseLocation
        let screen = (NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main)?.visibleFrame ?? .zero
        let origin = NSPoint(x: screen.midX - size.width / 2, y: screen.minY + 90)
        panel.setFrameOrigin(origin)
    }
}
