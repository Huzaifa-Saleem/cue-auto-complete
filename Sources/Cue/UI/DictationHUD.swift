import AppKit
import SwiftUI

final class DictationHUDModel: ObservableObject {
    enum State { case listening, transcribing }
    @Published var state: State = .listening
}

struct DictationHUDView: View {
    @ObservedObject var model: DictationHUDModel

    var body: some View {
        HStack(spacing: 9) {
            switch model.state {
            case .listening:
                Image(systemName: "mic.fill")
                    .foregroundStyle(.red)
                    .symbolEffect(.pulse, options: .repeating)
                Text("Listening… ⌃⌥D to stop")
            case .transcribing:
                ProgressView().controlSize(.small)
                Text("Transcribing…")
            }
        }
        .font(.callout)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.regularMaterial)
        .clipShape(Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.08)))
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
        let size = hosting?.fittingSize ?? NSSize(width: 220, height: 44)
        panel.setContentSize(size)
        position(size: size)
        panel.orderFrontRegardless()
    }

    func hide() {
        panel.orderOut(nil)
    }

    private func position(size: NSSize) {
        let screen = NSScreen.main?.visibleFrame ?? .zero
        let origin = NSPoint(x: screen.midX - size.width / 2, y: screen.minY + 90)
        panel.setFrameOrigin(origin)
    }
}
