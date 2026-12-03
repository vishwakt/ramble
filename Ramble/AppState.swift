import AppKit
import Foundation

struct Dictation {
    let raw: String
    let cleaned: String
    let audioSeconds: Double
    let speechMs: Int
    let cleanupMs: Int?
}

@MainActor
final class AppState: ObservableObject {
    enum Status: Equatable {
        case loading(String), ready, recording, transcribing, cleaning, error(String)
    }

    @Published var status: Status = .loading("Starting…") {
        didSet { overlay?.setVisible([.recording, .transcribing, .cleaning].contains(status)) }
    }
    @Published var last: Dictation?
    @Published var accessibilityOK = Permissions.accessibilityGranted(prompt: false)
    @Published var audioLevel: Float = 0
    @Published var handsFree = false
    @Published private(set) var records: [DictationRecord] = []
    @Published var dictionary: [DictionaryEntry] {
        didSet {
            PersonalDictionary.save(dictionary)
            updateVocabularySoon()
        }
    }

    @Published var speechModel: SpeechModel {
        didSet { defaults.set(speechModel.rawValue, forKey: "speechModel"); loadSpeech() }
    }
    @Published var cleanupChoice: String {
        didSet { defaults.set(cleanupChoice, forKey: "cleanupChoice"); loadCleaner() }
    }
    @Published var hotkeyKey: HotkeyKey {
        didSet {
            defaults.set(hotkeyKey.rawValue, forKey: "hotkeyKey")
            cancelRecording()
            gesture.reset()
            if hotkey != nil { installHotkey() }  // only once the interactive app is running
        }
    }
    @Published var customCleanupID: String {
        didSet { defaults.set(customCleanupID, forKey: "customCleanupID") }
    }

    private let defaults = UserDefaults.standard
    private let recorder = Recorder()
    private var hotkey: HotkeyMonitor?
    private var transcriber: Transcriber?
    private var cleaner: Cleaner?
    private var permissionTimer: Timer?
    private var overlay: OverlayController?
    private var statusItem: StatusItemController?
    private var gesture = KeyGesture()
    private var gestureTimer: Timer?
    private var vocabularyTask: Task<Void, Never>?

    var cleanupModelID: String {
        cleanupChoice == CleanupModel.custom.id ? customCleanupID.trimmingCharacters(in: .whitespaces) : cleanupChoice
    }

    /// Overrides are for --file test mode and are not saved.
    init(speech: SpeechModel? = nil, cleanup: String? = nil, dictionary: [DictionaryEntry]? = nil) {
        self.dictionary = PersonalDictionary.merged(dictionary ?? PersonalDictionary.load())
        speechModel = speech ?? SpeechModel(rawValue: defaults.string(forKey: "speechModel") ?? "") ?? .parakeetV3
        cleanupChoice = cleanup ?? defaults.string(forKey: "cleanupChoice") ?? CleanupModel.all[1].id
        customCleanupID = defaults.string(forKey: "customCleanupID") ?? ""
        hotkeyKey = HotkeyKey(rawValue: defaults.string(forKey: "hotkeyKey") ?? "") ?? .rightOption
    }

