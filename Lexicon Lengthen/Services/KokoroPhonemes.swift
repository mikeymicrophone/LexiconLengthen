/// Convert one US dictionary reading to the unpadded token IDs expected by Kokoro v1.
nonisolated enum KokoroPhonemes {
    // Misaki's US phones and onnx-community/Kokoro-82M-v1.0-ONNX tokenizer.json.
    // Each diphthong (A, I, O, W, Y) and affricate (ʤ, ʧ) occupies one token.
    private static let ids: [String: Int64] = [
        "eɪ": 24, "aɪ": 25, "oʊ": 31, "aʊ": 39, "ɔɪ": 41,
        "b": 44, "d": 46, "f": 48, "h": 50, "i": 51, "iː": 51, "j": 52,
        "k": 53, "l": 54, "m": 55, "n": 56, "p": 58, "s": 61, "t": 62,
        "u": 63, "uː": 63, "v": 64, "w": 65, "z": 68,
        "ɑ": 69, "ɑː": 69, "æ": 72, "ɔ": 76, "ɔː": 76, "ð": 81, "dʒ": 82,
        "ə": 83, "ɛ": 86, "g": 92, "ɡ": 92, "ɪ": 102, "ŋ": 112, "θ": 119,
        "r": 123, "ɹ": 123, "ʃ": 131, "tʃ": 133, "ʊ": 135, "ʌ": 138, "ʒ": 147
    ]

    static func tokens(for reading: PhoneticBreakdown) -> [Int64]? {
        sequence(for: reading)?.tokens
    }

    static let syllableBreak: [Int64] = [3, 16] // Comma and space

    static func sequence(
        for reading: PhoneticBreakdown, separateSyllables: Bool = false
    ) -> (tokens: [Int64], syllableStarts: [Int])? {
        var remaining = reading.ipa[...]
        var stress: Int64?
        var result: [Int64] = []
        var starts: [Int] = []
        var syllableLength = 0
        for sound in reading.sounds {
            if syllableLength == 0 {
                if separateSyllables && !starts.isEmpty { result += syllableBreak }
                starts.append(result.count)
                syllableLength = reading.syllables[starts.count - 1].soundCount
            }
            syllableLength -= 1
            // CMU marks a syllable's onset. Kokoro expects stress just before its vowel.
            while let mark = remaining.first, mark == "ˈ" || mark == "ˌ" || mark == "." {
                if mark != "." { stress = mark == "ˈ" ? 156 : 157 }
                remaining.removeFirst()
            }
            remaining = remaining.dropFirst(sound.ipa.count)
            if sound.kind == .vowel, let stress { result.append(stress) }

            switch sound.ipa {
            case "ɝː", "ɝ", "ɚ":
                // CMU uses ɝː in “bird” (ɜɹ) and unstressed ɝ in “river” (əɹ).
                result.append(sound.ipa == "ɝː" || (sound.ipa == "ɝ" && stress != nil) ? 87 : 83)
                result.append(123)
            default:
                guard let id = ids[sound.ipa] else { return nil }
                result.append(id)
            }
            if sound.kind == .vowel { stress = nil }
        }
        result.append(4) // A period gives isolated words a clean ending.
        return result.count <= 510 ? (result, starts) : nil
    }
}
