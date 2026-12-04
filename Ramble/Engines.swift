import FluidAudio
import Foundation
import HuggingFace
import MLXHuggingFace
import MLXLLM
import MLXLMCommon
import Tokenizers
import WhisperKit

/// Turns 16 kHz mono Float samples into text.
/// Download progress, 0 to 1. Called off the main thread.
typealias DownloadProgress = @Sendable (Double) -> Void

protocol Transcriber: Sendable {
    func transcribe(_ samples: [Float]) async throws -> String
    /// Biases recognition toward the user's dictionary words.
    func setVocabulary(_ entries: [DictionaryEntry]) async throws
}

actor ParakeetTranscriber: Transcriber {
    private let asr: AsrManager
    private var ctcModels: CtcModels?
    private var boosting: VocabularyBoostingSession?

    init(version: AsrModelVersion, progress: DownloadProgress?) async throws {
        // FluidAudio counts downloading as the first half of its progress and compiling as the second.
        let models = try await AsrModels.downloadAndLoad(version: version, progressHandler: { p in
            switch p.phase {
            case .downloading: progress?(min(1, p.fractionCompleted * 2))
            case .compiling: progress?(1)
            case .listing: break
            }
        })
        asr = AsrManager(config: .default)
        try await asr.loadModels(models)
    }

    func transcribe(_ samples: [Float]) async throws -> String {
        var state = TdtDecoderState.make(decoderLayers: await asr.decoderLayerCount)
        let result = try await asr.transcribe(samples, decoderState: &state)
        guard let boosting else { return result.text }
        // Re-checks the audio for dictionary words and swaps in any that were misheard.
        let rescored = await boosting.rescore(text: result.text, tokenTimings: result.tokenTimings ?? [], audioSamples: samples)
        return rescored?.text ?? result.text
    }

    func setVocabulary(_ entries: [DictionaryEntry]) async throws {
        let terms = entries.filter(\.isValid).map {
            CustomVocabularyTerm(text: $0.term, aliases: $0.heardAs.isEmpty ? nil : $0.heardAs)
        }
        guard !terms.isEmpty else { boosting = nil; return }
        if ctcModels == nil {
            let downloading = !CtcModels.modelsExist(at: CtcModels.defaultCacheDirectory(for: .ctc110m))
            ctcModels = try await CtcModels.downloadAndLoad(variant: .ctc110m)  // ~100 MB, once
            if downloading { ModelStorage.recordDownload(ModelStorage.vocabularyHelperID) }
        }
        boosting = try await VocabularyBoostingSession(vocabulary: CustomVocabularyContext(terms: terms), ctcModels: ctcModels!)
    }
}

actor WhisperTranscriber: Transcriber {
    private let pipe: WhisperKit
    private var options: DecodingOptions?

    static let downloadBase = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Ramble/whisperkit")

    static func localFolder(_ model: String) -> URL {
        downloadBase.appendingPathComponent("models/argmaxinc/whisperkit-coreml/\(model)")
    }

    init(model: String, progress: DownloadProgress?) async throws {
        var folder = Self.localFolder(model)
        if !FileManager.default.fileExists(atPath: folder.path) {
            folder = try await WhisperKit.download(variant: model, downloadBase: Self.downloadBase,
                                                   progressCallback: { progress?($0.fractionCompleted) })
        }
        pipe = try await WhisperKit(WhisperKitConfig(model: model, downloadBase: Self.downloadBase,
                                                     modelFolder: folder.path, verbose: false, download: false))
    }

    func transcribe(_ samples: [Float]) async throws -> String {
        let results = try await pipe.transcribe(audioArray: samples, decodeOptions: options)
        return results.map(\.text).joined(separator: " ")
    }

    /// Whisper takes the dictionary as a prompt: text it treats as having come just before the audio.
    func setVocabulary(_ entries: [DictionaryEntry]) async throws {
        let terms = entries.filter(\.isValid).map(\.term)
        guard !terms.isEmpty, let tokenizer = pipe.tokenizer else { options = nil; return }
        var options = DecodingOptions()
        options.promptTokens = tokenizer.encode(text: " " + terms.joined(separator: ", ") + ".")
            .filter { $0 < tokenizer.specialTokens.specialTokenBegin }
        self.options = options
    }
}

func makeTranscriber(_ model: SpeechModel, progress: DownloadProgress? = nil) async throws -> Transcriber {
    let downloading = !model.isDownloaded
    let transcriber: Transcriber = switch model {
    case .parakeetV3: try await ParakeetTranscriber(version: .v3, progress: progress)
    case .parakeetV2: try await ParakeetTranscriber(version: .v2, progress: progress)
    case .whisperTurbo, .whisperSmallEn: try await WhisperTranscriber(model: model.whisperKitName!, progress: progress)
    }
    if downloading { ModelStorage.recordDownload(model.rawValue) }
    return transcriber
}

extension SpeechModel {
    /// Whether the model is already on disk, so choosing it starts without a download.
    var isDownloaded: Bool {
        switch self {
        case .parakeetV3: AsrModels.modelsExist(at: AsrModels.defaultCacheDirectory(for: .v3), version: .v3)
        case .parakeetV2: AsrModels.modelsExist(at: AsrModels.defaultCacheDirectory(for: .v2), version: .v2)
        case .whisperTurbo, .whisperSmallEn:
            FileManager.default.fileExists(atPath: WhisperTranscriber.localFolder(whisperKitName!).path)
        }
    }
}

