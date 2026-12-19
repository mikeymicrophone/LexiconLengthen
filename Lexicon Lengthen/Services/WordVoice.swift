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
        guard let pronunciation,
              let tokens = KokoroPhonemes.tokens(for: pronunciation),
              let modelURL = Bundle.main.url(forResource: "kokoro", withExtension: "onnx"),
              let voiceURL = Bundle.main.url(forResource: voice.rawValue, withExtension: "bin") else { return nil }

        return try synthesize(tokens: tokens, speed: 1, modelURL: modelURL, voiceURL: voiceURL)
    }
}
