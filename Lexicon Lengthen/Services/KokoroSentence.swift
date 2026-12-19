import Foundation

/// One connected utterance. Offsets refer to the unpadded tokens and follow
/// the same whitespace boundaries as the saved sentence's word highlights.
nonisolated struct KokoroSentence: Sendable {
    let tokens: [Int64]
    let wordStarts: [Int]

    private static let punctuation: [Character: Int64] = [
        ";": 1, ":": 2, ",": 3, ".": 4, "!": 5, "?": 6, "—": 9, "…": 10
    ]
    private static let wrappers = CharacterSet(charactersIn: "\"“”'‘’()[]")
    private static let weakForms = ["an": "ən", "of": "əv", "for": "fɝ", "is": "ɪz", "with": "wɪð"]

    static func make(_ text: String) async -> Self? {
        let words = text.split(whereSeparator: \.isWhitespace)
        // At minimum each word needs one phone and a space or a final stop.
        guard !words.isEmpty, words.count <= 255 else { return nil }

        // Choose the pronunciation of “the” by the next sound, as in “the hour” and “the unicorn”.
        var parts: [[Int64]] = []
        var nextStartsWithVowel = false
        for (index, raw) in words.enumerated().reversed() {
            guard !Task.isCancelled else { return nil }
            let part = raw.trimmingCharacters(in: wrappers)
            let mark = part.last.flatMap { punctuation[$0] }
            let word = part.dropLast(mark == nil ? 0 : 1).trimmingCharacters(in: wrappers).lowercased()
            let readings = await PhoneticService.shared.lookup(word)
            var preferred: String?
            if word == "winds", index > 0,
               ["road", "path", "trail", "river", "stream", "it", "she", "he"].contains(words[index - 1].lowercased()) {
                // “The river winds” uses the verb, unlike “the winds blow”.
                preferred = "ˈwaɪndz"
            } else if !parts.isEmpty && mark == nil {
                switch word {
                case "the" where nextStartsWithVowel: preferred = "ði"
                case "to" where !nextStartsWithVowel: preferred = "tə"
                default: preferred = weakForms[word]
                }
            }
            guard let reading = readings.first(where: { $0.ipa == preferred }) ?? readings.first,
                  var phones = KokoroPhonemes.tokens(for: reading) else { return nil }
            nextStartsWithVowel = reading.sounds.first?.kind == .vowel
            phones.removeLast() // Replace the isolated word's period with the actual punctuation.
            if let mark { phones.append(mark) }
            else if parts.isEmpty { phones.append(4) }
            parts.append(phones)
        }

        var tokens: [Int64] = []
        var starts: [Int] = []
        for part in parts.reversed() {
            if !tokens.isEmpty { tokens.append(16) } // Kokoro space
            starts.append(tokens.count)
            tokens += part
            guard tokens.count <= 510 else { return nil }
        }
        return Self(tokens: tokens, wordStarts: starts)
    }
}
