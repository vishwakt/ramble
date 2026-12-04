import AppKit
import AVFoundation
import Carbon.HIToolbox
import ServiceManagement

/// Opens Ramble when the user logs in, using the system's Login Items.
enum LaunchAtLogin {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool) throws {
        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }

    /// On by default: turned on once, the first time Ramble runs from /Applications.
    /// After that the user's choice in Settings (or System Settings) stands.
    static func enableOnFirstRun() {
        let key = "launchAtLoginConfigured"
        guard !UserDefaults.standard.bool(forKey: key), Bundle.main.bundlePath.hasPrefix("/Applications/") else { return }
        try? SMAppService.mainApp.register()
        UserDefaults.standard.set(true, forKey: key)
    }
}

/// Records the default microphone as 16 kHz mono Float samples.
///
/// Opening the microphone can take a second or more the first time, so it happens on a queue of its
/// own: the pill shows at once, and `onLive` says when sound actually arrives.
final class Recorder {
    private let engine = AVAudioEngine()
    private let queue = DispatchQueue(label: "io.github.vishwakt.ramble.recorder")
    private var samples: [Float] = []
    private var live = false
    private let lock = NSLock()
    private let target = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false)!
    /// Microphone level (RMS) for each audio buffer, called off the main thread.
    var onLevel: ((Float) -> Void)?
    /// Called off the main thread when the first audio of a recording arrives.
    var onLive: (() -> Void)?

    /// Sets up the microphone input without turning it on (no recording indicator), so the first
    /// recording starts sooner. Needs microphone permission.
    func prepare() {
        queue.async { [engine] in
            _ = engine.inputNode.outputFormat(forBus: 0)
            engine.prepare()
        }
    }

    func start(onError: @escaping (Error) -> Void) {
        queue.async { [self] in
            lock.withLock { samples.removeAll(); live = false }
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard let converter = AVAudioConverter(from: format, to: target) else {
                return onError(CocoaError(.featureUnsupported))
            }
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, _ in
                guard let self else { return }
                let capacity = AVAudioFrameCount(Double(buffer.frameLength) * 16_000 / format.sampleRate) + 1
                guard let out = AVAudioPCMBuffer(pcmFormat: self.target, frameCapacity: capacity) else { return }
                var fed = false
                converter.convert(to: out, error: nil) { _, status in
                    if fed { status.pointee = .noDataNow; return nil }
                    fed = true
                    status.pointee = .haveData
                    return buffer
                }
                let chunk = UnsafeBufferPointer(start: out.floatChannelData![0], count: Int(out.frameLength))
                // A Bluetooth headset sends pure silence (exact zeros) for a second or more while it
                // switches to its microphone; real sound always has some noise in it.
                let sound = chunk.contains { $0 != 0 }
                let first = self.lock.withLock {
                    self.samples.append(contentsOf: chunk)
                    defer { if sound { self.live = true } }
                    return sound && !self.live
                }
                if first { self.onLive?() }
                if let onLevel = self.onLevel, !chunk.isEmpty {
                    onLevel(sqrt(chunk.reduce(0) { $0 + $1 * $1 } / Float(chunk.count)))  // RMS
                }
            }
            do {
                engine.prepare()
                try engine.start()
            } catch {
                input.removeTap(onBus: 0)
                onError(error)
            }
        }
    }

    /// Stops after any pending start, then hands over the recording (off the main thread).
    func stop(_ done: @escaping ([Float]) -> Void = { _ in }) {
        queue.async { [self] in
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
            done(lock.withLock { samples })
        }
    }
}

/// Calls back when the chosen hotkey goes down and up, in any app.
final class HotkeyMonitor {
    private var monitors: [Any] = []
    private var isDown = false

    /// The callbacks get the time the key event happened (seconds since startup), not the time it is handled:
    /// starting the microphone on the first tap can delay the release event, which would make a quick
    /// tap look like a hold and break double-tap.
    init(key: HotkeyKey, onPress: @escaping (TimeInterval) -> Void, onRelease: @escaping (TimeInterval) -> Void) {
        let handler: (NSEvent) -> Void = { [weak self] event in
            guard let self, event.keyCode == key.keyCode else { return }
            let down = key.isDown(flags: event.modifierFlags.rawValue)
            guard down != self.isDown else { return }
            self.isDown = down
            down ? onPress(event.timestamp) : onRelease(event.timestamp)
        }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged, handler: handler) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged, handler: { handler($0); return $0 }) {
            monitors.append(local)
        }
    }

    deinit { monitors.forEach(NSEvent.removeMonitor) }
}

enum Paster {
    /// Puts text on the clipboard, presses Cmd+V in the focused app, then restores the old clipboard.
    static func paste(_ text: String) {
        let board = NSPasteboard.general
        let previous = board.string(forType: .string)
        board.clearContents()
        board.setString(text, forType: .string)

        let source = CGEventSource(stateID: .combinedSessionState)
        for keyDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: keyDown)
            event?.flags = .maskCommand
            event?.post(tap: .cghidEventTap)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            guard let previous else { return }
            board.clearContents()
            board.setString(previous, forType: .string)
        }
    }
}

enum Permissions {
    /// Accessibility lets Ramble see the hotkey in other apps and press Cmd+V for you.
    static func accessibilityGranted(prompt: Bool) -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    static func openAccessibilitySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    static var microphone: AVAuthorizationStatus { AVCaptureDevice.authorizationStatus(for: .audio) }

    static func openMicrophoneSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
    }

    static func requestMicrophone() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .audio)
    }
}

/// The fn (Globe) key only reaches Ramble when System Settings > Keyboard > "Press 🌐 key to" is "Do Nothing".
enum FnKey {
    static var isFree: Bool {
        let domain = "com.apple.HIToolbox" as CFString
        CFPreferencesAppSynchronize(domain)  // pick up a change the user just made in System Settings
        return (CFPreferencesCopyAppValue("AppleFnUsageType" as CFString, domain) as? Int) == 0
    }

    static func openKeyboardSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")!)
    }
}
