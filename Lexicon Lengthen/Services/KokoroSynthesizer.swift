import Foundation
import SpeechRuntime

/// Serializes model loading and inference away from the main actor.
actor KokoroSynthesizer {
    static let shared = KokoroSynthesizer()
    private var session: SpeechSession?
    private let cache = NSCache<NSData, KokoroAudio>()

    init() {
        cache.totalCostLimit = 4 * 1024 * 1024
    }

    enum SynthesisError: Error {
        case invalidInput, invalidVoice, invalidWaveform
    }

    func render(_ tokens: [Int64], voice: WordVoice) throws -> KokoroAudio {
        try Task.checkCancellation()
        guard (1...510).contains(tokens.count), tokens.allSatisfy({ (1...177).contains($0) }),
              let modelURL = Bundle.main.url(forResource: "kokoro", withExtension: "onnx"),
              let voiceURL = Bundle.main.url(forResource: voice.rawValue, withExtension: "bin") else {
            throw SynthesisError.invalidInput
        }

        // A single model run supplies every syllable, even when tapped separately.
        var key = Data(voice.rawValue.utf8)
        key.append(0)
        key.append(contentsOf: tokens.map(UInt8.init))
        if let cached = cache.object(forKey: key as NSData) { return cached }

        // Kokoro uses one 256-float style vector per unpadded phoneme count.
        let styles = try Data(contentsOf: voiceURL, options: .mappedIfSafe)
        let stride = 256 * MemoryLayout<Float>.size
        guard styles.count == 510 * stride else { throw SynthesisError.invalidVoice }
        let offset = min(tokens.count, 509) * stride
        let style = styles.subdata(in: offset..<(offset + stride))

        let engine: SpeechSession
        if let session {
            engine = session
        } else {
            engine = try SpeechSession(modelURL: modelURL)
            session = engine
        }
        try Task.checkCancellation()
        let output = try engine.samples(tokens: tokens.withUnsafeBytes { Data($0) }, style: style, speed: 1)
        try Task.checkCancellation()
        let audio = try KokoroAudio(samples: output.waveform, durations: output.durations)
        cache.setObject(audio, forKey: key as NSData, cost: audio.samples.count * MemoryLayout<Int16>.size)
        return audio
    }
}
