import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var state: AppState
    @State private var launchAtLogin = LaunchAtLogin.isOn
    @State private var launchError: String?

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

                Picker("Hotkey", selection: $state.hotkeyKey) {
                    ForEach(HotkeyKey.allCases) { Text($0.name).tag($0) }
                }
                if state.hotkeyKey == .fn {
                    Text("Set System Settings > Keyboard > \"Press 🌐 key to\" to Do Nothing, and turn off fn in other dictation apps.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }

            Section("Models") {
                Picker("Speech", selection: $state.speechModel) {
                    ForEach(SpeechModel.allCases) { Text($0.name).tag($0) }
                }
                Text(state.speechModel.detail).font(.caption).foregroundStyle(.secondary)

                Picker("Cleanup", selection: $state.cleanupChoice) {
                    ForEach(CleanupModel.all) { Text($0.name).tag($0.id) }
                }
                Text(CleanupModel.all.first { $0.id == state.cleanupChoice }?.detail ?? "")
                    .font(.caption).foregroundStyle(.secondary)
                if state.cleanupChoice == CleanupModel.custom.id {
                    TextField("Model", text: $state.customCleanupID, prompt: Text("mlx-community/Model-Name-4bit"))
                        .onSubmit { state.loadCleaner() }
                    Text("Press Return to load.").font(.caption).foregroundStyle(.secondary)
                }
            }

            Section("Dictionary") {
                HStack {
                    Text(state.dictionary.isEmpty ? "No words yet" : "\(state.dictionary.count) words")
                    Spacer()
                    Button("Edit…") { Windows.showDictionary(state) }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
    }
}
