import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var state: AppState
    @State private var launchAtLogin: Bool
    @State private var launchError: String?
    @State private var serverModels: [String] = []
    @State private var serverMessage: String?
    @State private var stored: [StoredModel] = []
    @State private var checksForUpdates = true

    private let sampleStored: [StoredModel]?

    /// `launchAtLogin` and `sampleStored` replace the real setting and models on disk, for screenshots only.
    init(launchAtLogin: Bool? = nil, sampleStored: [StoredModel]? = nil) {
        _launchAtLogin = State(initialValue: launchAtLogin ?? LaunchAtLogin.isOn)
        self.sampleStored = sampleStored
    }

    var body: some View {
        Form {
            Section("General") {
                Toggle("Open Ramble when you log in", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in
                        do {
                            try LaunchAtLogin.set(on)
                            launchError = nil
                        } catch {
                            launchError = error.localizedDescription
                        }
                        launchAtLogin = LaunchAtLogin.isOn
                    }
                if let launchError {
                    Text(launchError).font(.caption).foregroundStyle(.red)
                }
                Toggle("Check for updates automatically", isOn: $checksForUpdates)
                    .onChange(of: checksForUpdates) { _, on in state.updater?.automaticallyChecks = on }
                Toggle("Show a small pill at the bottom of the screen when idle", isOn: $state.showIdlePill)
                Toggle("Play sounds when Ramble starts and stops listening", isOn: $state.playsListeningSound)
                if state.showIdlePill, let until = state.idlePillHiddenUntil {
                    HStack {
                        Text("Hidden until \(until.formatted(date: .omitted, time: .shortened))")
                            .font(.caption).foregroundStyle(.secondary)
                        Button("Show Now") { state.showIdlePillNow() }.controlSize(.small)
                    }
                }

                Picker("Hotkey", selection: $state.hotkeyKey) {
                    ForEach(HotkeyKey.allCases) { Text($0.name).tag($0) }
                }
                if state.hotkeyKey == .fn && !FnKey.isFree {
                    Text("Set System Settings > Keyboard > \"Press 🌐 key to\" to Do Nothing, and turn off fn in other dictation apps.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }

            Section("Models") {
                ModelProgress()
                if case .error(let message) = state.status {
                    Text(message).font(.caption).foregroundStyle(.red)
                }

                Picker("Speech", selection: $state.speechModel) {
                    ForEach(SpeechModel.allCases) { model in
                        Text(model.name + (model.isDownloaded ? "" : String(format: "  (%.1f GB download)", model.sizeGB)))
                            .tag(model)
                    }
                }
                Text(state.speechModel.detail).font(.caption).foregroundStyle(.secondary)

                Picker("Cleanup", selection: $state.cleanupChoice) {
                    ForEach(CleanupModel.all) { model in
                        Text(model.name + downloadNote(model)).tag(model.id)
                    }
                }
                Text(CleanupModel.all.first { $0.id == state.cleanupChoice }?.detail ?? "")
                    .font(.caption).foregroundStyle(.secondary)
                if state.cleanupChoice == CleanupModel.custom.id {
                    TextField("Model", text: $state.customCleanupID, prompt: Text("mlx-community/Model-Name-4bit"))
                        .onSubmit { state.loadCleaner() }
                    Text("Press Return to load.").font(.caption).foregroundStyle(.secondary)
                }
                if state.cleanupChoice == CleanupModel.server.id {
                    serverSettings
                }
            }

            Section("Dictionary") {
                HStack {
                    Text(state.dictionary.isEmpty ? "No words yet" : "\(state.dictionary.count) words")
                    Spacer()
                    Button("Edit…") { Windows.showDictionary(state) }
                }
            }

            Section("Storage") {
                ForEach(stored) { model in
                    HStack {
                        Text(model.name)
                        Spacer()
                        Text(ModelStorage.format(model.bytes)).foregroundStyle(.secondary)
                        if inUse(model) {
                            Text("In use").foregroundStyle(.secondary).frame(width: 60)
                        } else {
                            Button("Delete") {
                                try? ModelStorage.delete(model)
                                stored = ModelStorage.onDisk(customID: state.customCleanupID)
                            }
                            .frame(width: 60)
                        }
                    }
                }
                if stored.isEmpty { Text("No models downloaded yet").foregroundStyle(.secondary) }
                HStack {
                    Text("Removes Ramble and the models it downloaded.").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Uninstall Ramble…") { Uninstaller.run(state) }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { checksForUpdates = state.updater?.automaticallyChecks ?? true }
        .onReceive(state.$status) { _ in stored = sampleStored ?? ModelStorage.onDisk(customID: state.customCleanupID) }
        .task(id: state.cleanupChoice) {
            if state.cleanupChoice == CleanupModel.server.id { await refreshServerModels() }
        }
    }

    private func inUse(_ model: StoredModel) -> Bool {
        switch model.id {
        case state.speechModel.rawValue: return true
        case ModelStorage.vocabularyHelperID: return state.speechModel.rawValue.hasPrefix("parakeet") && !state.dictionary.isEmpty
        default: return state.cleanerSpec == .mlx(model.id)
        }
    }

    private func downloadNote(_ model: CleanupModel) -> String {
        guard let size = model.sizeGB, !HuggingFaceCache.hasModel(model.id) else { return "" }
        return String(format: "  (%.1f GB download)", size)
    }

    @ViewBuilder private var serverSettings: some View {
        TextField("Server", text: $state.serverURL, prompt: Text("http://localhost:11434/v1"))
            .onSubmit { Task { await refreshServerModels() } }
        Text("Ollama: http://localhost:11434/v1 · LM Studio: http://localhost:1234/v1")
            .font(.caption).foregroundStyle(.secondary)
        if !ServerCleaner.isLocal(URL(string: state.serverURL)) {
            Text("This server is not on your Mac. What you dictate will be sent to it.")
                .font(.caption).foregroundStyle(.orange)
        }
        HStack {
            Picker("Model", selection: $state.serverModel) {
                if state.serverModel.isEmpty { Text("Choose…").tag("") }
                ForEach(Array(Set(serverModels + [state.serverModel]).filter { !$0.isEmpty }).sorted(), id: \.self) {
                    Text($0).tag($0)
                }
            }
            Button("Refresh") { Task { await refreshServerModels() } }
        }
        .onChange(of: state.serverModel) { state.loadCleaner() }
        if let serverMessage {
            Text(serverMessage).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func refreshServerModels() async {
        guard let url = URL(string: state.serverURL.trimmingCharacters(in: .whitespaces)), url.host() != nil else {
            serverMessage = "Enter the server's address, for example http://localhost:11434/v1"
            return
        }
        do {
            serverModels = try await ServerCleaner.models(at: url)
            serverMessage = serverModels.isEmpty ? "No models found. Pull one in Ollama or load one in LM Studio first." : nil
            if state.serverModel.isEmpty, let first = serverModels.first { state.serverModel = first }
        } catch {
            serverModels = []
            serverMessage = error.localizedDescription
        }
    }
}
