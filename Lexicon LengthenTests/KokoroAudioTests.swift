import AVFoundation
import Combine
import Testing
@testable import Lexicon_Lengthen

@MainActor
struct KokoroAudioTests {
    @Test func bothVoicesCoverEverySoundInTheGuide() async throws {
        for (symbol, word) in PhoneticBreakdown.Sound.examples {
            let readings = await PhoneticService.shared.lookup(word)
            let sound = try #require(readings.flatMap(\.sounds).first { $0.ipa == symbol })
            let heart = try #require(try await WordVoice.heart.phoneme(sound))
            let michael = try #require(try await WordVoice.michael.phoneme(sound))
            #expect(heart.data != michael.data)
            for clip in [heart, michael] {
                let player = try AVAudioPlayer(data: clip.data)
                #expect(player.format.sampleRate == 24_000)
                #expect(player.numberOfChannels == 1)
                #expect((0.1...0.65).contains(player.duration))
                #expect(clip.data.dropFirst(44).contains { $0 != 0 })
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
            #expect(audio.preparing == .phoneme)
            _ = await audio.$preparing.values.first { $0 == nil }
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
        #expect(try await WordVoice.heart.phoneme(unsupported.sounds[1]) == nil)
        #expect(try await WordVoice.system.phoneme(unsupported.sounds[0]) == nil)
    }

    @Test(arguments: [WordVoice.heart, .michael])
    func syllableButtonsReplayTheSameAudioAsTheSequence(voice: WordVoice) async throws {
        let synth = KokoroSynthesizer.shared
        let reading = try #require(await PhoneticService.shared.lookup("butterfly").first)
        let sequence = try #require(try await synth.syllables(reading, voice: voice))
        let player = try AVAudioPlayer(data: sequence.data)
        #expect(sequence.starts.first == 0)
        #expect(sequence.starts.count == reading.syllables.count)
        var end = 0
        for (i, start) in sequence.starts.enumerated() {
            let part = try #require(try await synth.syllables(reading, voice: voice, only: i))
            let clip = try AVAudioPlayer(data: part.data)
            #expect(clip.duration > 0.08)
            #expect(part.starts == [0])
            let offset = 44 + Int((start * player.format.sampleRate).rounded()) * 2
            #expect(offset > end)
            #expect(sequence.data.dropFirst(offset).starts(with: part.data.dropFirst(44)))
            end = offset + part.data.count - 44
        }
        #expect(end == sequence.data.count)
    }

    @Test(arguments: [WordVoice.heart, .michael])
    func connectedSpeechHasPlayableWordTimings(voice: WordVoice) async throws {
        let track = try #require(try await KokoroSynthesizer.shared.sentence("The bird sings.", voice: voice))
        let player = try AVAudioPlayer(data: track.data)
        #expect(track.starts.first == 0)
        #expect(track.starts.count == 3)
        #expect(zip(track.starts, track.starts.dropFirst() + [player.duration]).allSatisfy { $0 < $1 })
    }

    @Test func unsupportedSpeechFallsBack() async throws {
        let synth = KokoroSynthesizer.shared
        #expect(try await synth.sentence("The zzqvv sings.", voice: .michael) == nil)
        #expect(try await synth.sentence("The bird sings.", voice: .system) == nil)
        let reading = try #require(await PhoneticService.shared.lookup("banana").first)
        #expect(try await synth.syllables(reading, voice: .system) == nil)
    }

    @Test func changingVoiceOrStoppingCancelsPendingNarration() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let audio = AudioManager(defaults: defaults)
        let reading = try #require(await PhoneticService.shared.lookup("banana").first)
        audio.speakSyllables(reading, only: 2, languageCode: "en-US")
        #expect(audio.preparing == .syllables(2))
        audio.wordVoice = .michael
        #expect(!audio.isPlaying && audio.preparing == nil)
        audio.speakSentence("The bird sings.", slow: true)
        #expect(audio.preparing == .sentence("The bird sings."))
        audio.stopPlayback()
        #expect(!audio.isPlaying && audio.preparing == nil && audio.activeSegment == nil)
    }

    @Test(.timeLimit(.minutes(1)))
    func playerFollowsTheRecordingWithoutFallingBackToSystemSpeech() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let audio = AudioManager(defaults: defaults)
        let reading = try #require(await PhoneticService.shared.lookup("butterfly").first)
        var highlights: [Int] = []
        let observer = audio.$activeSegment.compactMap { $0 }.sink { highlights.append($0) }
        defer { observer.cancel() }

        audio.speakSentence("The bird sings.", slow: true)
        _ = await audio.$preparing.values.first { $0 == nil }
        #expect(audio.isPlaying && !audio.usingSystemSpeech)
        _ = await audio.$isPlaying.values.first { !$0 }
        #expect(highlights == [0, 1, 2])
        #expect(audio.activeSegment == nil)

        highlights.removeAll()
        audio.wordVoice = .michael
        audio.speakSyllables(reading, only: 2, languageCode: "en-US")
        _ = await audio.$preparing.values.first { $0 == nil }
        #expect(audio.isPlaying && !audio.usingSystemSpeech)
        #expect(highlights == [2])
        audio.stopPlayback()

        audio.speakSentence("A butterfly rests on a leaf.", highlightWords: false)
        _ = await audio.$preparing.values.first { $0 == nil }
        #expect(audio.isPlaying && !audio.usingSystemSpeech && audio.activeSegment == nil)
        audio.stopPlayback()
    }
}
