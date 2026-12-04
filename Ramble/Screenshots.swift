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
        save(Pill(mode: .listening, wave: wave, time: 2).padding(30), .darkAqua, dir.appendingPathComponent("pill-listening.png"))
        save(Pill(mode: .handsFree(key: "fn"), wave: wave, time: 2).padding(30), .darkAqua,
             dir.appendingPathComponent("pill-hands-free.png"))
        for i in 60..<90 { wave = motion.step(level: nil, at: Double(i) / 30) }
        save(Pill(mode: .working("Cleaning up"), wave: wave, time: 3).padding(30), .darkAqua,
             dir.appendingPathComponent("pill-cleaning.png"))

        save(Pill(mode: .message("Ramble is ready · hold fn to talk"), wave: wave, time: 3).padding(30), .darkAqua,
             dir.appendingPathComponent("pill-ready.png"))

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
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}
