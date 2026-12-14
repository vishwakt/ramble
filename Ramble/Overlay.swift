import AppKit
import SwiftUI

/// The pill near the bottom of the screen while Ramble listens or works, and (unless hidden) a tiny one
/// there in between, lit when Ramble is ready.
/// Neither takes focus, so the paste still lands in the app you were using. The dictation pill lets
/// clicks pass through; the tiny one takes a right-click, to hide it.
@MainActor
final class OverlayController {
    private let model = OverlayModel()
    private let dictation: FloatingPanel
    private let idle: FloatingPanel

    init(state: AppState) {
        dictation = FloatingPanel(size: NSSize(width: 440, height: 76), clickable: false,
                                  content: NSHostingView(rootView: OverlayView(model: model).environmentObject(state)))
        idle = FloatingPanel(size: NSSize(width: 64, height: 25), clickable: true,
                             content: NSHostingView(rootView: IdlePillMenu().environmentObject(state)))
        dictation.onHidden = { [model] in model.isShown = false }  // removes the animated view while hidden
    }

    /// `active`: Ramble is listening, working or has a message. `idle`: show the tiny pill otherwise.
    func update(active: Bool, idle showIdle: Bool) {
        if active { model.isShown = true }
        dictation.show(active, bottom: 20)
        idle.show(showIdle && !active, bottom: 14)  // just above the Dock
    }
}

/// A borderless panel above other windows on every Space, faded in and out.
@MainActor
private final class FloatingPanel {
    private let panel: NSPanel
    private var wantsVisible = false
    var onHidden: (() -> Void)?

    init(size: NSSize, clickable: Bool, content: NSView) {
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false  // the pills draw their own soft shadows
        panel.level = .statusBar
        panel.ignoresMouseEvents = !clickable
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.alphaValue = 0
        panel.contentView = content
    }

    /// `bottom`: the gap between the panel and the bottom of the screen's usable area (above the Dock).
    func show(_ visible: Bool, bottom: CGFloat) {
        // On the screen with the pointer, as it appears. NSScreen.main is the built-in display for an app
        // that is never active, so with a second display the pill could show where you are not looking.
        if visible, !wantsVisible, let screen = NSScreen.screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) })
            ?? NSScreen.main {
            let f = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: f.midX - panel.frame.width / 2, y: f.minY + bottom))
        }
        guard visible != wantsVisible else { return }
        wantsVisible = visible
        if visible {
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.16
                panel.animator().alphaValue = 1
            }
        } else {
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.22
                panel.animator().alphaValue = 0
            }, completionHandler: { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, !self.wantsVisible else { return }
                    self.panel.orderOut(nil)
                    self.onHidden?()
                }
            })
        }
    }
}

@MainActor
final class OverlayModel: ObservableObject {
    @Published var isShown = false
}

/// The tiny pill, with a right-click menu to hide it for an hour or for good.
struct IdlePillMenu: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        IdlePill(ready: state.isReady)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())  // a bigger target than the pill itself
            .help(state.isReady ? "Ramble is ready · right-click to hide" : "Ramble is loading")
            .contextMenu {
                Button("Hide for an Hour") { state.hideIdlePill(for: .seconds(3600)) }
                Button("Don't Show Again") { state.showIdlePill = false }
                Divider()
                Button("Settings…") { Windows.showSettings(state) }
            }
    }
}

/// Reads the app state and drives the pill once per display frame while Ramble listens or works.
struct OverlayView: View {
    @ObservedObject var model: OverlayModel
    @EnvironmentObject var state: AppState
    @State private var motion = WaveMotion()

    var body: some View {
        ZStack {
            if model.isShown, let mode = liveMode {
                TimelineView(.animation) { timeline in
                    let time = timeline.date.timeIntervalSinceReferenceDate
                    let level: Float? = mode.isWorking ? nil : mode == .starting ? 0 : state.audioLevel
                    Pill(mode: mode, wave: motion.step(level: level, at: time), time: time)
                }
                .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.78), value: liveMode == nil)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var liveMode: PillMode? {
        if let message = state.announcement, ![.recording, .transcribing, .cleaning].contains(state.status) {
            return .message(message)
        }
        return switch state.status {
        case .recording where !state.micLive: .starting
        case .recording: state.handsFree ? .handsFree(key: state.hotkeyKey.shortName) : .listening
        case .transcribing: .working("Transcribing")
        case .cleaning: .working("Cleaning up")
        default: nil
        }
    }
}

/// The tiny pill between dictations: faint while the models load, lit once Ramble is ready.
/// Still, so nothing redraws between dictations.
struct IdlePill: View {
    let ready: Bool

    var body: some View {
        Capsule()
            .fill(Color(white: 0.07).opacity(ready ? 0.85 : 0.45))
            .overlay {
                Capsule().strokeBorder(
                    ready
                        ? AnyShapeStyle(LinearGradient(colors: PillStyle.colors.map { Color(nsColor: $0).opacity(0.7) },
                                                       startPoint: .leading, endPoint: .trailing))
                        : AnyShapeStyle(Color.white.opacity(0.18)),
                    lineWidth: 1)
            }
            .frame(width: 40, height: 9)
            .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
            .animation(.easeInOut(duration: 0.4), value: ready)
    }
}

enum PillMode: Equatable {
    case starting  // the key is down but the microphone is not live yet
    case listening
    case handsFree(key: String)
    case working(String)
    case message(String)  // a notice such as "Ramble is ready", with a calm wave

