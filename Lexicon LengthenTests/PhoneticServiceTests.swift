import Testing
@testable import Lexicon_Lengthen

struct PhoneticServiceTests {
    @Test func bundledDictionarySeparatesAlternateReadings() async {
        let readings = await PhoneticService.shared.lookup("  Read\n")
        #expect(readings.map(\.ipa) == ["ˈrɛd", "ˈriːd"])
        #expect(readings.allSatisfy { $0.syllables.count == 1 })
        #expect(readings.last?.sounds.map(\.ipa) == ["r", "iː", "d"])
    }

    @Test func unavailableWordsDoNotBorrowAnotherEntry() async {
        let missing = await PhoneticService.shared.lookup("zzqzzq")
        let empty = await PhoneticService.shared.lookup("")
        #expect(missing.isEmpty)
        #expect(empty.isEmpty)
        #expect(PhoneticBreakdown(word: "unknown", ipa: "not IPA") == nil)
    }

    @Test func digraphsDiphthongsAndAffricatesStayTogether() throws {
        let shout = try #require(PhoneticBreakdown(word: "shout", ipa: "/ˈʃaʊt/"))
        #expect(shout.sounds.compactMap(\.letters) == ["sh", "ou", "t"])
        #expect(shout.sounds.map(\.ipa) == ["ʃ", "aʊ", "t"])
        #expect(shout.sounds.map(\.kind) == [.unvoiced, .vowel, .unvoiced])

        let jump = try #require(PhoneticBreakdown(word: "jump", ipa: "ˈdʒʌmp"))
        #expect(jump.sounds.first?.ipa == "dʒ")
        #expect(jump.sounds.first?.kind == .voiced)
    }

    @Test func syllablesRespectStressAndKeepEverySound() async throws {
        let cases = [
            ("butterfly", ["but", "ter", "fly"], 0),
            ("banana", ["ba", "na", "na"], 1),
            ("elephant", ["el", "e", "phant"], 0),
            ("quickly", ["quick", "ly"], 0),
            ("ripple", ["rip", "ple"], 0),
            ("curious", ["cu", "ri", "ous"], 0)
        ]
        for (word, labels, stressed) in cases {
            let results = await PhoneticService.shared.lookup(word)
            let reading = try #require(results.first)
            #expect(reading.syllables.compactMap(\.letters) == labels)
            #expect(reading.syllables.firstIndex(where: \.isStressed) == stressed)
            #expect(reading.syllables.map(\.ipa).joined() == reading.sounds.map(\.ipa).joined())
        }
    }

    @Test func uncertainSpellingUsesIPAWithoutInventingLetterPairs() throws {
        let fox = try #require(PhoneticBreakdown(word: "fox", ipa: "ˈfɑːks"))
        #expect(fox.sounds.map(\.ipa) == ["f", "ɑː", "k", "s"])
        #expect(fox.sounds.allSatisfy { $0.letters == nil })
    }

    @Test func speechUsesSyllableBoundariesWithoutChangingTheDisplay() throws {
        let reading = try #require(PhoneticBreakdown(word: "butterfly", ipa: "ˈbʌtɝˌflaɪ"))
        #expect(reading.ipa == "ˈbʌtɝˌflaɪ")
        #expect(reading.speechIPA == "ˈbʌ.tɝ.flaɪ")
    }
}
