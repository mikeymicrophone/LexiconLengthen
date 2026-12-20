import Foundation

/// Wordinary's CMU dictionary uses one tab-separated line per headword.
/// Keep the file mapped and decode just the matching row off the main actor.
actor PhoneticService {
    static let shared = PhoneticService()

    private lazy var dictionary = Bundle.main.url(forResource: "cmudict-ipa", withExtension: "txt")
        .flatMap { try? Data(contentsOf: $0, options: .mappedIfSafe) }

    func lookup(_ spelling: String) -> [PhoneticBreakdown] {
        let word = spelling.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "’", with: "'")
        guard !word.isEmpty, !word.contains(where: \.isWhitespace), let dictionary else { return [] }

        let key = word.uppercased() + "\t"
        let start: Int
        if dictionary.starts(with: key.utf8) {
            start = key.utf8.count
        } else if let match = dictionary.range(of: Data(("\n" + key).utf8)) {
            start = match.upperBound
        } else {
            return []
        }

        let row = dictionary[start...].prefix { $0 != 10 }
        return String(decoding: row, as: UTF8.self).split(separator: ",").compactMap {
            PhoneticBreakdown(word: word, ipa: String($0))
        }
    }
}

/// CMU marks stress but leaves most syllable boundaries implicit.
nonisolated struct PhoneticBreakdown: Hashable, Sendable {
    struct Sound: Hashable {
        enum Kind: String {
            case vowel = "Vowel"
            case voiced = "Voiced consonant"
            case unvoiced = "Unvoiced consonant"
        }

        let ipa: String
        let kind: Kind
        var letters: String?

        // Saved IPA can spell the same US sound differently from the dictionary.
        var dictionarySymbol: String {
            switch ipa {
            case "ɑ": "ɑː"
            case "ɔː": "ɔ"
            case "u": "uː"
            case "ɚ": "ɝ"
            case "ɡ": "g"
            case "ɹ": "r"
            default: ipa
            }
        }

        var example: String? { Self.examples[dictionarySymbol] }

        static let examples = [
            "ɑː": "car", "æ": "cat", "ʌ": "sun", "ɔ": "saw", "ɛ": "bed", "ɪ": "sit",
            "i": "happy", "iː": "tree", "ʊ": "book", "uː": "blue", "ə": "about", "ɝ": "butter",
            "ɝː": "bird", "eɪ": "rain", "oʊ": "boat", "aɪ": "kite", "aʊ": "cow", "ɔɪ": "toy",
            "b": "bee", "d": "dog", "g": "go", "v": "van", "z": "zoo", "ʒ": "treasure",
            "ð": "this", "dʒ": "jump", "m": "moon", "n": "no", "ŋ": "sing", "l": "leaf",
            "r": "red", "w": "wind", "j": "yes", "p": "pig", "t": "top", "k": "key", "f": "fish",
            "s": "sea", "ʃ": "ship", "θ": "think", "tʃ": "chair", "h": "hat"
        ]
    }

    struct Syllable: Hashable {
        let ipa: String
        let soundCount: Int
        let letters: String?
        let isStressed: Bool
    }

    let ipa: String
    let sounds: [Sound]
    let syllables: [Syllable]

    // Apple's US voices can read an internal stress mark as a word break.
    // Keep the dictionary IPA for display and specify syllables for playback.
    var speechIPA: String {
        syllables.map { ($0.isStressed ? "ˈ" : "") + $0.ipa }.joined(separator: ".")
    }

    private static let vowels: Set<String> = [
        "ɑ", "ɑː", "æ", "ʌ", "ɔ", "ɔː", "ɛ", "ɪ", "i", "iː", "ʊ", "u", "uː", "ə",
        "ɝ", "ɝː", "ɚ", "eɪ", "oʊ", "aɪ", "aʊ", "ɔɪ", "ɒ", "ɜː", "əʊ"
    ]
    private static let voiced: Set<String> = ["b", "d", "g", "ɡ", "v", "z", "ʒ", "ð", "dʒ", "m", "n", "ŋ", "l", "r", "ɹ", "w", "j"]
    private static let unvoiced: Set<String> = ["p", "t", "k", "f", "s", "ʃ", "θ", "tʃ", "h"]

    init?(word: String, ipa raw: String) {
        let ipa = raw.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "/[]")))
        var input = ipa[...]
        var sounds: [Sound] = []
        var marks: [Int: Character] = [:]

        // Consume diphthongs, affricates and length marks as single sounds.
        while let first = input.first {
            if first == "ˈ" || first == "ˌ" || first == "." {
                marks[sounds.count] = first
                input = input.dropFirst()
                continue
            }
            let pair = String(input.prefix(2))
            let symbol = Self.vowels.contains(pair) || pair == "tʃ" || pair == "dʒ" ? pair : String(first)
            let kind: Sound.Kind
            if Self.vowels.contains(symbol) {
                kind = .vowel
            } else if Self.voiced.contains(symbol) {
                kind = .voiced
            } else if Self.unvoiced.contains(symbol) {
                kind = .unvoiced
            } else {
                return nil
            }
            sounds.append(Sound(ipa: symbol, kind: kind))
            input = input.dropFirst(symbol.count)
        }

        let nuclei = sounds.indices.filter { sounds[$0].kind == .vowel }
        guard !nuclei.isEmpty else { return nil }
        let spelling = word.lowercased()
        let letters = Self.align(spelling, sounds: sounds)
        if let letters {
            for index in sounds.indices {
                sounds[index].letters = letters[index]
            }
        }

        var starts = [0]
        for (left, right) in zip(nuclei, nuclei.dropFirst()) {
            let boundary = ((left + 1)...right).first { marks[$0] != nil }
                ?? Self.syllableStart(between: left, and: right, sounds: sounds)
            starts.append(boundary)
        }
        starts.append(sounds.count)
        self.ipa = ipa
        self.sounds = sounds
        let ranges = zip(starts, starts.dropFirst()).map { $0..<$1 }
        let labels = Self.syllableLabels(spelling, letters: letters, sounds: sounds, ranges: ranges)
        self.syllables = ranges.enumerated().map { index, range in
            Syllable(
                ipa: sounds[range].map(\.ipa).joined(),
                soundCount: range.count,
                letters: labels?[index],
                isStressed: range.contains { marks[$0] == "ˈ" }
            )
        }
    }

    private static let onsets: Set<String> = [
        "bl", "br", "dr", "fl", "fr", "gl", "gr", "kl", "kr", "kw", "pl", "pr", "sk", "sl", "sm",
        "sn", "sp", "st", "sw", "tr", "tw", "θr", "ʃr", "skr", "spl", "spr", "str", "skw"
    ]

    private static func syllableStart(between left: Int, and right: Int, sounds: [Sound]) -> Int {
        if right == sounds.count - 1, right > left + 1,
           sounds[right - 1].letters == "l", sounds[right].letters == "y" {
            return right - 1
        }
        // Keep legal onset clusters together, e.g. the /fl/ in "butterfly".
        for index in max(left + 1, right - 3)..<right {
            if onsets.contains(sounds[index..<right].map(\.ipa).joined()) { return index }
        }
        guard right > left + 1, sounds[right - 1].ipa != "ŋ" else { return right }
        if right == left + 2, ["æ", "ɛ", "ɪ", "ʌ", "ʊ"].contains(sounds[left].ipa),
           ["l", "v", "g", "k"].contains(sounds[right - 1].ipa), sounds[right - 1].letters != "ll" {
            return right
        }
        return right - 1
    }

    private static func syllableLabels(
        _ word: String, letters: [String]?, sounds: [Sound], ranges: [Range<Int>]
    ) -> [String]? {
        if ranges.count == 1 { return [word] }
        var groups = letters
        // Final “le” represents /əl/ as a unit. Don't pair each letter with a sound.
        if word.hasSuffix("le"), sounds.suffix(2).map(\.ipa) == ["ə", "l"],
           let prefix = align(String(word.dropLast(2)), sounds: Array(sounds.dropLast(2))) {
            groups = prefix + ["le", ""]
        }
        // A single “u” can produce a glide followed by a vowel, e.g. “music”.
        if groups == nil, let glide = sounds.firstIndex(where: { $0.ipa == "j" }),
           glide + 1 < sounds.count, ["uː", "ʊ"].contains(sounds[glide + 1].ipa) {
            var folded = sounds
            folded.remove(at: glide)
            if var matched = align(word, sounds: folded), matched[glide] == "u" {
                matched.insert("", at: glide)
                groups = matched
            }
        }
        guard let groups else { return nil }
        var labels = ranges.map { groups[$0].joined() }
        for index in ranges.indices.dropFirst() {
            // Split doubled consonants in writing (rab · bit), but keep one /b/ in speech.
            let start = ranges[index].lowerBound
            let onset = groups[start]
            if sounds[start].kind != .vowel, onset.count == 2, onset.first == onset.last {
                labels[index - 1].append(labels[index].removeFirst())
            }
        }
        return labels
    }

    // Only pair sounds with spelling when every letter and sound can be accounted for.
    // In particular, never guess how many letters belong to a syllable by dividing lengths.
    private static let spellings: [String: [String]] = [
        "ɑ": ["a", "o"], "æ": ["au", "a"], "ʌ": ["ou", "u", "o"], "ɔ": ["aw", "au", "o", "a"],
        "ɛ": ["ea", "ai", "e", "a"], "ɪ": ["i", "y", "e"], "i": ["ee", "ea", "ie", "ey", "y", "i", "e"],
        "ʊ": ["oo", "u"], "u": ["ough", "oo", "ue", "ew", "ui", "oe", "ou", "u", "o"],
        "ə": ["ou", "a", "e", "i", "o", "u"], "ɝ": ["ear", "ir", "er", "ur", "or", "ar"],
        "eɪ": ["eigh", "ai", "ay", "ey", "a"], "oʊ": ["ow", "oa", "oe", "o"],
        "aɪ": ["igh", "ie", "i", "y"], "aʊ": ["ow", "ou"], "ɔɪ": ["oy", "oi"],
        "tʃ": ["tch", "ch"], "dʒ": ["dge", "dg", "j", "g"], "ʃ": ["sh", "ch", "ti", "ci"],
        "θ": ["th"], "ð": ["th"], "ŋ": ["ng", "n"], "f": ["ff", "ph", "gh", "f"],
        "k": ["ck", "ch", "cc", "c", "k", "q"], "s": ["ss", "s", "c"], "z": ["zz", "z", "s"],
        "w": ["wh", "w", "u"], "r": ["wr", "rr", "r"], "n": ["kn", "gn", "nn", "n"], "j": ["y"]
    ]

    private static func align(_ word: String, sounds: [Sound]) -> [String]? {
        var remainder = word[...]
        var result: [String] = []
        for sound in sounds {
            let key = sound.ipa.replacingOccurrences(of: "ː", with: "")
            let candidates = spellings[key] ?? [key + key, key]
            guard let match = candidates.first(where: { remainder.hasPrefix($0) }) else { return nil }
            result.append(match)
            remainder = remainder.dropFirst(match.count)
        }
        guard remainder.isEmpty else { return nil }
        return result
    }
}
