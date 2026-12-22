import AVFoundation
import Combine
import Testing
@testable import Lexicon_Lengthen

@MainActor
struct WordVoiceTests {
    @Test func bothVoicesCoverEverySoundInTheGuide() async throws {
        for (symbol, word) in PhoneticBreakdown.Sound.examples {
            let readings = await PhoneticService.shared.lookup(word)
            let sound = try #require(readings.flatMap(\.sounds).first { $0.ipa == symbol })
            let heart = try #require(WordVoice.heart.clip(for: sound))
            let michael = try #require(WordVoice.michael.clip(for: sound))
            #expect(heart != michael)
            for clip in [heart, michael] {
                let player = try AVAudioPlayer(contentsOf: clip)
                #expect(player.format.sampleRate == 24_000)
                #expect(player.numberOfChannels == 1)
                #expect((0.1...0.65).contains(player.duration))
                #expect(try Data(contentsOf: clip).dropFirst(44).contains { $0 != 0 })
            }
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func phonemePlaybackUsesTheChosenVoiceAndCancelsPriorSpeech() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let audio = AudioManager(defaults: defaults)
        let reading = try #require(await PhoneticService.shared.lookup("butterfly").first)
        for voice in [WordVoice.heart, .michael] {
            audio.wordVoice = voice
            audio.speakSyllables(reading, languageCode: "en-US")
            audio.speakPhoneme(reading.sounds[0], languageCode: "en-US")
            audio.speakPhoneme(reading.sounds[1], languageCode: "en-US")
            #expect(audio.isPlaying && !audio.usingSystemSpeech)
            #expect(audio.activeSegment == nil)
            audio.stopPlayback()
            #expect(!audio.isPlaying)
        }
        audio.wordVoice = .system
        audio.speakPhoneme(reading.sounds[0], languageCode: "en-US")
        #expect(audio.usingSystemSpeech)
        audio.stopPlayback()
    }

    @Test func savedPhoneticVariantsUseEquivalentClipsOnly() async throws {
        let aliases = ["ɡ": "g", "ɹ": "r", "ɚ": "ɝ", "ɑ": "ɑː", "ɔː": "ɔ", "u": "uː"]
        for (alias, symbol) in aliases {
            let reading = try #require(PhoneticBreakdown(word: "", ipa: alias + "ə"))
            #expect(reading.sounds[0].dictionarySymbol == symbol)
        }
        let unsupported = try #require(PhoneticBreakdown(word: "go", ipa: "ɡəʊ"))
        #expect(WordVoice.heart.clip(for: unsupported.sounds[1]) == nil)
        #expect(WordVoice.system.clip(for: unsupported.sounds[0]) == nil)
    }

    @Test func readingUsesSystemSpeechEvenWithSavedClipPreference() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("am_michael", forKey: "usWordVoice")
        let audio = AudioManager(defaults: defaults)
        defer { audio.stopPlayback() }
        #expect(audio.wordVoice == .michael)
        let reading = try #require(await PhoneticService.shared.lookup("butterfly").first)
        audio.speakWord("butterfly", slow: true, reading: reading)
        #expect(audio.usingSystemSpeech)
        audio.speakSyllables(reading, only: 2, languageCode: "en-US")
        #expect(audio.usingSystemSpeech && audio.activeSegment == 2)
        audio.speakSentence("The bird sings.")
        #expect(audio.usingSystemSpeech && audio.activeSegment == nil)
        audio.stopPlayback()
        #expect(!audio.isPlaying)
    }

    @Test(.timeLimit(.minutes(1)))
    func systemNarrationHighlightsWordsAndClearsTheLastSelection() async {
        let audio = AudioManager()
        audio.preferredAccent = "en-US"
        var highlights: [Int] = []
        let observer = audio.$activeSegment.removeDuplicates().compactMap { $0 }.sink { highlights.append($0) }
        defer { observer.cancel() }

        audio.speakSentence("The bird sings.")
        _ = await audio.$isPlaying.values.first { !$0 }
        #expect(highlights == [0, 1, 2])
        #expect(audio.activeSegment == nil)

        highlights.removeAll()
        audio.speakSentence("The bird sings.", highlightWords: false)
        _ = await audio.$isPlaying.values.first { !$0 }
        #expect(highlights.isEmpty)
    }
}
