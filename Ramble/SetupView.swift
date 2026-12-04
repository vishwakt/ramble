import AVFoundation
import SwiftUI

/// The first-run guide: permissions, the fn key setting and the model download, each with a live checkmark.
/// Opens on first launch, and later from "Setup Guide…" in the menu bar icon's right-click menu.
struct SetupView: View {
    @EnvironmentObject var state: AppState
    @State private var microphone = Permissions.microphone
    @State private var fnFree = FnKey.isFree
    @State private var tryText = ""
    private let refresh = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var key: String { state.hotkeyKey.shortName }
    private var usesFn: Bool { state.hotkeyKey == .fn }
    private var allDone: Bool {
        microphone == .authorized && state.accessibilityOK && (fnFree || !usesFn) && state.isReady
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Welcome to Ramble").font(.title2.bold())
                    Text("Hold a key, talk, and your words are typed in any app. Everything runs on your Mac.")
                        .foregroundStyle(.secondary)
                }
            }

            SetupStep(number: 1, title: "Allow the microphone",
                      detail: "Ramble listens only while you hold the key.",
                      done: microphone == .authorized) {
                if microphone == .notDetermined {
                    Button("Allow Microphone") {
                        Task {
                            _ = await Permissions.requestMicrophone()
                            microphone = Permissions.microphone
                        }
                    }
                } else if microphone != .authorized {
                    Button("Open Microphone Settings") { Permissions.openMicrophoneSettings() }
                }
            }

            SetupStep(number: 2, title: "Allow Accessibility",
                      detail: "Lets Ramble notice the \(key) key in other apps and paste your words. "
                          + "In the list that opens, turn Ramble on.",
                      done: state.accessibilityOK) {
                Button("Open Accessibility Settings") {
                    _ = Permissions.accessibilityGranted(prompt: true)  // adds Ramble to the list
                    Permissions.openAccessibilitySettings()
                }
            }

            if usesFn {
                SetupStep(number: 3, title: "Free up the fn (🌐) key",
                          detail: "In Keyboard settings, set \"Press 🌐 key to\" to Do Nothing, "
                              + "so macOS doesn't open the emoji picker when you hold it.",
                          done: fnFree) {
                    HStack {
                        Button("Open Keyboard Settings") { FnKey.openKeyboardSettings() }
                        Button("Use Right ⌥ Option instead") { state.hotkeyKey = .rightOption }
                            .buttonStyle(.link)
                    }
                }
            }

            SetupStep(number: usesFn ? 4 : 3, title: "Download the models",
                      detail: state.isReady
                          ? "Downloaded. Speech recognition and cleanup now work offline."
                          : "About 2.6 GB the first time, so it can take a few minutes. You can close this "
                              + "window: Ramble keeps downloading and tells you when it's ready.",
                      done: state.isReady) {
                ForEach(state.downloads.keys.sorted(), id: \.self) { name in
                    let fraction = state.downloads[name] ?? 0
                    ProgressView(value: fraction) {
                        Text(fraction >= 1 ? "Preparing \(name)…" : name).font(.caption)
                    } currentValueLabel: {
                        Text("\(Int(fraction * 100))%").font(.caption)
                    }
                }
                if state.downloads.isEmpty, !state.isReady {
                    if case .error(let message) = state.status {
                        Text(message).font(.caption).foregroundStyle(.red)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                }
            }

            Divider()

            if allDone {
                VStack(alignment: .leading, spacing: 8) {
                    Text("You're all set. Try it: click in the box, hold \(key), say something, and let go.")
                        .font(.callout.weight(.medium))
                    TextField("Your words appear here", text: $tryText, axis: .vertical)
                        .lineLimit(3...5)
                        .textFieldStyle(.roundedBorder)
                }
            }

            HStack {
                Text("Settings: right-click the menu bar icon.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(allDone ? "Done" : "Close") { Windows.close("setup") }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 540)
        .fixedSize(horizontal: false, vertical: true)
        .onReceive(refresh) { _ in
            microphone = Permissions.microphone
            fnFree = FnKey.isFree
        }
    }
}

private struct SetupStep<Actions: View>: View {
    let number: Int
    let title: String
    let detail: String
    let done: Bool
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle().fill(done ? Color.green : Color.secondary.opacity(0.2)).frame(width: 26, height: 26)
                if done {
                    Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.white)
                } else {
                    Text("\(number)").font(.callout.bold())
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if !done { actions() }
            }
        }
    }
}
