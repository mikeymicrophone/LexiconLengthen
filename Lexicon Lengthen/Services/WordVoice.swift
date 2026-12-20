import Foundation

nonisolated enum WordVoice: String, CaseIterable, Identifiable {
    case heart = "af_heart"
    case michael = "am_michael"
    case system

    var id: String { rawValue }

    var name: String {
        switch self {
        case .heart: "Heart (AI)"
        case .michael: "Michael (AI)"
        case .system: "System voice"
        }
    }

    // An isolated token can make Kokoro add a vowel or say a whole word.
    // These short clips were cut from the same voices speaking in context.
    @concurrent func phoneme(_ sound: PhoneticBreakdown.Sound) async throws -> SpeechTrack? {
        guard self != .system,
              let url = Bundle.main.url(forResource: "\(rawValue)-\(sound.dictionarySymbol)", withExtension: "wav")
        else { return nil }
        return try SpeechTrack(data: Data(contentsOf: url))
    }
}

extension KokoroSynthesizer {
    /// Keep explicit readings intact, especially for words like “read”.
    func pronunciation(
        _ text: String, voice: WordVoice, ipa: String? = nil, reading: PhoneticBreakdown? = nil
    ) async throws -> Data? {
        guard voice != .system else { return nil }
        let pronunciation: PhoneticBreakdown?
        if let reading {
            pronunciation = reading
        } else if let ipa, !ipa.isEmpty {
            pronunciation = PhoneticBreakdown(word: text, ipa: ipa)
        } else {
            pronunciation = await PhoneticService.shared.lookup(text).first
        }
        try Task.checkCancellation()
        guard let pronunciation, let tokens = KokoroPhonemes.tokens(for: pronunciation) else { return nil }
        return try render(tokens, voice: voice).waveData()
    }

    func syllables(_ reading: PhoneticBreakdown, voice: WordVoice, only index: Int? = nil) throws -> SpeechTrack? {
        guard voice != .system, let phrase = KokoroPhonemes.sequence(for: reading, separateSyllables: true) else {
            return nil
        }
        return try render(phrase.tokens, voice: voice).syllables(starts: phrase.syllableStarts, only: index)
    }

    func sentence(_ text: String, voice: WordVoice) async throws -> SpeechTrack? {
        guard voice != .system, let phrase = await KokoroSentence.make(text) else { return nil }
        let audio = try render(phrase.tokens, voice: voice)
        return SpeechTrack(data: audio.waveData(), starts: phrase.wordStarts.map { audio.time(at: $0) })
    }
}