    var isHandsFree: Bool { if case .handsFree = self { true } else { false } }
    var isWorking: Bool {
        switch self {
        case .working, .message: true
        default: false
        }
    }
}

/// How tall the wave is and where each of its lines is in its swing.
struct WaveState {
    var amplitude: CGFloat = 0
    var phases: [Double] = [0, 1.7, 3.4]
}

/// Moves the wave with your voice: it swells quickly when you speak and settles gently when you stop.
final class WaveMotion {
    private var wave = WaveState()
    private var lastTime: Double?
    private var peak = -30.0

    /// `level` is the microphone RMS while listening, or nil while Ramble works (a slow, quiet ripple).
    func step(level: Float?, at time: Double) -> WaveState {
        let dt = min(0.1, max(0, time - (lastTime ?? time)))
        lastTime = time
        let target = level.map { normalize($0, dt: dt) } ?? 0.15
        let tau = target > wave.amplitude ? 0.025 : 0.18
        wave.amplitude += (target - wave.amplitude) * CGFloat(1 - exp(-dt / tau))
        let pace = level == nil ? 0.6 : 1.2 + 3.8 * Double(wave.amplitude)  // much livelier when louder
        for (i, speed) in [3.2, -2.4, 1.9].enumerated() {
            wave.phases[i] += dt * speed * pace
        }
        return wave
    }

    /// Automatic gain: scales to your recent peaks, so a quiet mic and a loud one both get a natural range.
    private func normalize(_ rms: Float, dt: Double) -> CGFloat {
        let db = 20 * log10(Double(max(rms, 1e-5)))
        peak = max(-35, max(db, peak - 4 * dt))  // remember peaks, forget them slowly (4 dB per second)
        let floor = -55.0
        return CGFloat(pow(min(1, max(0, (db - floor) / (peak + 2 - floor))), 1.6))
    }
}

/// The pill itself. Pure drawing, so it can be previewed at any moment in time.
struct Pill: View {
    let mode: PillMode
    let wave: WaveState
    let time: Double

    var body: some View {
        HStack(spacing: 10) {
            FluidWave(wave: wave, dimmed: mode.isWorking, muted: mode == .starting)
                .opacity(mode == .starting ? 0.55 + 0.25 * sin(time * 5) : 1)  // a soft pulse: not yet
                .frame(width: mode.isWorking ? 64 : mode.isHandsFree ? 110 : 150, height: 34)
                .shadow(color: PillStyle.glow.opacity(mode.isWorking ? 0 : 0.8 * Double(wave.amplitude)), radius: 8)
            if let label {
                Text(label)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.92))
                    .fixedSize()
                    .transition(.opacity.combined(with: .move(edge: .leading)))
            }
        }
        .padding(.horizontal, 18)
        .frame(height: 50)
        .background {
            Capsule().fill(Color(white: 0.07).opacity(0.9))
        }
        .overlay {
            Capsule().strokeBorder(border, lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.35), radius: 12, y: 5)
        .shadow(color: PillStyle.glow.opacity(mode.isHandsFree ? 0.35 + 0.15 * sin(time * 2.4) : 0), radius: 14)
        .animation(.spring(response: 0.38, dampingFraction: 0.8), value: mode)
    }

    private var label: String? {
        switch mode {
        case .starting, .listening: nil
        case .handsFree(let key): "Hands-free · tap \(key) to finish"
        case .working(let text): text + "…"
        case .message(let text): text
        }
    }

    private var border: some ShapeStyle {
        mode.isHandsFree
            ? AnyShapeStyle(LinearGradient(colors: PillStyle.colors.map { Color(nsColor: $0).opacity(0.8) },
                                           startPoint: .leading, endPoint: .trailing))
            : AnyShapeStyle(Color.white.opacity(0.12))
    }
}

/// Three soft lines that swell with your voice and settle to a calm line in silence.
/// They taper to nothing at both ends, so the wave seems to float in the pill.
struct FluidWave: View {
    let wave: WaveState
    let dimmed: Bool
    var muted = false  // grey, while the microphone is not live yet

    var body: some View {
        Canvas { context, size in
            let cycles = [1.5, 2.2, 1.1]
            let opacities = [0.95, 0.55, 0.4]
            let gains: [CGFloat] = [1, 0.75, 0.6]
            let colors = muted ? [Color(white: 0.6), Color(white: 0.6)] : PillStyle.colors.map { Color(nsColor: $0) }
            for k in [2, 1, 0] {
                var path = Path()
                let steps = 80
                for s in 0...steps {
                    let u = Double(s) / Double(steps)
                    let taper = pow(sin(.pi * u), 2)
                    let height = (0.04 + 0.96 * wave.amplitude) * gains[k] * (size.height / 2 - 2)
                    let point = CGPoint(x: CGFloat(u) * size.width,
                                        y: size.height / 2 + height * CGFloat(taper * sin(2 * .pi * cycles[k] * u + wave.phases[k])))
                    s == 0 ? path.move(to: point) : path.addLine(to: point)
                }
                let opacity = opacities[k] * (dimmed ? 0.7 : 1)
                context.stroke(path,
                               with: .linearGradient(Gradient(colors: colors.map { $0.opacity(opacity) }),
                                                     startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)),
                               style: StrokeStyle(lineWidth: k == 0 ? 3 : 2, lineCap: .round, lineJoin: .round))
            }
        }
    }
}

/// Ramble's accent colors, shared by the pill and matched to the app icon.
enum PillStyle {
    static let colors: [NSColor] = [
        NSColor(red: 0.52, green: 0.58, blue: 1.00, alpha: 1),  // the icon's indigo, lightened for a dark pill
        NSColor(red: 0.64, green: 0.50, blue: 1.00, alpha: 1),
        NSColor(red: 0.80, green: 0.50, blue: 1.00, alpha: 1),  // the icon's violet
    ]
    static var glow: Color { Color(nsColor: colors[1]) }
}
