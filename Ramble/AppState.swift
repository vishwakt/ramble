import AppKit
import Foundation
import os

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
        didSet { updateOverlay() }
    }
    /// A short message shown in the pill, such as "Ramble is ready".
    @Published private(set) var announcement: String? {
        didSet { updateOverlay() }
    }
    @Published var last: Dictation?
    @Published var accessibilityOK = Permissions.accessibilityGranted(prompt: false)
    var audioLevel: Float = 0  // not published: only the pill reads it, once per frame, so other windows don't redraw 12 times a second
    @Published var handsFree = false
    /// True once the microphone delivers sound in the current recording. Opening it can take a moment,
    /// and the pill stays grey until then, so nobody starts talking too soon.
    @Published private(set) var micLive = false {
        didSet { updateOverlay() }
    }
    /// A tiny pill stays at the bottom of the screen between dictations: dim while the models load,
    /// lit when Ramble is ready.
    @Published var showIdlePill: Bool {
        didSet {
            defaults.set(showIdlePill, forKey: "showIdlePill")
            if !showIdlePill { announce("Pill hidden · turn it back on in Settings") }
            idlePillHiddenUntil = nil  // turning it on (or off) in Settings ends "hide for an hour"
        }
    }
    /// A short rising tone when the microphone goes live (the moment the pill turns from grey to color),
    /// and a falling one when the key is released and Ramble stops listening.
    @Published var playsListeningSound: Bool {
        didSet { defaults.set(playsListeningSound, forKey: "playsListeningSound") }
    }
    private let listeningSound: NSSound? = Bundle.main.url(forResource: "listening", withExtension: "wav")
        .flatMap { NSSound(contentsOf: $0, byReference: false) }
    private let stoppedSound: NSSound? = Bundle.main.url(forResource: "stopped", withExtension: "wav")
        .flatMap { NSSound(contentsOf: $0, byReference: false) }
    /// Set by "Hide for an Hour" in the tiny pill's right-click menu. Kept across restarts.
    @Published private(set) var idlePillHiddenUntil: Date? {
        didSet {
            defaults.set(idlePillHiddenUntil, forKey: "idlePillHiddenUntil")
            scheduleIdlePillReturn()
            updateOverlay()
        }
    }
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
    /// Ollama, LM Studio or another OpenAI-compatible server (the "server" cleanup choice).
    @Published var serverURL: String {
        didSet { defaults.set(serverURL, forKey: "serverURL") }
    }
    @Published var serverModel: String {
        didSet { defaults.set(serverModel, forKey: "serverModel") }
    }
    /// Models downloading right now, by name, with progress from 0 to 1.
    @Published private(set) var downloads: [String: Double] = [:]

    private let defaults = UserDefaults.standard
    private let recorder = Recorder()
    private var hotkey: HotkeyMonitor?
    private var transcriber: Transcriber?
    private var cleaner: Cleaner?
    private var permissionTimer: Timer?
    private var overlay: OverlayController?
    private var statusItem: StatusItemController?
    /// Sparkle's updater, only in the interactive app.
    private(set) var updater: Updater?
    private var gesture = KeyGesture()
    private var gestureTimer: Timer?
    private var vocabularyTask: Task<Void, Never>?
    /// Models being downloaded or loaded into memory.
    @Published private(set) var loadingNames: Set<String> = []
    private var downloadedThisLaunch = false
    private var announceWhenReady = false
    private var lastUse: ContinuousClock.Instant?
    private var pressedAt: ContinuousClock.Instant?
    private var idlePillTimer: Timer?
    private var loadStarts: [String: ContinuousClock.Instant] = [:]
    private let launchedAt = ContinuousClock.now

    enum CleanerSpec: Equatable {
        case mlx(String)
        case server(URL, String)
    }

    /// The cleanup model to load, or nil for none (Off, or a custom choice not filled in yet).
    var cleanerSpec: CleanerSpec? {
        switch cleanupChoice {
        case "": return nil
        case CleanupModel.server.id:
            let model = serverModel.trimmingCharacters(in: .whitespaces)
            guard let url = URL(string: serverURL.trimmingCharacters(in: .whitespaces)), url.host() != nil,
                  !model.isEmpty else { return nil }
            return .server(url, model)
        case CleanupModel.custom.id:
            let id = customCleanupID.trimmingCharacters(in: .whitespaces)
            return id.isEmpty ? nil : .mlx(id)
        default: return .mlx(cleanupChoice)
        }
    }

    var cleanupDescription: String {
        switch cleanerSpec {
        case nil: "off"
        case .mlx(let id): id
        case .server(let url, let model): "\(model) at \(url.absoluteString)"
        }
    }

    /// Overrides are for --file test mode and are not saved.
    init(speech: SpeechModel? = nil, cleanup: String? = nil, dictionary: [DictionaryEntry]? = nil,
         server: (url: String, model: String)? = nil) {
        self.dictionary = PersonalDictionary.merged(dictionary ?? PersonalDictionary.load())
        speechModel = speech ?? SpeechModel(rawValue: defaults.string(forKey: "speechModel") ?? "") ?? .parakeetV3
        cleanupChoice = cleanup ?? defaults.string(forKey: "cleanupChoice") ?? CleanupModel.defaultID
        customCleanupID = defaults.string(forKey: "customCleanupID") ?? ""
        serverURL = server?.url ?? defaults.string(forKey: "serverURL") ?? "http://localhost:11434/v1"
        serverModel = server?.model ?? defaults.string(forKey: "serverModel") ?? ""
        hotkeyKey = HotkeyKey(rawValue: defaults.string(forKey: "hotkeyKey") ?? "") ?? .fn
        showIdlePill = defaults.object(forKey: "showIdlePill") as? Bool ?? true
        playsListeningSound = defaults.object(forKey: "playsListeningSound") as? Bool ?? true
        idlePillHiddenUntil = (defaults.object(forKey: "idlePillHiddenUntil") as? Date).flatMap { $0 > Date() ? $0 : nil }
    }

    /// Hotkey, permissions and models. Not called in --file test mode.
    func startInteractive() {
        if AppMover.offerIfNeeded() { exit(0) }  // the copy in Applications opens instead
        records = Stats.load()
        overlay = OverlayController(state: self)
        scheduleIdlePillReturn()
        updateOverlay()
        statusItem = StatusItemController(state: self)
        updater = Updater(state: self)
        LaunchAtLogin.enableOnFirstRun()
        recorder.onLevel = { [weak self] level in
            Task { @MainActor in self?.audioLevel = level }
        }
        recorder.onLive = { [weak self] in
            Task { @MainActor in self?.microphoneLive() }
        }
        prepareMicrophone()
        // The first time, the setup window asks for each permission with an explanation.
        let firstRun = !defaults.bool(forKey: "setupShown")
        ModelStorage.startRecording(ranBefore: !firstRun)
        accessibilityOK = Permissions.accessibilityGranted(prompt: false)
        installHotkey()
        // macOS only delivers other apps' key events once Accessibility is granted, so re-arm when it is.
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.accessibilityOK, Permissions.accessibilityGranted(prompt: false) else { return }
                self.accessibilityOK = true
                self.installHotkey()
            }
        }
        // A menu bar app shows no window when opened, so every launch shows something: the guide while
        // anything is missing (macOS keeps permissions and models after the app is deleted, so a reinstall
        // may need nothing), and otherwise a "ready" message once the models are loaded.
        if firstRun || !setupComplete {
            defaults.set(true, forKey: "setupShown")
            Windows.showSetup(self)
        } else {
            announceWhenReady = true
        }
        loadSpeech()
        loadCleaner()
    }

    /// After the setup guide closes, opens the menu bar panel so the user sees where Ramble lives.
    func showMenuBarPanel() {
        guard statusItem?.showPanel() == false else { return }
        announce("Ramble's icon is hidden · open Ramble again")
    }

    private func updateOverlay() {
        overlay?.update(active: [.recording, .transcribing, .cleaning].contains(status) || announcement != nil,
                        idle: showIdlePill && idlePillHiddenUntil == nil)
    }

    func hideIdlePill(for duration: Duration) {
        idlePillHiddenUntil = Date().addingTimeInterval(Double(duration.components.seconds))
    }

    func showIdlePillNow() {
        idlePillHiddenUntil = nil
    }

    private func scheduleIdlePillReturn() {
        idlePillTimer?.invalidate()
        guard let until = idlePillHiddenUntil else { return }
        // A timer on the clock time, so it still fires on time after the Mac sleeps.
        let timer = Timer(fire: until, interval: 0, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.idlePillHiddenUntil = nil }
        }
        RunLoop.main.add(timer, forMode: .common)
        idlePillTimer = timer
    }

    /// Readies the microphone so the first press starts recording sooner. Once permission is granted.
    func prepareMicrophone() {
        if Permissions.microphone == .authorized { recorder.prepare() }
    }

    /// Shows a message in the pill for a few seconds.
    func announce(_ text: String) {
        announcement = text
        Task {
            try? await Task.sleep(for: .seconds(4))
            if announcement == text { announcement = nil }
        }
    }

    /// True once the models are loaded (it stays true while dictating).
    var isReady: Bool {
        switch status {
        case .loading, .error: false
        default: true
        }
    }

    private func installHotkey() {
        hotkey = nil  // remove the old monitors before adding new ones
        hotkey = HotkeyMonitor(
            key: hotkeyKey,
            onPress: { [weak self] time in self?.handle(self?.gesture.press(at: time)) },
            onRelease: { [weak self] time in self?.handle(self?.gesture.release(at: time)) })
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

    /// The first run of a speech model is slow (the Neural Engine prepares it), so loading includes one
    /// run on a second of silence rather than leaving it to the user's first dictation.
    private static func loadTranscriber(_ model: SpeechModel, progress: @escaping DownloadProgress) async throws -> Transcriber {
        let t = try await makeTranscriber(model, progress: progress)
        _ = try? await t.transcribe([Float](repeating: 0, count: 16_000))
        return t
    }

    func loadSpeech() {
        let model = speechModel
        transcriber = nil
        status = .loading("Loading \(model.name)…")
        Task {
            do {
                let t = try await withDownload(model.name, sizeGB: model.sizeGB) {
                    try await Self.loadTranscriber(model, progress: $0)
                }
                guard model == speechModel else { return }  // selection changed while loading
                transcriber = t
                refreshReady()
                // The dictionary's helper model can take as long to prepare as speech itself on a new Mac,
                // so dictation starts without it; it joins when ready.
                try? await t.setVocabulary(dictionary)
            } catch {
                status = .error("Speech model failed: \(error.localizedDescription)")
            }
        }
    }

    func loadCleaner() {
        cleaner = nil
        guard let spec = cleanerSpec else { refreshReady(); return }
        let speechDownloading = !speechModel.isDownloaded
        Task {
            do {
                // On a new Mac, download speech first: dictation needs it, and alone it arrives in about half
                // the time. Cleanup downloads while the speech model is being prepared for this Mac's chip.
                if speechDownloading, case .mlx(let id) = spec, !HuggingFaceCache.hasModel(id) {
                    while transcriber == nil, (downloads[speechModel.name] ?? 0) < 1 {
                        if case .error = status { break }  // speech failed; load cleanup anyway
                        try await Task.sleep(for: .milliseconds(250))
                    }
                }
                guard spec == cleanerSpec else { return }
                let c = try await makeCleaner(spec)
                guard spec == cleanerSpec else { return }  // selection changed while loading
                cleaner = c
                refreshReady()
            } catch {
                guard spec == cleanerSpec else { return }
                status = .error("Cleanup model failed: \(error.localizedDescription)")
            }
        }
    }

    private func makeCleaner(_ spec: CleanerSpec) async throws -> Cleaner {
        switch spec {
        case .mlx(let id):
            let known = CleanupModel.all.first { $0.id == id }
            return try await withDownload(known?.name ?? String(id.split(separator: "/").last ?? ""), sizeGB: known?.sizeGB) {
                try await MLXCleaner(modelID: id, progress: $0)
            }
        case .server(let url, let model):
            showLoading("Connecting to \(model)…")
            return try await ServerCleaner(baseURL: url, model: model)
        }
    }

    /// Runs a model load, showing download progress in the status and in Settings.
    private func withDownload<T>(_ name: String, sizeGB: Double?, _ load: (@escaping DownloadProgress) async throws -> T) async throws -> T {
        loadingNames.insert(name)
        loadStarts[name] = .now
        defer {
            Self.log.notice("\(name, privacy: .public) finished loading after \(self.secondsSince(self.loadStarts[name]), privacy: .public)")
            loadingNames.remove(name)
            downloads[name] = nil
        }
        showLoading("Loading \(name)…")
        return try await load { [weak self] fraction in
            Task { @MainActor in self?.reportDownload(name, sizeGB: sizeGB, fraction: fraction) }
        }
    }

    private func reportDownload(_ name: String, sizeGB: Double?, fraction: Double) {
        guard loadingNames.contains(name) else { return }  // a late update after the load finished
        let percent = Int(fraction * 100)
        let old = downloads[name]
        if let old, percent <= Int(old * 100) { return }  // only ever move forward
        downloads[name] = fraction
        if percent < 100 { downloadedThisLaunch = true }
        if percent >= 100 {
            if let old, old < 1 { Self.log.notice("\(name, privacy: .public) downloaded after \(self.secondsSince(self.loadStarts[name]), privacy: .public)") }
            showLoading("Loading \(name)…")
        } else {
            showLoading("Downloading \(name): \(percent)%" + (sizeGB.map { String(format: " of %.1f GB", $0) } ?? ""))
        }
    }

    /// Model progress shows in the status only until speech works; after that, cleanup loads quietly
    /// (Settings and the setup guide still show it) and dictation goes on without it meanwhile.
    private func showLoading(_ text: String) {
        if transcriber == nil { status = .loading(text) }
    }

    /// Startup timings, for finding what is slow on a new Mac:
    /// log show --last 30m --predicate 'subsystem == "io.github.vishwakt.ramble"'
    private static let log = Logger(subsystem: "io.github.vishwakt.ramble", category: "startup")

    private func secondsSince(_ start: ContinuousClock.Instant?) -> String {
        guard let start else { return "?" }
        return String(format: "%.1f s", Double(start.duration(to: .now).milliseconds) / 1000)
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

    /// Permissions, the fn key setting and the chosen models are all in place.
    private var setupComplete: Bool {
        let fnBlocked = hotkeyKey == .fn && !FnKey.isFree
        var cleanupMissing = false
        if case .mlx(let id) = cleanerSpec { cleanupMissing = !HuggingFaceCache.hasModel(id) }
        return accessibilityOK && Permissions.microphone == .authorized && !fnBlocked
            && speechModel.isDownloaded && !cleanupMissing
    }

    /// Ramble is ready to dictate as soon as the speech model is loaded. On a new Mac the cleanup model
    /// takes longest (the bigger download), so dictations meanwhile get the basic formatting only.
    private func refreshReady() {
        guard transcriber != nil else { return }
        switch status {
        case .loading: break
        case .error where cleanerSpec == nil || cleaner != nil: break  // a fixed choice after an error
        default: return  // already ready, or recording: leave it
        }
        status = .ready
        Self.log.notice("Ready to dictate after \(self.secondsSince(self.launchedAt), privacy: .public)")
        if downloadedThisLaunch || announceWhenReady {  // the user has been waiting, or just opened Ramble
            downloadedThisLaunch = false
            announceWhenReady = false
            announce("Ramble is ready · hold \(hotkeyKey.shortName) to talk")
        }
    }

    // MARK: Dictation

    private func startRecording() -> Bool {
        guard status == .ready else { NSSound.beep(); return false }
        micLive = false
        pressedAt = .now
        status = .recording  // the pill shows at once, grey until the microphone is live
        recorder.start { [weak self] error in
            Task { @MainActor in
                guard let self else { return }
                self.handsFree = false
                self.gesture.reset()
                self.status = .error("Microphone: \(error.localizedDescription)")
            }
        }
        wakeModelsIfIdle()
        return true
    }

    private func microphoneLive() {
        guard status == .recording, !micLive else { return }
        micLive = true
        if playsListeningSound { listeningSound?.stop(); listeningSound?.play() }
        Self.log.notice("Microphone live \(self.secondsSince(self.pressedAt), privacy: .public) after the key press")
    }

    private func cancelRecording() {
        guard status == .recording else { return }
        recorder.stop()
        handsFree = false
        micLive = false
        audioLevel = 0
        status = .ready
    }

    private func finishRecording() {
        guard status == .recording else { return }
        // Only after the start tone played, so the two always come as a pair.
        if micLive && playsListeningSound { listeningSound?.stop(); stoppedSound?.stop(); stoppedSound?.play() }
        handsFree = false
        micLive = false
        audioLevel = 0
        status = .transcribing
        recorder.stop { [weak self] samples in
            Task { @MainActor in self?.finish(samples) }
        }
    }

    private func finish(_ samples: [Float]) {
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
    /// When the Mac has been idle, macOS powers down the Neural Engine and GPU, which made the first
    /// dictation after a pause slow (up to several times slower on older Macs). Waking the models
    /// as recording starts hides that behind the time the user spends talking.
    private func wakeModelsIfIdle() {
        if let lastUse, lastUse.duration(to: .now) < .seconds(20) { return }
        wakeModels()
    }

    func wakeModels() {
        lastUse = .now
        let (transcriber, cleaner) = (self.transcriber, self.cleaner)
        Task.detached { _ = try? await transcriber?.transcribe([Float](repeating: 0, count: 8_000)) }
        Task.detached { await cleaner?.warmUp() }
    }

    func process(_ samples: [Float]) async -> Dictation? {
        defer { lastUse = .now }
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
            let output = TextTidy.unquote(try await cleaner.clean(cleaned, hint: PersonalDictionary.cleanupHint(dictionary)),
                                          input: cleaned)
            if TextTidy.isRewrite(output, of: cleaned) {
                // It answered instead of tidying: paste what was said, uncleaned.
                Self.log.notice("Cleanup answered instead of tidying; pasted the transcript")
            } else {
                // In case the model changed a spelling back or left stray punctuation.
                cleaned = TextTidy.apply(PersonalDictionary.apply(dictionary, to: output))
            }
            cleanupMs = (clock.now - start).milliseconds
        }
        return Dictation(raw: raw, cleaned: cleaned, audioSeconds: audioSeconds, speechMs: speechMs, cleanupMs: cleanupMs)
    }

    /// Loads only the cleanup model (for --lines test mode, which skips speech).
    func loadCleanerOnly() async throws {
        cleaner = nil
        if let spec = cleanerSpec { cleaner = try await makeCleaner(spec) }
    }

    /// Loads the selected models and waits until both are ready (for --file test mode).
    func loadAndWait() async throws {
        let model = speechModel
        let t = try await withDownload(model.name, sizeGB: model.sizeGB) { try await Self.loadTranscriber(model, progress: $0) }
        try await t.setVocabulary(dictionary)
        transcriber = t
        cleaner = nil
        if let spec = cleanerSpec { cleaner = try await makeCleaner(spec) }
        status = .ready
    }
}

extension AppState {
    /// Sample stats and a last dictation for README screenshots (--screenshots). Never saved.
    func useSampleContent(records: [DictationRecord], last: Dictation) {
        self.records = records
        self.last = last
        status = .ready
    }

    /// Sample download progress for the setup window screenshot.
    func useSampleDownloads(_ downloads: [String: Double]) {
        self.downloads = downloads
        loadingNames = Set(downloads.keys)
        status = downloads.isEmpty ? .ready : .loading("Downloading")
    }
}

extension Duration {
    var milliseconds: Int { Int(components.seconds * 1000 + components.attoseconds / 1_000_000_000_000_000) }
}
