<p align="center">
  <img src="docs/images/icon.png" width="128" height="128" alt="Ramble icon">
</p>

<h1 align="center">Ramble</h1>

<p align="center">
  <b>Private dictation for your Mac.</b><br>
  Hold a key, ramble, let go: clean text appears in whatever app you are typing in.<br>
  Everything runs on your Mac. No account, no subscription, no telemetry.
</p>

<p align="center">
  <a href="https://github.com/vishwakt/ramble/releases/latest"><b>Download for macOS</b></a> · Apple Silicon · macOS 14+ · free and open source
</p>

<p align="center">
  <img src="docs/images/hero.jpg" width="820" alt="A dictated sentence pasted into an email, with Ramble's pill listening at the bottom of the screen">
</p>

## What it does

- **Hold-to-talk in any app.** Hold fn (🌐), speak, release. The text is pasted where your cursor is.
- **Hands-free for longer thoughts.** Double-tap the key to keep listening without holding the key. Tap it once more to finish.
- **Your choice of key.** fn (🌐 Globe), Right ⌥ Option, Right ⌘ Command, or Right ⌃ Control on external keyboards (MacBooks don't have one).
- **See that it is listening.** A small pill at the bottom of the screen ripples with your voice while Ramble listens, glows while you are hands-free, and settles while it transcribes. It stays grey for the moment the microphone takes to open (a second or two with Bluetooth headphones), then turns to color with a short, soft tone, so you know when to start talking. Between dictations a tiny pill waits there, lit once Ramble is ready. Right-click it to hide it for an hour or for good.
- **Personal dictionary.** Add names and jargon so Ramble spells them your way. With Parakeet, Ramble re-checks the audio for your words (CTC vocabulary boosting), so a name it used to mishear comes out right. You can also list what it types instead ("cloud code" for "Claude Code").
- **Your stats.** Words dictated today and this week, time saved compared with typing, and your speaking pace.
- **Pick your speech model.** NVIDIA Parakeet (v3 multilingual or v2 English) or OpenAI Whisper (Large v3 Turbo or Small), running on the Neural Engine.
- **Pick your cleanup model, or none.** An open-weight LLM removes "um"s, false starts and self-corrections ("at 3, no wait, at 4" becomes "at 4"), fixes punctuation, and turns "question mark" into `?`. Choose Qwen3, Llama 3.2, Gemma 4, Qwen2.5, any MLX model from Hugging Face, or turn cleanup off.
- **Numbers the way you type them.** "Ninety-nine dollars" becomes $99, "three thirty pm" becomes 3:30 PM, "twenty five percent" becomes 25%, and "read slash write" becomes read/write. Amounts are converted even with cleanup off; slashes and spoken commands like "new paragraph" need cleanup.
- **Starts with your Mac.** Ramble opens when you log in. Turn this off in Settings.
- **Fast.** About 1 second from releasing the key to pasted text on an M-series Mac with the default models.

<p align="center">
  <img src="docs/images/pill-states.jpg" width="820" alt="The pill's states: a tiny ready pill, grey while the microphone opens, a colored wave while listening, and cleaning up">
</p>

<p align="center">
  <img src="docs/images/showcase.jpg" width="820" alt="The menu bar panel with today's words, time saved, pace and the last dictation, in front of Ramble Settings">
</p>

## Make it yours

Right-click the menu bar icon (or click the gear in its panel) and choose **Settings**.

| Setting | Choices | Default |
|---|---|---|
| Open Ramble when you log in | on or off | on |
| Check for updates automatically | on or off; right-click the menu bar icon for **Check for Updates…** any time | on |
| Show a small pill at the bottom of the screen when idle | lit when Ramble is ready, faint while it loads | on |
| Play sounds when Ramble starts and stops listening | a short rising tone when the microphone is live, a falling one when you let go | on |
| Hotkey | fn (🌐 Globe), Right ⌥ Option, Right ⌘ Command, Right ⌃ Control | fn |
| Speech model | Parakeet v3 (25 languages), Parakeet v2 (English), Whisper Large v3 Turbo (99 languages), Whisper Small | Parakeet v3 |
| Cleanup model | Qwen3 4B, Llama 3.2 3B, Gemma 4 E2B, Qwen2.5 1.5B, any MLX model from Hugging Face, a model in Ollama or LM Studio, or Off | Qwen2.5 1.5B (smallest download) |
| Personal dictionary | names, jargon and spellings, plus what Ramble mishears them as | empty |
| Storage | see the models on your Mac and how much space each one takes; delete the ones you no longer use | |

Things to try:

- **Pick the speed you want.** Cleanup off pastes in about 0.1 seconds. Qwen2.5 1.5B, the default, is the quickest cleanup and the smallest download; Qwen3 4B is slower but the most careful, so switch to it if cleanup drops a word you meant.
- **Teach it your words.** Add your name, your company and your tools to the dictionary. If Ramble keeps typing "cloud code", add `Claude Code` with "heard as" `cloud code`.
- **Save your email address.** Add it as a dictionary word, with how you say it as "heard as", for example `jane t at gmail dot com`.
- **Dictate punctuation and layout.** Say "question mark", "comma", "new line" or "new paragraph".
- **Correct yourself out loud.** "Let's meet at 3, no wait, at 4" is typed as "Let's meet at 4".
- **Go hands-free** for long messages: double-tap the hotkey, talk as long as you like, tap once to finish.
- **Bring your own model.** If you already run Ollama or LM Studio, choose it under Cleanup and pick any model you have.
- **Compare models on your own voice** with test mode (see below).

## Requirements

- A Mac with Apple Silicon (M1 or later), macOS 14 or later
- 1 to 4 GB of disk for the models you choose (downloaded on first use)

## Get started

1. **Download** [Ramble.zip](https://github.com/vishwakt/ramble/releases/latest/download/Ramble.zip). Safari unzips it for you; in other browsers, double-click it in Downloads.
2. **Open Ramble** from Downloads. It asks to move itself into your Applications folder: click **Move to Applications**. Ramble is signed and notarized by Apple, so it opens like any other app.
3. **Look for the Ramble icon <img src="docs/images/menubar-icon.png" height="18" alt="Ramble menu bar icon"> in the menu bar** at the top right of the screen. Ramble lives there, not in the Dock, and has no window of its own. If your menu bar is full, macOS may hide the icon (on MacBooks, behind the camera notch); open Ramble again from Applications to reach the guide and Settings.
4. **Follow the setup guide** that opens. (If Ramble was on this Mac before and everything is still set up, you see "Ramble is ready" at the bottom of the screen instead.) The guide walks you through four steps and ticks each one off as you finish it:
   - **Microphone:** click Allow.
   - **Accessibility:** click Open Accessibility Settings and turn Ramble on. Ramble needs this to notice the hotkey in other apps and to paste for you.
   - **fn key:** in Keyboard settings, set "Press 🌐 key to" to **Do Nothing**. (Or switch to Right ⌥ Option.)
   - **Models:** Ramble downloads its speech and cleanup models, about 1.3 GB. Speech comes first, so you can dictate after about a minute; until the cleanup model follows, dictations get basic formatting only. You can close the guide: when Ramble is ready, a message at the bottom of the screen says so.
5. **Try it.** Click into any text field, such as a note, an email or a chat. Hold fn, say something, and let go. Your words appear where the cursor is.

You can reopen the guide any time: open Ramble again from Applications, or right-click the menu bar icon and choose **Setup Guide…**.

| Gesture | What happens |
|---|---|
| Hold fn, talk, release | Records while held, then pastes |
| Double-tap fn | Starts hands-free recording |
| Tap fn (while hands-free) | Stops, then pastes |
| A single quick tap | Ignored |

fn is the default key. If you prefer Right ⌥ Option, Right ⌘ Command or Right ⌃ Control, pick it under **Hotkey** in Settings. For fn, the setup guide asks you to set System Settings > Keyboard > "Press 🌐 key to" to **Do Nothing**, so macOS does not open the emoji picker or switch input sources, and to make sure no other dictation app is using fn.

## Build from source

You need Xcode 16 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
git clone https://github.com/vishwakt/ramble.git
cd ramble
./scripts/build.sh
open build/Ramble.app
```

If you have an Apple Development certificate (Xcode > Settings > Accounts > Manage Certificates), the script signs with it, so macOS keeps Ramble's Accessibility permission across rebuilds. Without one it signs ad-hoc.

To work in Xcode, run `xcodegen generate` and open `Ramble.xcodeproj`. Run the unit tests with:

```bash
xcodegen generate && xcodebuild test -scheme Ramble -destination "platform=macOS,arch=arm64" -skipMacroValidation
```

## Models

| Speech model | Languages | Size |
|---|---|---|
| Parakeet TDT v3 (default) | 25 European languages | ~0.5 GB |
| Parakeet TDT v2 | English | ~0.5 GB |
| Whisper Large v3 Turbo | 99 languages | ~0.6 GB |
| Whisper Small (English) | English | ~0.2 GB |

| Cleanup model | License | Size |
|---|---|---|
| Off | | |
| Qwen3 4B Instruct | Apache 2.0 | ~2.1 GB |
| Llama 3.2 3B Instruct | Llama 3.2 Community | ~1.7 GB |
| Gemma 4 E2B | Gemma | ~3.3 GB |
| Qwen2.5 1.5B Instruct (default) | Apache 2.0 | ~0.8 GB |
| Custom | any `mlx-community` instruct model | |
| Ollama or LM Studio | any model you already run there | none, uses your server |

Models download the first time you choose them. Settings shows each model's download size before you pick it, and a progress bar while it downloads. They are stored in `~/.cache/huggingface` (cleanup), `~/Library/Application Support/FluidAudio` (Parakeet) and `~/Library/Application Support/Ramble/whisperkit` (Whisper). Other apps that use the same libraries share the first two folders, so a model already on your Mac is used as it is, not downloaded again. Switching models keeps the old one, so switching back is instant; to free the space, delete it under Settings > Storage.

### Use a model from Ollama or LM Studio

If you already run local models, Ramble can use them for cleanup instead of downloading its own copy. In Settings, set Cleanup to **Ollama or LM Studio…**, enter the server address (`http://localhost:11434/v1` for Ollama, `http://localhost:1234/v1` for LM Studio), and pick a model. Any server with an OpenAI-compatible chat API works. Instruct models work best; if a reasoning model thinks out loud, Ramble keeps only its answer.

### Early measurements

M5 MacBook, 32 GB, after warm-up. Clips were generated with macOS text-to-speech, so real speech will be harder. Treat these as a starting point, not a benchmark.

| Step | Model | Clip | Time | Notes |
|---|---|---|---|---|
| Speech | Parakeet v3 | 11.3 s | 61 ms | |
| Speech | Parakeet v2 | 4.8 s | 47 ms | |
| Speech | Whisper Large v3 Turbo | 4.8 s | 723 ms | |
| Cleanup | Qwen3 4B | 11.3 s | 992 ms | kept every intended word |
| Cleanup | Llama 3.2 3B | 11.3 s | 865 ms | kept every intended word |
| Cleanup | Gemma 4 E2B | 11.3 s | 603 ms | dropped a leading "So" |
| Cleanup | Qwen2.5 1.5B | 11.3 s | 394 ms | dropped "also" |

## Personal dictionary

Open the menu, then **Dictionary > Edit…**. Each entry has:

- **Word or phrase**, spelled the way you want it: `Kowalczyk`, `Claude Code`, `iPhone`.
- **Heard as** (optional): what Ramble types instead, comma separated: `cloud code, clod code`.

Ramble uses the dictionary at three points:

1. **Speech.** Parakeet re-checks the audio for your words with a small extra model (about 130 MB, downloaded when you add your first word). Whisper receives the words as a prompt, which helps less.
2. **Cleanup.** The cleanup model is told to spell your words exactly as written.
3. **Final pass.** Every "heard as" variant, and any wrong capitalization of the word itself, is replaced before pasting.

In one test, Parakeet misspelled an uncommon surname. After adding it to the dictionary, it came out right, with no measurable slowdown.

The dictionary is stored in `~/Library/Application Support/Ramble/dictionary.json`.

### Compare models on your own audio

The app binary has a test mode that runs one audio file through the pipeline and prints the timings:

```bash
/Applications/Ramble.app/Contents/MacOS/Ramble --file clip.wav \
  --speech parakeetV2 --cleanup mlx-community/Llama-3.2-3B-Instruct-4bit
```

`--speech` is one of `parakeetV3`, `parakeetV2`, `whisperTurbo`, `whisperSmallEn`. `--cleanup` is a Hugging Face model id, `off`, or `server` with `--server-model qwen3:4b` (and `--server-url` if it is not Ollama on this Mac). Test mode uses your dictionary; `--dictionary some.json` uses another one instead. `--repeat 3` runs the clip three times; add `--pause 60` to idle a minute between runs, as when you dictate now and then.

To check how long your microphone takes to start, run `open -n /Applications/Ramble.app --args --mic-test` (it opens the microphone three times and keeps nothing). To see that, and how long each model took to download and load at launch:

```bash
log show --last 30m --predicate 'subsystem == "io.github.vishwakt.ramble"'
```

To list the models on your Mac, their size, and whether Ramble downloaded them, run `Ramble --storage`.

To redraw the README screenshots with sample content, run `Ramble --screenshots docs/images`.

To test formatting without speaking, put one sentence per line in a text file, written as it would be heard, and run:

```bash
/Applications/Ramble.app/Contents/MacOS/Ramble --lines sentences.txt
```

Each line is printed as heard and as written, with the cleanup time.

## How it works

```
fn held ─► microphone      (16 kHz) ─► speech model (Core ML, Neural Engine)
                                          │
                                          ▼
              paste with ⌘V ◄─ cleanup LLM (MLX, GPU), optional
```

Your clipboard is restored right after the paste.

## Privacy

- Audio is recorded only while you hold the key, and is kept in memory only.
- Transcription and cleanup run locally. Ramble connects to the internet for two things only: the one-time model download from Hugging Face, and a daily update check.
- The update check downloads one small file, `appcast.xml`, from this repository's latest GitHub release. Like any web request it carries your IP address and the app version (Ramble and Sparkle), and nothing else: no system profile, no identifier. GitHub counts these downloads like any other release file, which shows roughly how many copies are in use. Turn it off in Settings.
- If you point cleanup at an Ollama or LM Studio server on another computer, your transcripts are sent to that server. Settings warns you when the address is not this Mac.
- Ramble collects no analytics. Your stats are counts only (date, word count, recording length), stored in `~/Library/Application Support/Ramble/stats.json`. The words themselves are never saved.
- Time saved assumes a typing speed of 40 words per minute.

## Troubleshooting

- **The hotkey does nothing or text is not pasted.** Check that Ramble is on in System Settings > Privacy & Security > Accessibility. If you build from source without a certificate, remove Ramble from that list and add it again after each build, because ad-hoc signed builds look like a new app to macOS. Release downloads and builds signed with your own certificate keep the permission.
- **Status shows an error after choosing a custom model.** The model must be an MLX build of an instruct model, for example from [mlx-community](https://huggingface.co/mlx-community).

## Uninstall

Right-click the menu bar icon, choose **Settings…**, then **Uninstall Ramble…** at the bottom. This moves Ramble to the Trash and deletes its settings, dictionary, stats and the models it downloaded. Models that were already on your Mac before Ramble stay, because other apps may use them.

Dragging Ramble to the Trash leaves its models behind, because macOS gives apps no chance to clean up. If you already did that, [download Ramble](https://github.com/vishwakt/ramble/releases/latest/download/Ramble.zip) again, open it, and use **Uninstall Ramble…**: it still remembers which models it downloaded.

## Built with

[FluidAudio](https://github.com/FluidInference/FluidAudio) (Apache 2.0), [WhisperKit](https://github.com/argmaxinc/argmax-oss-swift) (MIT), [MLX Swift](https://github.com/ml-explore/mlx-swift) and [MLX Swift LM](https://github.com/ml-explore/mlx-swift-lm) (MIT), [swift-transformers](https://github.com/huggingface/swift-transformers) and [swift-huggingface](https://github.com/huggingface/swift-huggingface) (Apache 2.0), [Sparkle](https://sparkle-project.org) (MIT). Each model has its own license, listed above.

## License

[MIT](LICENSE)
