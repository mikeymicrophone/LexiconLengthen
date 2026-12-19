import Foundation

nonisolated struct SpeechTrack: Sendable {
    let data: Data
    var starts: [TimeInterval] = []
}

/// Kokoro produces 24 kHz audio and one duration per token, including both pads.
nonisolated final class KokoroAudio: Sendable {
    private static let sampleRate = 24_000
    private let offsets: [Int]
    let samples: [Int16]

    init(samples waveform: Data, durations: Data) throws {
        let invalid = KokoroSynthesizer.SynthesisError.invalidWaveform
        let (pcm, trim) = try waveform.withUnsafeBytes { bytes -> ([Int16], Int) in
            let frames = bytes.bindMemory(to: Float.self)
            guard let start = frames.firstIndex(where: { abs($0) > 0.004 }),
                  let end = frames.lastIndex(where: { abs($0) > 0.004 }) else { throw invalid }
            // Keep short margins around quiet consonants.
            let trim = max(0, start - 1_200)
            let spoken = frames[trim..<min(frames.count, end + 2_001)]
            let pcm = try spoken.map { sample -> Int16 in
                guard sample.isFinite else { throw invalid }
                return Int16(max(-1, min(1, sample)) * Float(Int16.max))
            }
            return (pcm, trim)
        }
        samples = pcm
        offsets = try durations.withUnsafeBytes { bytes in
            let timings = bytes.bindMemory(to: Float.self)
            let frameCount = waveform.count / MemoryLayout<Float>.size
            var cursor = 0
            var positions: [Int] = []
            for value in timings {
                guard value.isFinite, value >= 0, value <= Float(frameCount) else { throw invalid }
                // Match the model's rounding of each 25 ms unit. The end of
                // the left pad is the first unpadded token's start.
                cursor += max(1, Int(value.rounded(.toNearestOrEven))) * 600
                // In this model audible transitions precede the predicted
                // boundaries by about 60 ms, even before trimming silence.
                positions.append(min(pcm.count, max(0, cursor - trim - 1_500)))
            }
            guard cursor == frameCount, positions.count >= 3 else { throw invalid }
            return Array(positions.dropLast(2))
        }
    }

    func time(at token: Int) -> TimeInterval {
        token == 0 ? 0 : Double(offsets[token]) / Double(Self.sampleRate)
    }

    /// Keep the context of the other syllables, even when replaying just one.
    func syllables(starts: [Int], only index: Int?) throws -> SpeechTrack {
        let invalid = KokoroSynthesizer.SynthesisError.invalidWaveform
        guard starts.first == 0, index.map(starts.indices.contains) ?? true else { throw invalid }
        var cuts = [0]
        for start in starts.dropFirst() {
            let gap = start - KokoroPhonemes.syllableBreak.count
            guard gap >= 0, start < offsets.count else { throw invalid }
            let midpoint = (offsets[gap] + offsets[start]) / 2
            cuts.append(quietPoint(near: midpoint))
        }
        cuts.append(samples.count)

        var pcm: [Int16] = []
        var times: [TimeInterval] = []
        for i in starts.indices where index == nil || index == i {
            guard cuts[i + 1] > cuts[i] else { throw invalid }
            let part = samples[cuts[i]..<cuts[i + 1]]
            guard let first = part.firstIndex(where: { abs(Int($0)) > 131 }),
                  let last = part.lastIndex(where: { abs(Int($0)) > 131 }) else { throw invalid }
            if !pcm.isEmpty { pcm += repeatElement(0, count: 3_960) } // 220 ms at 0.75×
            let start = pcm.count
            times.append(Double(start) / Double(Self.sampleRate))
            pcm += part[max(part.startIndex, first - 1_200)..<min(part.endIndex, last + 2_001)]
            // Fade 5 ms at the cuts to avoid clicks.
            let fade = min(120, (pcm.count - start) / 2)
            for j in 0..<fade {
                let end = pcm.count - 1 - j
                pcm[start + j] = Int16(Int(pcm[start + j]) * j / fade)
                pcm[end] = Int16(Int(pcm[end]) * j / fade)
            }
        }
        return SpeechTrack(data: waveData(pcm), starts: times)
    }

    // Search a short window around the predicted gap. Weight rapid changes
    // as well as volume to avoid cutting through soft consonants like /f/.
    private func quietPoint(near midpoint: Int) -> Int {
        var best = midpoint
        var lowest = Double.infinity
        let lower = max(140, midpoint - 900)
        let upper = min(samples.count - 140, midpoint + 900)
        for center in stride(from: lower, through: upper, by: 12) {
            var energy = 0.0
            var previous = Double(samples[center - 140])
            for sample in samples[center - 140..<center + 140] {
                let value = Double(sample)
                let change = value - previous
                energy += value * value + 25 * change * change
                previous = value
            }
            if energy < lowest {
                lowest = energy
                best = center
            }
        }
        return best
    }

    func waveData() -> Data { waveData(samples) }

    private func waveData(_ pcm: [Int16]) -> Data {
        var wave = waveHeader(frameCount: pcm.count)
        pcm.withUnsafeBytes { wave.append(contentsOf: $0) }
        return wave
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
