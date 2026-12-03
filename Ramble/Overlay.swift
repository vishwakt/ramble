import AppKit
import SwiftUI

/// A small pill near the bottom of the screen while Ramble listens or works.
/// It never takes focus, so the paste still lands in the app you were using.
@MainActor
final class OverlayController {
    private let panel: NSPanel

    init(state: AppState) {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 300, height: 56),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.contentView = NSHostingView(rootView: OverlayView().environmentObject(state))
    }

    func setVisible(_ visible: Bool) {
        guard visible != panel.isVisible else { return }
        if visible {
            if let screen = NSScreen.main {
                let f = screen.visibleFrame
                panel.setFrameOrigin(NSPoint(x: f.midX - panel.frame.width / 2, y: f.minY + 48))
            }
            panel.orderFrontRegardless()
        } else {
            panel.orderOut(nil)
        }
    }
}

struct OverlayView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        HStack(spacing: 10) {
            if state.status == .recording {
                LevelBars(level: state.audioLevel)
            } else {
                ProgressView().controlSize(.small)
            }
            Text(label).font(.system(size: 13, weight: .medium))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .frame(height: 40)
        .background(Capsule().fill(.black.opacity(0.82)))
        .overlay(Capsule().strokeBorder(.white.opacity(0.15)))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var label: String {
        switch state.status {
        case .recording: state.handsFree ? "Hands-free · tap \(state.hotkeyKey.shortName) to finish" : "Listening"
        case .transcribing: "Transcribing…"
        case .cleaning: "Cleaning up…"
        default: ""
        }
    }
}

/// Five bars that follow the microphone level.
struct LevelBars: View {
    let level: Float
    private let weights: [CGFloat] = [0.5, 0.8, 1, 0.8, 0.5]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(weights.indices, id: \.self) { i in
                Capsule()
                    .fill(.red)
                    .frame(width: 3, height: 4 + 16 * weights[i] * CGFloat(min(1, level * 12)))
            }
        }
        .frame(height: 20)
        .animation(.easeOut(duration: 0.08), value: level)
    }
}
