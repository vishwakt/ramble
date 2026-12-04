import AVFoundation
import SwiftUI
import os

@main
struct RambleApp: App {
    @StateObject private var state: AppState
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    init() {
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--screenshots"), i + 1 < args.count {
            _state = StateObject(wrappedValue: AppState())
            DispatchQueue.main.async { Screenshots.run(to: args[i + 1]) }
        } else if args.contains("--storage") {  // lists the models on this Mac; changes nothing
            for model in ModelStorage.onDisk() {
                let source = ModelStorage.downloadedByRamble.contains(model.id) ? "downloaded by Ramble" : "was already here"
                print("\(model.name) · \(ModelStorage.format(model.bytes)) · \(source)")
                model.files.forEach { print("    \($0.path)") }
            }
            exit(0)
        } else if args.contains("--mic-test") {
            _state = StateObject(wrappedValue: AppState())
            TestMode.micTest(prepare: args.contains("--prepare"))
        } else if let i = args.firstIndex(where: { $0 == "--file" || $0 == "--lines" }), i + 1 < args.count {
            _state = StateObject(wrappedValue: AppState())
            TestMode.run(path: args[i + 1], args: args)
        } else {
            let state = AppState()
            _state = StateObject(wrappedValue: state)
            AppDelegate.state = state
            DispatchQueue.main.async { state.startInteractive() }
        }
    }

    var body: some Scene {
        // The menu bar icon and windows are AppKit (see StatusItem.swift), so the icon can have a right-click menu.
        Settings {
            SettingsView().environmentObject(state)
        }
    }
}

extension AppState.Status {
    /// The Ramble mark, dimmed while models load, or a warning sign after an error.
    var menuBarImage: NSImage? {
        switch self {
        case .error: NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: "Ramble: error")
        case .loading: MenuBarIcon.mark(opacity: 0.4)
        default: MenuBarIcon.mark(opacity: 1)
        }
    }
}

extension AppState {
    var statusText: String {
        switch status {
        case .ready: loadingNames.isEmpty ? "Ready" : "Ready · cleanup loading…"
        case .recording: "Listening…"
        case .transcribing: "Transcribing…"
        case .cleaning: "Cleaning up…"
        case .loading(let what): what
        case .error(let message): message
        }
    }
}

struct MenuView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Ramble").font(.headline)
                Spacer()
                if !state.loadingNames.isEmpty { ProgressView().controlSize(.small) }
                Text(state.statusText).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }

            if !state.accessibilityOK {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Ramble needs Accessibility access to hear the hotkey and paste for you.")
                        .font(.caption)
                    Button("Open Accessibility Settings") { Permissions.openAccessibilitySettings() }
                }
                .padding(8)
                .background(.yellow.opacity(0.15), in: RoundedRectangle(cornerRadius: 6))
            }

            HStack {
                Text("Dictionary").font(.callout)
                Text(state.dictionary.isEmpty ? "empty" : "\(state.dictionary.count) words")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Edit…") { Windows.showDictionary(state) }
            }

            if !state.records.isEmpty {
                Divider()
                StatsGrid(today: Stats.today(state.records), week: Stats.thisWeek(state.records))
            }

            if let last = state.last {
                Divider()
                VStack(alignment: .leading, spacing: 4) {
                    Text(timing(last)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    Text(last.cleaned).font(.callout).textSelection(.enabled).lineLimit(8)
                    if last.raw != last.cleaned {
                        Text("Heard: \(last.raw)").font(.caption).foregroundStyle(.secondary)
                            .textSelection(.enabled).lineLimit(6)
                    }
                }
            }

            Divider()
            HStack {
                Text("Hold \(state.hotkeyKey.shortName) to talk · double-tap for hands-free")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button {
                    Windows.showSettings(state)
                } label: {
                    Image(systemName: "gearshape")
                }
                .buttonStyle(.borderless)
                .help("Settings (or right-click the menu bar icon)")
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
        .padding(14)
        .frame(width: 360)
        .onAppear { state.accessibilityOK = Permissions.accessibilityGranted(prompt: false) }
    }

    private func timing(_ d: Dictation) -> String {
        var s = String(format: "%.1fs audio · speech %d ms", d.audioSeconds, d.speechMs)
        if let c = d.cleanupMs { s += " · cleanup \(c) ms" }
        return s
    }
}

struct StatsGrid: View {
    let today: StatsSummary
    let week: StatsSummary

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 4) {
            GridRow {
                Text("")
                Text("Words").font(.caption2).foregroundStyle(.secondary)
                Text("Time saved").font(.caption2).foregroundStyle(.secondary)
                Text("Pace").font(.caption2).foregroundStyle(.secondary)
            }
            row("Today", today)
            row("This week", week)
        }
        .help("Time saved compares speaking with typing at \(Int(Stats.typingWPM)) words per minute.")
    }

    private func row(_ title: String, _ s: StatsSummary) -> some View {
        GridRow {
            Text(title).font(.caption.bold())
            Text(s.words.formatted()).font(.callout.monospacedDigit())
            Text(Self.duration(s.minutesSaved)).font(.callout.monospacedDigit())
            Text(s.words > 0 ? "\(s.wordsPerMinute) wpm" : "-").font(.callout.monospacedDigit())
        }
    }

    static func duration(_ minutes: Double) -> String {
        minutes < 60 ? "\(Int(minutes.rounded())) min" : String(format: "%.1f h", minutes / 60)
    }
}

