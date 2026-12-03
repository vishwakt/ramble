# Ramble

Private dictation for your Mac. Hold **Right Option**, ramble, let go: clean text appears in whatever app you are typing in.

Everything runs on your Mac. Your voice and your text never leave it. No account, no subscription, no telemetry.

## What it does

- **Hold-to-talk in any app.** Hold Right ⌥ Option, speak, release. The text is pasted where your cursor is.
- **Hands-free for longer thoughts.** Double-tap Right ⌥ to keep listening without holding the key. Tap it once more to finish.
- **Your choice of key.** Right ⌥ Option, fn (🌐 Globe), Right ⌘ Command, or Right ⌃ Control on external keyboards (MacBooks don't have one).
- **See that it is listening.** A small pill at the bottom of the screen shows your voice level while Ramble listens, and its progress while it transcribes.
- **Personal dictionary.** Add names and jargon so Ramble spells them your way. With Parakeet, Ramble re-checks the audio for your words (CTC vocabulary boosting), so a name it used to mishear comes out right. You can also list what it types instead ("cloud code" for "Claude Code").
- **Your stats.** Words dictated today and this week, time saved compared with typing, and your speaking pace.
- **Pick your speech model.** NVIDIA Parakeet (v3 multilingual or v2 English) or OpenAI Whisper (Large v3 Turbo or Small), running on the Neural Engine.
- **Pick your cleanup model, or none.** An open-weight LLM removes "um"s, false starts and self-corrections ("at 3, no wait, at 4" becomes "at 4"), fixes punctuation, and turns "question mark" into `?`. Choose Qwen3, Llama 3.2, Gemma 4, Qwen2.5, any MLX model from Hugging Face, or turn cleanup off.
- **Numbers the way you type them.** "Ninety-nine dollars" becomes $99, "three thirty pm" becomes 3:30 PM, "twenty five percent" becomes 25%, and "read slash write" becomes read/write. Amounts are converted even with cleanup off; slashes and spoken commands like "new paragraph" need cleanup.
- **Starts with your Mac.** Ramble opens when you log in. Turn this off in Settings.
- **Fast.** About 1 second from releasing the key to pasted text on an M-series Mac with the default models.

## Requirements

- A Mac with Apple Silicon (M1 or later), macOS 14 or later
- 1 to 4 GB of disk for the models you choose (downloaded on first use)

## Install

### Download

1. Download `Ramble.zip` from [Releases](../../releases), unzip it, and move `Ramble.app` to Applications.
2. Open it. Ramble is not notarized yet, so macOS will block the first launch: go to **System Settings > Privacy & Security** and click **Open Anyway**.

### Build from source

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

## First run

1. A waveform icon appears in the menu bar. Click it for your stats and last dictation. Right-click it (or click the gear) for **Settings**, where you choose the hotkey and models.
2. Allow **Microphone** access when asked.
3. Allow **Accessibility** access (System Settings > Privacy & Security > Accessibility > Ramble). Ramble needs it to see the hotkey in other apps and to paste for you.
4. Wait for the status to say **Ready** (the first launch downloads the models), then hold Right Option and talk.

| Gesture | What happens |
|---|---|
| Hold Right ⌥, talk, release | Records while held, then pastes |
| Double-tap Right ⌥ | Starts hands-free recording |
| Tap Right ⌥ (while hands-free) | Stops, then pastes |
| A single quick tap | Ignored |

To use a different key, pick it under **Hotkey** in Settings. If you choose **fn**, also set System Settings > Keyboard > "Press 🌐 key to" to **Do Nothing**, so macOS does not open the emoji picker or switch input sources, and make sure no other dictation app is using fn.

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
| Qwen3 4B Instruct (default) | Apache 2.0 | ~2.1 GB |
| Llama 3.2 3B Instruct | Llama 3.2 Community | ~1.7 GB |
| Gemma 4 E2B | Gemma | ~3.3 GB |
| Qwen2.5 1.5B Instruct | Apache 2.0 | ~0.8 GB |
| Custom | any `mlx-community` instruct model | |
| Ollama or LM Studio | any model you already run there | none, uses your server |

Models download the first time you choose them. Settings shows each model's download size before you pick it, and a progress bar while it downloads. They are stored in `~/.cache/huggingface` (cleanup), `~/Library/Application Support/FluidAudio` (Parakeet) and `~/Library/Application Support/Ramble/whisperkit` (Whisper).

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

`--speech` is one of `parakeetV3`, `parakeetV2`, `whisperTurbo`, `whisperSmallEn`. `--cleanup` is a Hugging Face model id, `off`, or `server` with `--server-model qwen3:4b` (and `--server-url` if it is not Ollama on this Mac). Test mode uses your dictionary; `--dictionary some.json` uses another one instead.

To test formatting without speaking, put one sentence per line in a text file, written as it would be heard, and run:

```bash
/Applications/Ramble.app/Contents/MacOS/Ramble --lines sentences.txt
```

Each line is printed as heard and as written, with the cleanup time.

## How it works

```
Right ⌥ held ─► microphone (16 kHz) ─► speech model (Core ML, Neural Engine)
                                          │
                                          ▼
              paste with ⌘V ◄─ cleanup LLM (MLX, GPU), optional
```

Your clipboard is restored right after the paste.

## Privacy

- Audio is recorded only while you hold the key, and is kept in memory only.
- Transcription and cleanup run locally. The only network traffic is the one-time model download from Hugging Face.
- If you point cleanup at an Ollama or LM Studio server on another computer, your transcripts are sent to that server. Settings warns you when the address is not this Mac.
- Ramble collects no analytics. Your stats are counts only (date, word count, recording length), stored in `~/Library/Application Support/Ramble/stats.json`. The words themselves are never saved.
- Time saved assumes a typing speed of 40 words per minute.

## Troubleshooting

- **The hotkey does nothing or text is not pasted.** Check that Ramble is on in System Settings > Privacy & Security > Accessibility. After installing a new version, remove Ramble from that list and add it again, because ad-hoc signed builds look like a new app to macOS. Building with your own certificate avoids this.
- **Status shows an error after choosing a custom model.** The model must be an MLX build of an instruct model, for example from [mlx-community](https://huggingface.co/mlx-community).

## Built with

[FluidAudio](https://github.com/FluidInference/FluidAudio) (Apache 2.0), [WhisperKit](https://github.com/argmaxinc/argmax-oss-swift) (MIT), [MLX Swift](https://github.com/ml-explore/mlx-swift) and [MLX Swift LM](https://github.com/ml-explore/mlx-swift-lm) (MIT), [swift-transformers](https://github.com/huggingface/swift-transformers) and [swift-huggingface](https://github.com/huggingface/swift-huggingface) (Apache 2.0). Each model has its own license, listed above.

## License

[MIT](LICENSE)
