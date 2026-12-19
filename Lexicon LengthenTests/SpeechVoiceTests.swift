import AVFoundation
import Testing
@testable import Lexicon_Lengthen

struct SpeechVoiceTests {
    private let basic = SpeechVoice(id: "basic", name: "Sam", language: "en-US", quality: .default)
    private let enhanced = SpeechVoice(id: "enhanced", name: "Allison", language: "en-US", quality: .enhanced)
    private let premium = SpeechVoice(id: "premium", name: "Zoe", language: "en-US", quality: .premium)
    private let british = SpeechVoice(id: "british", name: "Kate", language: "en-GB", quality: .premium)

    @Test func automaticStaysInAccentAndUsesBestInstalledQuality() {
        let other = SpeechVoice(id: "other", name: "Alex", language: "en-US", quality: .default)
        let voices = SpeechVoice.rankedByLanguage([other, basic, british, enhanced, premium]) { _ in basic.id }
        #expect(voices["en-US"] == [premium, enhanced, basic, other])
        #expect(voices["en-GB"] == [british])
        #expect(voices["en-IE"] == nil)
    }

    @Test func manualChoiceWinsUntilRemovedAndPhoneticsSkipIncompatibleVoices() {
        let siri = SpeechVoice(id: "com.apple.siri.natural.Nora", name: "Siri", language: "en-US", quality: .enhanced)
        let voices = [enhanced, siri, basic]
        #expect(SpeechVoice.resolve(in: voices, preferredID: basic.id, forIPA: false) == basic)
        #expect(SpeechVoice.resolve(in: voices, preferredID: premium.id, forIPA: false) == enhanced)
        #expect(SpeechVoice.resolve(in: voices, preferredID: siri.id, forIPA: false) == siri)
        #expect(SpeechVoice.resolve(in: voices, preferredID: siri.id, forIPA: true) == enhanced)
        #expect(SpeechVoice.resolve(in: [], preferredID: nil, forIPA: true) == nil)
    }

    @Test func duplicateNamesKeepTheSystemVariantAndDistinctQualityLevels() {
        let compact = SpeechVoice(id: "compact", name: "Sam", language: "en-US", quality: .default)
        let upgrade = SpeechVoice(id: "upgrade", name: "Sam (Enhanced)", language: "en-US", quality: .enhanced)
        let voices = SpeechVoice.rankedByLanguage([compact, basic, upgrade]) { _ in basic.id }
        #expect(voices["en-US"] == [upgrade, basic])
        #expect(upgrade.label == "Sam (Enhanced)")
    }

    @MainActor @Test func manualChoicePersistsForOnlyItsAccent() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let audio = AudioManager(defaults: defaults)
        await audio.refreshVoices()
        let voice = try #require(audio.englishVoices.last)
        audio.selectedVoiceID = voice.id
        let restored = AudioManager(defaults: defaults)
        await restored.refreshVoices()
        #expect(restored.selectedVoiceID == voice.id)
        #expect(restored.voice()?.identifier == voice.id)
        restored.preferredAccent = "en-GB"
        #expect(restored.selectedVoiceID == nil)
        #expect(restored.voice(for: "en-US")?.identifier == voice.id)
        restored.preferredAccent = "en-US"
        restored.selectedVoiceID = nil
        #expect(restored.voice()?.identifier == restored.englishVoices.first?.id)
    }

    @MainActor @Test func slowReadingKeepsTheSamePronunciationAndUSGuideAccent() {
        let audio = AudioManager()
        audio.preferredAccent = "en-GB"
        let normal = audio.utterance("bird", languageCode: "en-US", rate: AVSpeechUtteranceDefaultSpeechRate, ipa: "/ˈbɝːd/")
        let slow = audio.utterance("bird", languageCode: "en-US", rate: AudioManager.slowRate, ipa: "/ˈbɝːd/")
        #expect(slow.rate >= AVSpeechUtteranceMinimumSpeechRate)
        #expect(slow.rate < normal.rate)
        #expect(slow.voice?.identifier == normal.voice?.identifier)
        #expect(slow.voice?.language == "en-US")
        #expect(audio.voice()?.language == "en-GB")
        #expect(slow.attributedSpeechString == normal.attributedSpeechString)
        let key = NSAttributedString.Key(AVSpeechSynthesisIPANotationAttribute)
        #expect(slow.attributedSpeechString.attribute(key, at: 0, effectiveRange: nil) as? String == "ˈbɝd")
    }
}
