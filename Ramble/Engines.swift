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
}

actor ParakeetTranscriber: Transcriber {
    private let asr: AsrManager

    init(version: AsrModelVersion) async throws {
        let models = try await AsrModels.downloadAndLoad(version: version)
        asr = AsrManager(config: .default)
        try await asr.loadModels(models)
    }

    func transcribe(_ samples: [Float]) async throws -> String {
        var state = TdtDecoderState.make(decoderLayers: await asr.decoderLayerCount)
        return try await asr.transcribe(samples, decoderState: &state).text
    }
}

actor WhisperTranscriber: Transcriber {
    private let pipe: WhisperKit

    init(model: String) async throws {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Ramble/whisperkit")
        pipe = try await WhisperKit(WhisperKitConfig(model: model, downloadBase: base, verbose: false))
    }

    func transcribe(_ samples: [Float]) async throws -> String {
        let results = try await pipe.transcribe(audioArray: samples)
        return results.map(\.text).joined(separator: " ")
    }
}

func makeTranscriber(_ model: SpeechModel) async throws -> Transcriber {
    switch model {
    case .parakeetV3: try await ParakeetTranscriber(version: .v3)
    case .parakeetV2: try await ParakeetTranscriber(version: .v2)
    case .whisperTurbo, .whisperSmallEn: try await WhisperTranscriber(model: model.whisperKitName!)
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

    func clean(_ text: String) async throws -> String {
        // A fresh session per dictation so earlier dictations never leak into the next one.
        let session = ChatSession(
            container,
            instructions: Prompt.cleanup,
            generateParameters: GenerateParameters(
                maxTokens: text.split(separator: " ").count * 3 + 50, temperature: 0),
            additionalContext: ["enable_thinking": false]  // Qwen3 hybrid models: answer directly
        )
        let out = try await session.respond(to: "<transcript>\n\(text)\n</transcript>")
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
