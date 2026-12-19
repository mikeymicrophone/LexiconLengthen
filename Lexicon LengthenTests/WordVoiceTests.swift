import AVFoundation
import Testing
@testable import Lexicon_Lengthen

@MainActor
struct WordVoiceTests {
    @Test func bundledVoicesRenderPlayableWordsAndDistinctReadings() async throws {
        let synth = KokoroSynthesizer.shared
        let readings = await PhoneticService.shared.lookup("read")
        let first = try #require(readings.first)
        let last = try #require(readings.last)
        let past = try #require(try await synth.pronunciation("read", voice: .heart, reading: first))
        let present = try #require(try await synth.pronunciation("read", voice: .heart, reading: last))
        let michael = try #require(try await synth.pronunciation("read", voice: .michael, reading: last))
        #expect(past != present)
        #expect(present != michael)
        for clip in [past, present, michael] {
            let player = try AVAudioPlayer(data: clip)
            #expect(player.format.sampleRate == 24_000)
            #expect(player.numberOfChannels == 1)
            #expect((0.2...3).contains(player.duration))
            #expect(clip.dropFirst(44).contains { $0 != 0 })
        }
    }

    @Test func unknownWordsAndUnsupportedReadingsUseSystemSpeech() async throws {
        let synth = KokoroSynthesizer.shared
        #expect(try await synth.pronunciation("zzqzzq", voice: .heart) == nil)
        #expect(try await synth.pronunciation("bird", voice: .heart, ipa: "unrecognized IPA") == nil)
        #expect(try await synth.pronunciation("bird", voice: .system) == nil)
    }

    @Test func voiceChoicePersistsAndChangingItCancelsAPendingWord() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let audio = AudioManager(defaults: defaults)
        #expect(audio.wordVoice == .heart)
        audio.speakWord("butterfly")
        #expect(audio.preparing == .word(slow: false))
        audio.wordVoice = .michael
        #expect(audio.preparing == nil && !audio.isPlaying)
        #expect(AudioManager(defaults: defaults).wordVoice == .michael)
        audio.preferredAccent = "en-GB"
        audio.speakWord("butterfly", slow: true)
        #expect(audio.preparing == nil)
        audio.stopPlayback()
    }
}