/// Inverse text normalization (NVIDIA NeMo rules, bundled with FluidAudio): spoken numbers, amounts,
/// dates and times become their written form. Small everyday counts ("two kids") stay as words.
enum SpokenForm {
    static func toWritten(_ text: String) -> String {
        TextTidy.apply(TextNormalizer.shared.normalizeSentence(text, smallNumbersAsWords: true))
    }
}

/// Rewrites a raw transcript: punctuation, fillers, formatting.
protocol Cleaner: Sendable {
    func clean(_ text: String, hint: String?) async throws -> String
    /// Runs a tiny job so the next clean starts fast after the Mac idled.
    func warmUp() async
}

extension Cleaner {
    func warmUp() async {}
    func clean(_ text: String) async throws -> String { try await clean(text, hint: nil) }

    static func instructions(hint: String?) -> String {
        [Prompt.cleanup, hint].compactMap { $0 }.joined(separator: "\n\n")
    }

    static func maxTokens(for text: String) -> Int { text.split(separator: " ").count * 3 + 50 }
}

/// Runs an open-weight LLM on this Mac with MLX.
final class MLXCleaner: Cleaner {
    let modelID: String
    /// Has read the cleanup instructions once. Each dictation starts from a copy of it, so the
    /// model does not re-read the long instructions every time (most of the wait on slower Macs).
    private let primed: ChatSession

    init(modelID: String, progress: DownloadProgress? = nil) async throws {
        self.modelID = modelID
        let downloading = !HuggingFaceCache.hasModel(modelID)
        let container = try await #huggingFaceLoadModelContainer(
            configuration: ModelConfiguration(id: modelID),
            progress: LoadProgressHandlers(download: { progress?($0.fractionCompleted) }))
        if downloading { ModelStorage.recordDownload(modelID) }
        primed = ChatSession(
            container,
            instructions: Self.instructions(hint: nil),
            generateParameters: GenerateParameters(maxTokens: 50, temperature: 0),
            additionalContext: ["enable_thinking": false]  // Qwen3 hybrid models: answer directly
        )
        // Fills the cache with the instructions and compiles GPU kernels now, not on the first dictation.
        _ = try await primed.respond(to: "<transcript>\num hello there\n</transcript>")
    }

    func warmUp() async {
        let session = await primed.fork(history: [])
        session.generateParameters = GenerateParameters(maxTokens: 1, temperature: 0)
        _ = try? await session.respond(to: "<transcript>\nhi\n</transcript>")
    }

    func clean(_ text: String, hint: String? = nil) async throws -> String {
        // A new session per dictation, with no history, so earlier dictations never leak into the next one.
        // It reuses the cached instructions up to where this prompt differs (the dictionary hint, if any).
        let session = await primed.fork(history: [])
        session.instructions = Self.instructions(hint: hint)
        session.generateParameters = GenerateParameters(maxTokens: Self.maxTokens(for: text), temperature: 0)
        let out = try await session.respond(to: "<transcript>\n\(text)\n</transcript>")
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Uses a model the user already runs in Ollama, LM Studio or any server with an
/// OpenAI-compatible chat API. Text goes wherever the URL points, so Settings warns when it is not this Mac.
final class ServerCleaner: Cleaner {
    let baseURL: URL
    let model: String

    init(baseURL: URL, model: String) async throws {
        self.baseURL = baseURL
        self.model = model
        _ = try await clean("um hello there")  // checks the connection and has the server load the model
    }

    func clean(_ text: String, hint: String?) async throws -> String {
        let body: [String: Any] = [
            "model": model, "temperature": 0, "stream": false, "max_tokens": Self.maxTokens(for: text),
            "messages": [
                ["role": "system", "content": Self.instructions(hint: hint)],
                ["role": "user", "content": "<transcript>\n\(text)\n</transcript>"],
            ],
        ]
        var request = URLRequest(url: baseURL.appendingPathComponent("chat/completions"), timeoutInterval: 120)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let json = try await Self.send(request)
        guard let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String
        else { throw ServerError("The server's reply had no text.") }
        // Reasoning models may think out loud first; keep only the answer.
        return content.replacingOccurrences(of: #"<think>[\s\S]*?</think>"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Model names the server offers, for the Settings picker.
    static func models(at baseURL: URL) async throws -> [String] {
        let json = try await send(URLRequest(url: baseURL.appendingPathComponent("models"), timeoutInterval: 5))
        return ((json["data"] as? [[String: Any]]) ?? []).compactMap { $0["id"] as? String }.sorted()
    }

    private static func send(_ request: URLRequest) async throws -> [String: Any] {
        let data: Data, response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw ServerError("Can't reach \(request.url?.host() ?? "the server"). Is Ollama or LM Studio running?")
        }
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            let detail = ((json["error"] as? [String: Any])?["message"] as? String) ?? (json["error"] as? String)
            throw ServerError(detail ?? "The server returned an error.")
        }
        return json
    }

    /// True when the URL points at this Mac, so dictated text never leaves it.
    static func isLocal(_ url: URL?) -> Bool {
        ["localhost", "127.0.0.1", "::1"].contains(url?.host() ?? "")
    }
}

struct ServerError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}