/// `Ramble --file clip.wav [--speech parakeetV3] [--cleanup <hf-id>|off]` prints one result and exits.
/// `--cleanup server --server-model qwen3:4b [--server-url http://localhost:11434/v1]` uses Ollama or LM Studio.
/// `Ramble --lines sentences.txt [--cleanup …]` skips speech and formats each line as if it had been heard.
/// Used to compare models and to test the pipeline without a microphone.
enum TestMode {
    static func run(path: String, args: [String]) {
        func value(_ flag: String) -> String? {
            args.firstIndex(of: flag).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
        }
        if let linesPath = value("--lines") {
            return runLines(linesPath, cleanup: value("--cleanup").map { $0 == "off" ? "" : $0 },
                            dictionary: value("--dictionary").map { PersonalDictionary.load(from: URL(fileURLWithPath: $0)) },
                            server: value("--server-model").map { (url: value("--server-url") ?? "http://localhost:11434/v1", model: $0) })
        }
        let speech = value("--speech").flatMap(SpeechModel.init(rawValue:))
        let cleanup = value("--cleanup").map { $0 == "off" ? "" : $0 }
        let server = value("--server-model").map { (url: value("--server-url") ?? "http://localhost:11434/v1", model: $0) }
        // Defaults to your own dictionary; pass a JSON file (or a missing path for none) to override.
        let dictionary = value("--dictionary").map { PersonalDictionary.load(from: URL(fileURLWithPath: $0)) }

        Task { @MainActor in
            do {
                let state = AppState(speech: speech, cleanup: cleanup, dictionary: dictionary, server: server)
                let progress = state.$status.sink { if case .loading(let text) = $0 { print("        \(text)") } }
                defer { progress.cancel() }
                try await state.loadAndWait()
                let samples = try readWAV(path)
                // --repeat N runs the clip N times, to see how much slower the first run is.
                var d: Dictation?
                print("speech:  \(state.speechModel.rawValue)  cleanup: \(state.cleanupDescription)")
                // --pause S idles S seconds between runs, then wakes the models and waits 1.5 s,
                // as the app does when the hotkey is pressed after a pause and the user talks.
                let pause = Double(value("--pause") ?? "") ?? 0
                for run in 0..<max(1, Int(value("--repeat") ?? "") ?? 1) {
                    if run > 0 && pause > 0 {
                        try await Task.sleep(for: .seconds(pause))
                        state.wakeModels()
                        try await Task.sleep(for: .seconds(1.5))
                    }
                    d = await state.process(samples)
                    guard let d else { throw CocoaError(.featureUnsupported) }
                    print(String(format: "[%.1fs audio | speech %d ms | cleanup %@ ms]", d.audioSeconds, d.speechMs,
                                 d.cleanupMs.map(String.init) ?? "-"))
                }
                guard let d else { throw CocoaError(.featureUnsupported) }
                print("raw:     \(d.raw)")
                print("cleaned: \(d.cleaned)")
                exit(0)
            } catch {
                print("error: \(error)")
                exit(1)
            }
        }
    }

    /// `open -n Ramble.app --args --mic-test [--prepare]` opens the microphone three times and logs how long
    /// sound took to arrive each time (see the log command in the README). Needs microphone permission.
    static func micTest(prepare: Bool) {
        let log = Logger(subsystem: "io.github.vishwakt.ramble", category: "mic-test")
        let recorder = Recorder()
        Task { @MainActor in
            if prepare {
                recorder.prepare()
                try? await Task.sleep(for: .seconds(2))
            }
            for run in 1...3 {
                let start = ContinuousClock.now
                let live = AsyncStream<Void> { continuation in
                    recorder.onLive = { continuation.yield(); continuation.finish() }
                    recorder.start { error in log.error("\(error.localizedDescription, privacy: .public)"); continuation.finish() }
                }
                for await _ in live {}
                log.notice("Run \(run)\(prepare ? " (prepared)" : ""): sound after \(start.duration(to: .now).milliseconds) ms")
                recorder.stop()
                try? await Task.sleep(for: .seconds(1))
            }
            exit(0)
        }
    }

    static func runLines(_ path: String, cleanup: String?, dictionary: [DictionaryEntry]?, server: (url: String, model: String)?) {
        Task { @MainActor in
            do {
                let state = AppState(cleanup: cleanup, dictionary: dictionary, server: server)
                try await state.loadCleanerOnly()
                let lines = try String(contentsOfFile: path, encoding: .utf8).split(separator: "\n").map(String.init)
                print("cleanup: \(state.cleanupDescription)")
                for line in lines where !line.trimmingCharacters(in: .whitespaces).isEmpty {
                    let d = try await state.format(raw: line)
                    print("\nheard:   \(line)\nwritten: \(d.cleaned)   [\(d.cleanupMs.map { "\($0) ms" } ?? "-")]")
                }
                exit(0)
            } catch {
                print("error: \(error)")
                exit(1)
            }
        }
    }

    /// Reads any audio file AVFoundation understands and converts it to 16 kHz mono Float.
    static func readWAV(_ path: String) throws -> [Float] {
        let file = try AVAudioFile(forReading: URL(fileURLWithPath: path))
        let target = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false)!
        let input = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
        try file.read(into: input)
        let converter = AVAudioConverter(from: file.processingFormat, to: target)!
        let capacity = AVAudioFrameCount(Double(file.length) * 16_000 / file.processingFormat.sampleRate) + 1
        let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity)!
        var fed = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            if fed { status.pointee = .endOfStream; return nil }
            fed = true
            status.pointee = .haveData
            return input
        }
        if let error { throw error }
        return Array(UnsafeBufferPointer(start: output.floatChannelData![0], count: Int(output.frameLength)))
    }
}

/// Opening Ramble again while it runs (double-clicking it in Finder, say) shows the setup guide,
/// since a menu bar app has no window of its own to bring forward.
final class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor static weak var state: AppState?

    @MainActor func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if let state = Self.state { Windows.showSetup(state) }
        return false
    }
}
