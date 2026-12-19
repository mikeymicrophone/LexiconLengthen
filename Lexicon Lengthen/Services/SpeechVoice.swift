import AVFoundation

/// Voice downloads belong to this device. Only the accent travels with the profile.
nonisolated struct SpeechVoice: Identifiable, Equatable {
    let id: String
    let name: String
    let language: String
    let quality: AVSpeechSynthesisVoiceQuality

    var label: String {
        switch quality {
        case .premium: name.localizedCaseInsensitiveContains("Premium") ? name : "\(name) (Premium)"
        case .enhanced: name.localizedCaseInsensitiveContains("Enhanced") ? name : "\(name) (Enhanced)"
        default: "\(name) (Standard)"
        }
    }

    // Siri voices can read plain text well but drop phonemes when given IPA.
    var supportsPhonetics: Bool { !id.hasPrefix("com.apple.siri.") }

    @concurrent static func installed() async -> [String: [Self]] {
        let voices = AVSpeechSynthesisVoice.speechVoices().compactMap { voice -> Self? in
            guard !voice.voiceTraits.contains(.isNoveltyVoice),
                  !voice.voiceTraits.contains(.isPersonalVoice) else { return nil }
            return Self(id: voice.identifier, name: voice.name, language: voice.language, quality: voice.quality)
        }
        return rankedByLanguage(voices) { AVSpeechSynthesisVoice(language: $0)?.identifier }
    }

    static func rankedByLanguage(_ voices: [Self], systemID: (String) -> String?) -> [String: [Self]] {
        Dictionary(grouping: voices, by: \.language).mapValues { group in
            guard group.count > 1 else { return group }
            let preferred = systemID(group[0].language)
            let ranked = group.sorted { lhs, rhs in
                if lhs.quality != rhs.quality { return lhs.quality.rawValue > rhs.quality.rawValue }
                if lhs.supportsPhonetics != rhs.supportsPhonetics { return lhs.supportsPhonetics }
                if (lhs.id == preferred) != (rhs.id == preferred) { return lhs.id == preferred }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
            // iOS can list both compact versions under the same name and quality.
            var labels = Set<String>()
            return ranked.filter { labels.insert($0.label).inserted }
        }
    }

    static func resolve(in choices: [Self], preferredID: String?, forIPA: Bool) -> Self? {
        let matching = forIPA ? choices.filter(\.supportsPhonetics) : choices
        return matching.first { $0.id == preferredID } ?? matching.first
    }
}
