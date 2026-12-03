import AVFoundation
import SwiftUI

@main
struct RambleApp: App {
    @StateObject private var state: AppState

    init() {
        let args = CommandLine.arguments
        if let i = args.firstIndex(where: { $0 == "--file" || $0 == "--lines" }), i + 1 < args.count {
            _state = StateObject(wrappedValue: AppState())
            TestMode.run(path: args[i + 1], args: args)
        } else {
            let state = AppState()
            _state = StateObject(wrappedValue: state)
            DispatchQueue.main.async { state.startInteractive() }
        }
    }

    var body: some Scene {
        MenuBarExtra {
            MenuView().environmentObject(state)
        } label: {
            Image(systemName: state.menuIcon)
        }
        .menuBarExtraStyle(.window)

        Window("Ramble Dictionary", id: "dictionary") {
            DictionaryView().environmentObject(state)
        }
        .windowResizability(.contentMinSize)
    }
}

extension AppState {
    var menuIcon: String {
        switch status {
        case .ready: "waveform"
        case .recording: "mic.fill"
        case .transcribing, .cleaning: "ellipsis.circle"
        case .loading: "arrow.down.circle"
        case .error: "exclamationmark.triangle"
        }
    }

    var statusText: String {
        switch status {
        case .ready: "Ready"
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
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Ramble").font(.headline)
                Spacer()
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

            VStack(alignment: .leading, spacing: 4) {
                Picker("Hotkey", selection: $state.hotkeyKey) {
                    ForEach(HotkeyKey.allCases) { Text($0.name).tag($0) }
                }
                if state.hotkeyKey == .fn {
                    Text("Set System Settings > Keyboard > \"Press 🌐 key to\" to Do Nothing, and turn off fn in other dictation apps.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Picker("Speech", selection: $state.speechModel) {
                    ForEach(SpeechModel.allCases) { Text($0.name).tag($0) }
                }
                Text(state.speechModel.detail).font(.caption).foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 4) {
                Picker("Cleanup", selection: $state.cleanupChoice) {
                    ForEach(CleanupModel.all) { Text($0.name).tag($0.id) }
                }
                Text(CleanupModel.all.first { $0.id == state.cleanupChoice }?.detail ?? "")
                    .font(.caption).foregroundStyle(.secondary)
                if state.cleanupChoice == CleanupModel.custom.id {
                    TextField("mlx-community/Model-Name-4bit", text: $state.customCleanupID)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { state.loadCleaner() }
                    Text("Press Return to load.").font(.caption2).foregroundStyle(.secondary)
                }
            }

            HStack {
                Text("Dictionary").font(.callout)
                Text(state.dictionary.isEmpty ? "empty" : "\(state.dictionary.count) words")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Edit…") {
                    NSApp.activate(ignoringOtherApps: true)  // a menu-bar app has to bring itself forward
                    openWindow(id: "dictionary")
                }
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
/// `Ramble --lines sentences.txt [--cleanup …]` skips speech and formats each line as if it had been heard.
/// Used to compare models and to test the pipeline without a microphone.
enum TestMode {
    static func run(path: String, args: [String]) {
        func value(_ flag: String) -> String? {
            args.firstIndex(of: flag).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
        }
        if let linesPath = value("--lines") {
            return runLines(linesPath, cleanup: value("--cleanup").map { $0 == "off" ? "" : $0 },
                            dictionary: value("--dictionary").map { PersonalDictionary.load(from: URL(fileURLWithPath: $0)) })
        }
        let speech = value("--speech").flatMap(SpeechModel.init(rawValue:))
        let cleanup = value("--cleanup").map { $0 == "off" ? "" : $0 }
        // Defaults to your own dictionary; pass a JSON file (or a missing path for none) to override.
        let dictionary = value("--dictionary").map { PersonalDictionary.load(from: URL(fileURLWithPath: $0)) }

        Task { @MainActor in
            do {
                let state = AppState(speech: speech, cleanup: cleanup, dictionary: dictionary)
                try await state.loadAndWait()
                let samples = try readWAV(path)
                _ = await state.process(Array(repeating: 0, count: 16_000))  // warm up
                guard let d = await state.process(samples) else { throw CocoaError(.featureUnsupported) }
                print("speech:  \(state.speechModel.rawValue)  cleanup: \(state.cleanupModelID.isEmpty ? "off" : state.cleanupModelID)")
                print(String(format: "[%.1fs audio | speech %d ms | cleanup %@ ms]", d.audioSeconds, d.speechMs,
                             d.cleanupMs.map(String.init) ?? "-"))
                print("raw:     \(d.raw)")
                print("cleaned: \(d.cleaned)")
                exit(0)
            } catch {
                print("error: \(error)")
                exit(1)
            }
        }
    }

    static func runLines(_ path: String, cleanup: String?, dictionary: [DictionaryEntry]?) {
        Task { @MainActor in
            do {
                let state = AppState(cleanup: cleanup, dictionary: dictionary)
                try await state.loadCleanerOnly()
                let lines = try String(contentsOfFile: path, encoding: .utf8).split(separator: "\n").map(String.init)
                print("cleanup: \(state.cleanupModelID.isEmpty ? "off" : state.cleanupModelID)")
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
