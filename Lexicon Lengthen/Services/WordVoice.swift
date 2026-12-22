import Foundation

nonisolated enum WordVoice: String, CaseIterable, Identifiable {
    case heart = "af_heart"
    case michael = "am_michael"
    case system

    var id: String { rawValue }

    var name: String {
        switch self {
        case .heart: "Heart"
        case .michael: "Michael"
        case .system: "System voice"
        }
    }

    func clip(for sound: PhoneticBreakdown.Sound) -> URL? {
        guard self != .system else { return nil }
        return Bundle.main.url(forResource: "\(rawValue)-\(sound.dictionarySymbol)", withExtension: "wav")
    }
}