    /// Hotkey, permissions and models. Not called in --file test mode.
    func startInteractive() {
        records = Stats.load()
        overlay = OverlayController(state: self)
        statusItem = StatusItemController(state: self)
        LaunchAtLogin.enableOnFirstRun()
        recorder.onLevel = { [weak self] level in
            Task { @MainActor in self?.audioLevel = level }
        }
        accessibilityOK = Permissions.accessibilityGranted(prompt: true)
        installHotkey()
        // macOS only delivers other apps' key events once Accessibility is granted, so re-arm when it is.
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.accessibilityOK, Permissions.accessibilityGranted(prompt: false) else { return }
                self.accessibilityOK = true
                self.installHotkey()
            }
        }
        Task { _ = await Permissions.requestMicrophone() }
        loadSpeech()
        loadCleaner()
    }

    private func installHotkey() {
        hotkey = nil  // remove the old monitors before adding new ones
        hotkey = HotkeyMonitor(
            key: hotkeyKey,
            onPress: { [weak self] in self?.handle(self?.gesture.press(at: Self.now)) },
            onRelease: { [weak self] in self?.handle(self?.gesture.release(at: Self.now)) })
    }

    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    private func handle(_ action: KeyGesture.Action?) {
        guard let action else { return }
        switch action {
        case .start:
            if !startRecording() { gesture.reset() }
        case .stop:
            finishRecording()
        case .becomeHandsFree:
            gestureTimer?.invalidate()
            handsFree = true
        case .scheduleTimeout(let deadline):
            gestureTimer = Timer.scheduledTimer(withTimeInterval: deadline - Self.now, repeats: false) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    self.handle(self.gesture.timeout(at: Self.now))
                }
            }
        case .cancel:
            cancelRecording()
        case .none:
            break
        }
    }

    // MARK: Models

    func loadSpeech() {
        let model = speechModel
        transcriber = nil
        status = .loading("Loading \(model.name)…")
        Task {
            do {
                let t = try await makeTranscriber(model)
                guard model == speechModel else { return }  // selection changed while loading
                try? await t.setVocabulary(dictionary)
                transcriber = t
                refreshReady()
            } catch {
                status = .error("Speech model failed: \(error.localizedDescription)")
            }
        }
    }

    func loadCleaner() {
        let id = cleanupModelID
        cleaner = nil
        guard !id.isEmpty, id != CleanupModel.custom.id else { refreshReady(); return }
        status = .loading("Loading \(id.split(separator: "/").last ?? "")…")
        Task {
            do {
                let c = try await Cleaner(modelID: id)
                guard id == cleanupModelID else { return }
                cleaner = c
                refreshReady()
            } catch {
                status = .error("Cleanup model failed: \(error.localizedDescription)")
            }
        }
    }

    /// Rebuilding the speech model's vocabulary is not free, so wait until edits pause.
    private func updateVocabularySoon() {
        vocabularyTask?.cancel()
        vocabularyTask = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, let transcriber else { return }
            try? await transcriber.setVocabulary(dictionary)
        }
    }

    private func refreshReady() {
        let cleanerPending = !cleanupModelID.isEmpty && cleanupChoice != CleanupModel.custom.id && cleaner == nil
        if transcriber != nil && !cleanerPending { status = .ready }
    }

    // MARK: Dictation

    private func startRecording() -> Bool {
        guard status == .ready else { NSSound.beep(); return false }
        do {
            try recorder.start()
            status = .recording
            return true
        } catch {
            status = .error("Microphone: \(error.localizedDescription)")
            return false
        }
    }

    private func cancelRecording() {
        guard status == .recording else { return }
        _ = recorder.stop()
        handsFree = false
        audioLevel = 0
        status = .ready
    }

    private func finishRecording() {
        guard status == .recording else { return }
        let samples = recorder.stop()
        handsFree = false
        audioLevel = 0
        guard samples.count > 16_000 / 3 else { status = .ready; return }  // ignore recordings under ~0.3 s
        Task {
            if let result = await process(samples) {
                last = result
                if !result.cleaned.isEmpty {
                    Paster.paste(result.cleaned)
                    records.append(DictationRecord(date: Date(), words: Stats.wordCount(result.cleaned),
                                                   spokenWords: Stats.wordCount(result.raw), seconds: result.audioSeconds))
                    Stats.save(records)
                }
            }
            if case .error = status {} else { status = .ready }
        }
    }

    /// Runs speech-to-text then optional cleanup. Shared by the hotkey and --file test mode.
    func process(_ samples: [Float]) async -> Dictation? {
        guard let transcriber else { return nil }
        let clock = ContinuousClock()
        do {
            status = .transcribing
            var start = clock.now
            let raw = try await transcriber.transcribe(samples).trimmingCharacters(in: .whitespacesAndNewlines)
            let speechMs = (clock.now - start).milliseconds
            return try await format(raw: raw, audioSeconds: Double(samples.count) / 16_000, speechMs: speechMs)
        } catch {
            status = .error(error.localizedDescription)
            return nil
        }
    }

    /// Everything after speech-to-text: number formatting, dictionary, optional cleanup.
    func format(raw: String, audioSeconds: Double = 0, speechMs: Int = 0) async throws -> Dictation {
        let clock = ContinuousClock()
        // "ninety-nine dollars" -> "$99" even when cleanup is off.
        var cleaned = PersonalDictionary.apply(dictionary, to: SpokenForm.toWritten(raw))
        var cleanupMs: Int?
        if let cleaner, !raw.isEmpty {
            status = .cleaning
            let start = clock.now
            cleaned = try await cleaner.clean(cleaned, hint: PersonalDictionary.cleanupHint(dictionary))
            // In case the model changed a spelling back or left stray punctuation.
            cleaned = TextTidy.apply(PersonalDictionary.apply(dictionary, to: cleaned))
            cleanupMs = (clock.now - start).milliseconds
        }
        return Dictation(raw: raw, cleaned: cleaned, audioSeconds: audioSeconds, speechMs: speechMs, cleanupMs: cleanupMs)
    }

    /// Loads only the cleanup model (for --lines test mode, which skips speech).
    func loadCleanerOnly() async throws {
        let id = cleanupModelID
        cleaner = id.isEmpty ? nil : try await Cleaner(modelID: id)
    }

    /// Loads the selected models and waits until both are ready (for --file test mode).
    func loadAndWait() async throws {
        let t = try await makeTranscriber(speechModel)
        try await t.setVocabulary(dictionary)
        transcriber = t
        let id = cleanupModelID
        cleaner = id.isEmpty ? nil : try await Cleaner(modelID: id)
        status = .ready
    }
}

extension Duration {
    var milliseconds: Int { Int(components.seconds * 1000 + components.attoseconds / 1_000_000_000_000_000) }
}
