import AppKit
import SwiftUI

/// `Ramble --screenshots <folder>` draws the panel, Settings and the listening pill with sample
/// content, in light and dark mode, for the README. Nothing is recorded and no setting is changed.
@MainActor
enum Screenshots {
    static func run(to folder: String) {
        let dir = URL(fileURLWithPath: folder, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let state = AppState(speech: .parakeetV3, cleanup: CleanupModel.qwen25, dictionary: [
            DictionaryEntry(term: "Kubernetes"),
            DictionaryEntry(term: "Claude Code", heardAs: ["cloud code"]),
            DictionaryEntry(term: "Kowalczyk", heardAs: ["cove all chick"]),
        ])
        let now = Date()
        state.useSampleContent(records: [
            DictationRecord(date: now.addingTimeInterval(-3 * 86_400), words: 2_150, spokenWords: 2_310, seconds: 900),
            DictationRecord(date: now.addingTimeInterval(-86_400), words: 1_480, spokenWords: 1_560, seconds: 610),
            DictationRecord(date: now.addingTimeInterval(-3_600), words: 940, spokenWords: 1_010, seconds: 380),
            DictationRecord(date: now.addingTimeInterval(-60), words: 12, spokenWords: 18, seconds: 5.8),
        ], last: Dictation(
            raw: "um so the launch is on Friday no wait Monday and the budget is twelve hundred dollars",
            cleaned: "So the launch is on Monday, and the budget is $1,200.",
            audioSeconds: 5.8, speechMs: 61, cleanupMs: 640))

        for (name, appearance) in [("dark", NSAppearance.Name.darkAqua), ("light", .aqua)] {
            save(MenuView().environmentObject(state).background(Color(nsColor: .windowBackgroundColor)),
                 appearance, dir.appendingPathComponent("panel-\(name).png"))
            save(SettingsView(launchAtLogin: true).environmentObject(state), appearance, dir.appendingPathComponent("settings-\(name).png"))
        }

        state.useSampleDownloads(["Qwen2.5 1.5B Instruct": 0.42, "Parakeet TDT v3 (25 languages)": 1])
        save(SetupView().environmentObject(state), .aqua, dir.appendingPathComponent("setup-downloading.png"))
        state.useSampleDownloads([:])
        save(SetupView().environmentObject(state), .darkAqua, dir.appendingPathComponent("setup-ready.png"))

        let motion = WaveMotion()
        var wave = WaveState()
        save(Pill(mode: .starting, wave: motion.step(level: 0, at: 0), time: 0).padding(30), .darkAqua,
             dir.appendingPathComponent("pill-starting.png"))
        save(HStack(spacing: 30) { IdlePill(ready: false); IdlePill(ready: true) }.padding(30).background(Color(white: 0.5)),
             .darkAqua, dir.appendingPathComponent("pill-idle.png"))
        for i in 0..<60 { wave = motion.step(level: 0.05 + 0.04 * Float(sin(Double(i) / 3)), at: Double(i) / 30) }
        let listeningWave = wave
        save(Pill(mode: .listening, wave: wave, time: 2).padding(30), .darkAqua, dir.appendingPathComponent("pill-listening.png"))
        save(Pill(mode: .handsFree(key: "fn"), wave: wave, time: 2).padding(30), .darkAqua,
             dir.appendingPathComponent("pill-hands-free.png"))
        for i in 60..<90 { wave = motion.step(level: nil, at: Double(i) / 30) }
        save(Pill(mode: .working("Cleaning up"), wave: wave, time: 3).padding(30), .darkAqua,
             dir.appendingPathComponent("pill-cleaning.png"))

        save(Pill(mode: .message("Ramble is ready · hold fn to talk"), wave: wave, time: 3).padding(30), .darkAqua,
             dir.appendingPathComponent("pill-ready.png"))

        // The README's images: the real views above, on a backdrop in the icon's colors.
        let stored = [
            StoredModel(id: SpeechModel.parakeetV3.rawValue, name: SpeechModel.parakeetV3.name, files: [], bytes: 483_300_000),
            StoredModel(id: ModelStorage.vocabularyHelperID, name: "Parakeet dictionary helper", files: [], bytes: 102_900_000),
            StoredModel(id: CleanupModel.qwen25, name: "Qwen2.5 1.5B Instruct", files: [], bytes: 878_500_000),
        ]
        save(Showcase.hero(wave: listeningWave), .darkAqua, dir.appendingPathComponent("hero.jpg"))
        save(Showcase.pillStates(listening: listeningWave, working: wave), .darkAqua, dir.appendingPathComponent("pill-states.jpg"))
        save(Showcase.panelAndSettings(state: state, stored: stored), .darkAqua, dir.appendingPathComponent("showcase.jpg"))

        let bar = HStack(spacing: 0) {
            ForEach([Color(white: 0.93), Color(white: 0.16)], id: \.self) { background in
                Image(nsImage: MenuBarIcon.mark(opacity: 1)).renderingMode(.template)
                    .foregroundStyle(background == Color(white: 0.16) ? Color.white : Color.black)
                    .frame(width: 44, height: 24).background(background)
            }
        }
        save(bar, .aqua, dir.appendingPathComponent("menubar-icon.png"))

        print("Saved screenshots to \(dir.path)")
        exit(0)
    }

    private static func save<V: View>(_ view: V, _ appearance: NSAppearance.Name, _ url: URL) {
        let host = NSHostingView(rootView: view)
        host.appearance = NSAppearance(named: appearance)
        let size = host.fittingSize
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless,
                              backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.contentView = host
        host.frame = NSRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))  // let SwiftUI finish drawing
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        // The README's composites are opaque gradients: as JPEG they are a tenth of the size.
        let jpeg = url.pathExtension == "jpg"
        try? rep.representation(using: jpeg ? .jpeg : .png, properties: jpeg ? [.compressionFactor: 0.88] : [:])?.write(to: url)
    }
}

