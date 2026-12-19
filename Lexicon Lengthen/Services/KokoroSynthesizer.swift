import Foundation
import SpeechRuntime

/// Serializes model loading and inference away from the main actor.
actor KokoroSynthesizer {
    static let shared = KokoroSynthesizer()
    private var loaded: (modelURL: URL, session: SpeechSession)?

    enum SynthesisError: Error {
        case invalidInput, invalidVoice, invalidWaveform
    }

    func synthesize(tokens: [Int64], speed: Float, modelURL: URL, voiceURL: URL) throws -> Data {
        try Task.checkCancellation()
        guard (1...510).contains(tokens.count), tokens.allSatisfy({ (1...177).contains($0) }),
              (0.5...2).contains(speed), modelURL.isFileURL, voiceURL.isFileURL else {
            throw SynthesisError.invalidInput
        }
        // Kokoro uses one 256-float style vector per unpadded phoneme count.
        let voice = try Data(contentsOf: voiceURL, options: .mappedIfSafe)
        let stride = 256 * MemoryLayout<Float>.size
        guard voice.count == 510 * stride else { throw SynthesisError.invalidVoice }
        let offset = min(tokens.count, 509) * stride
        let style = voice.subdata(in: offset..<(offset + stride))

        let session: SpeechSession
        if let loaded, loaded.modelURL == modelURL {
            session = loaded.session
        } else {
            session = try SpeechSession(modelURL: modelURL)
            loaded = (modelURL, session)
        }
        try Task.checkCancellation()
        let samples = try session.samples(tokens: tokens.withUnsafeBytes { Data($0) }, style: style, speed: speed)
        try Task.checkCancellation()
        return try waveData(samples)
    }

    /// Wrap Kokoro’s 24 kHz mono audio as 16-bit PCM for AVAudioPlayer.
    private func waveData(_ samples: Data) throws -> Data {
        try samples.withUnsafeBytes { bytes in
            let frames = bytes.bindMemory(to: Float.self)
            // Kokoro pads isolated words with nearly a second of silence. Leave
            // short margins around the audible part so quiet consonants survive.
            guard let start = frames.firstIndex(where: { abs($0) > 0.004 }),
                  let end = frames.lastIndex(where: { abs($0) > 0.004 }) else {
                throw SynthesisError.invalidWaveform
            }
            let spoken = frames[max(0, start - 1_200)..<min(frames.count, end + 2_001)]
            var wave = waveHeader(frameCount: spoken.count)
            wave.count += spoken.count * MemoryLayout<Int16>.size
            try wave.withUnsafeMutableBytes { output in
                for (index, sample) in spoken.enumerated() {
                    guard sample.isFinite else { throw SynthesisError.invalidWaveform }
                    let value = Int16(max(-1, min(1, sample)) * Float(Int16.max))
                    output.storeBytes(of: value.littleEndian, toByteOffset: 44 + 2 * index, as: Int16.self)
                }
            }
            return wave
        }
    }

    private func waveHeader(frameCount: Int) -> Data {
        let byteCount = UInt32(frameCount * MemoryLayout<Int16>.size)
        var wave = Data(capacity: 44 + Int(byteCount))
        func append<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { wave.append(contentsOf: $0) }
        }
        wave.append(contentsOf: "RIFF".utf8)
        append(36 + byteCount)
        wave.append(contentsOf: "WAVEfmt ".utf8)
        append(UInt32(16))
        append(UInt16(1)) // PCM
        append(UInt16(1)) // mono
        append(UInt32(24_000))
        append(UInt32(48_000))
        append(UInt16(2))
        append(UInt16(16))
        wave.append(contentsOf: "data".utf8)
        append(byteCount)
        return wave
    }
}
