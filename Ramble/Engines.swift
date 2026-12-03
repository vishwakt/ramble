import FluidAudio
import Foundation
import HuggingFace
import MLXHuggingFace
import MLXLLM
import MLXLMCommon
import Tokenizers
import WhisperKit

/// Turns 16 kHz mono Float samples into text.
protocol Transcriber: Sendable {
    func transcribe(_ samples: [Float]) async throws -> String
    /// Biases recognition toward the user's dictionary words.
    func setVocabulary(_ entries: [DictionaryEntry]) async throws
}

actor ParakeetTranscriber: Transcriber {
    private let asr: AsrManager
    private var ctcModels: CtcModels?
    private var boosting: VocabularyBoostingSession?

    init(version: AsrModelVersion) async throws {
        let models = try await AsrModels.downloadAndLoad(version: version)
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
        if ctcModels == nil { ctcModels = try await CtcModels.downloadAndLoad(variant: .ctc110m) }  // ~130 MB, once
        boosting = try await VocabularyBoostingSession(vocabulary: CustomVocabularyContext(terms: terms), ctcModels: ctcModels!)
    }
}

actor WhisperTranscriber: Transcriber {
    private let pipe: WhisperKit
    private var options: DecodingOptions?

    init(model: String) async throws {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Ramble/whisperkit")
        pipe = try await WhisperKit(WhisperKitConfig(model: model, downloadBase: base, verbose: false))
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

func makeTranscriber(_ model: SpeechModel) async throws -> Transcriber {
    switch model {
    case .parakeetV3: try await ParakeetTranscriber(version: .v3)
    case .parakeetV2: try await ParakeetTranscriber(version: .v2)
    case .whisperTurbo, .whisperSmallEn: try await WhisperTranscriber(model: model.whisperKitName!)
    }
}

/// Inverse text normalization (NVIDIA NeMo rules, bundled with FluidAudio): spoken numbers, amounts,
/// dates and times become their written form. Small everyday counts ("two kids") stay as words.
enum SpokenForm {
    static func toWritten(_ text: String) -> String {
        TextTidy.apply(TextNormalizer.shared.normalizeSentence(text, smallNumbersAsWords: true))
    }
}

/// Rewrites a raw transcript with a local LLM.
final class Cleaner: Sendable {
    let modelID: String
    private let container: ModelContainer

    init(modelID: String) async throws {
        self.modelID = modelID
        container = try await #huggingFaceLoadModelContainer(configuration: ModelConfiguration(id: modelID))
        _ = try await clean("um hello there")  // compile GPU kernels now, not on the first dictation
    }

    func clean(_ text: String, hint: String? = nil) async throws -> String {
        // A fresh session per dictation so earlier dictations never leak into the next one.
        let session = ChatSession(
            container,
            instructions: [Prompt.cleanup, hint].compactMap { $0 }.joined(separator: "\n\n"),
            generateParameters: GenerateParameters(
                maxTokens: text.split(separator: " ").count * 3 + 50, temperature: 0),
            additionalContext: ["enable_thinking": false]  // Qwen3 hybrid models: answer directly
        )
        let out = try await session.respond(to: "<transcript>\n\(text)\n</transcript>")
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
