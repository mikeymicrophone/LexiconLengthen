import Testing
@testable import Lexicon_Lengthen

struct KokoroPhonemesTests {
    @Test func stressPrecedesVowelsAndRhoticSoundsFollowTheReading() throws {
        let butterfly = try #require(PhoneticBreakdown(word: "butterfly", ipa: "ˈbʌtɝˌflaɪ"))
        // bˈʌtəɹflˌI. — preserve both stress marks, with no padding inside the sequence.
        #expect(KokoroPhonemes.tokens(for: butterfly) == [44, 156, 138, 62, 83, 123, 48, 54, 157, 25, 4])
        let separated = try #require(KokoroPhonemes.sequence(for: butterfly, separateSyllables: true))
        #expect(separated.tokens == [44, 156, 138, 3, 16, 62, 83, 123, 3, 16, 48, 54, 157, 25, 4])
        #expect(separated.syllableStarts == [0, 5, 10])
        let bird = try #require(PhoneticBreakdown(word: "bird", ipa: "/ˈbɝːd/"))
        #expect(KokoroPhonemes.tokens(for: bird) == [44, 156, 87, 123, 46, 4])
    }

    @Test func selectedDictionaryPronunciationControlsTheVowel() async throws {
        let readings = await PhoneticService.shared.lookup("read")
        let past = try #require(readings.first)
        let present = try #require(readings.last)
        #expect(KokoroPhonemes.tokens(for: past) == [123, 156, 86, 46, 4])
        #expect(KokoroPhonemes.tokens(for: present) == [123, 156, 51, 46, 4])
    }

    @Test func affricatesAndDiphthongsUseSingleTokens() throws {
        let cases: [(String, String, [Int64])] = [
            ("change", "ˈtʃeɪndʒ", [133, 156, 24, 56, 82, 4]),
            ("go", "ˈgoʊ", [92, 156, 31, 4]),
            ("shout", "ˈʃaʊt", [131, 156, 39, 62, 4]),
            ("toy", "ˈtɔɪ", [62, 156, 41, 4])
        ]
        for (word, ipa, expected) in cases {
            let reading = try #require(PhoneticBreakdown(word: word, ipa: ipa))
            #expect(KokoroPhonemes.tokens(for: reading) == expected)
        }
    }

    @Test func unsupportedSoundsAndOverlongInputsFallBackWithoutDroppingPhones() throws {
        let british = try #require(PhoneticBreakdown(word: "go", ipa: "ˈɡəʊ"))
        #expect(KokoroPhonemes.tokens(for: british) == nil)
        let long = try #require(PhoneticBreakdown(word: "long", ipa: String(repeating: "bə", count: 255)))
        #expect(KokoroPhonemes.tokens(for: long) == nil)
    }
}