/// Compositions for the README: a backdrop in Ramble's colors, simple window frames, and the app's real views.
@MainActor
enum Showcase {
    static var backdrop: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.10, green: 0.08, blue: 0.19), Color(red: 0.04, green: 0.04, blue: 0.08)],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Color(nsColor: PillStyle.colors[0]).opacity(0.30), .clear],
                           center: UnitPoint(x: 0.15, y: 0.1), startRadius: 0, endRadius: 520)
            RadialGradient(colors: [Color(nsColor: PillStyle.colors[2]).opacity(0.22), .clear],
                           center: UnitPoint(x: 0.9, y: 0.95), startRadius: 0, endRadius: 560)
        }
    }

    /// A writing app with a dictated sentence just pasted, and the pill listening for the next one.
    static func hero(wave: WaveState) -> some View {
        ZStack {
            backdrop
            VStack(spacing: 0) {
                WindowFrame(title: "Launch update") {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("To: Product team").foregroundStyle(.secondary)
                        Divider()
                        Text("Hi all,")
                        (Text("So the launch is on Monday, and the budget is $1,200.")
                            .foregroundColor(.primary)
                         + Text(" I'll send the final checklist by Thursday.").foregroundColor(.primary))
                            .padding(.vertical, 2)
                            .background(Color(nsColor: PillStyle.colors[1]).opacity(0.22), in: RoundedRectangle(cornerRadius: 4))
                        HStack(spacing: 1) {
                            Text("Thanks,")
                            Rectangle().fill(Color.accentColor).frame(width: 2, height: 20)
                        }
                    }
                    .font(.system(size: 17))
                    .padding(26)
                    .frame(width: 720, height: 236, alignment: .topLeading)
                }
                Spacer().frame(height: 56)
                Pill(mode: .listening, wave: wave, time: 2).flattened()
            }
            .padding(.top, 56)
        }
        .frame(width: 1200, height: 500)
    }

    /// The pill's states, left to right as a dictation goes.
    static func pillStates(listening: WaveState, working: WaveState) -> some View {
        let items: [(String, AnyView)] = [
            ("Ready", AnyView(IdlePill(ready: true).frame(height: 50).flattened())),
            ("Opening the microphone", AnyView(Pill(mode: .starting, wave: WaveState(), time: 0.3).flattened())),
            ("Listening", AnyView(Pill(mode: .listening, wave: listening, time: 2).flattened())),
            ("Cleaning up", AnyView(Pill(mode: .working("Cleaning up"), wave: working, time: 3).flattened())),
        ]
        return ZStack {
            backdrop
            HStack(alignment: .top, spacing: 44) {
                ForEach(items.indices, id: \.self) { i in
                    VStack(spacing: 16) {
                        items[i].1
                        Text(items[i].0).font(.system(size: 14, weight: .medium)).foregroundStyle(.white.opacity(0.7))
                    }
                }
            }
        }
        .frame(width: 1200, height: 190)
    }

    /// Settings, with the menu bar panel open in front of it.
    static func panelAndSettings(state: AppState, stored: [StoredModel]) -> some View {
        ZStack(alignment: .topLeading) {
            backdrop
            WindowFrame(title: "Ramble Settings") {
                SettingsView(launchAtLogin: true, sampleStored: stored).environmentObject(state)
            }
            .offset(x: 500, y: 60)
            MenuView().environmentObject(state)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                .background(Color(white: 0.12), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.12)))
                .shadow(color: .black.opacity(0.5), radius: 30, y: 14)
                .offset(x: 190, y: 210)
        }
        .frame(width: 1200, height: 900, alignment: .topLeading)
    }
}

/// A plain macOS-style window: rounded corners, a title bar with the three buttons, and a soft shadow.
private struct WindowFrame<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    ForEach([Color(red: 1, green: 0.37, blue: 0.34), Color(red: 1, green: 0.74, blue: 0.18),
                             Color(red: 0.16, green: 0.79, blue: 0.25)], id: \.self) { Circle().fill($0).frame(width: 12, height: 12) }
                    Spacer()
                }
                .padding(.leading, 14)
            }
            .frame(height: 36)
            content()
        }
        .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.12)))
        .fixedSize()  // as wide as its content, not the whole image
        .shadow(color: .black.opacity(0.55), radius: 40, y: 20)
    }
}

private extension View {
    /// Draws the view and its shadows as one image first. Drawn straight into a screenshot, the pill's
    /// shadows leave a thin line at each end.
    func flattened() -> some View {
        padding(40).drawingGroup().padding(-40)
    }
}
