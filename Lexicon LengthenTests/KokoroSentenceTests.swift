import Testing
@testable import Lexicon_Lengthen

struct KokoroSentenceTests {
    @Test func connectedSpeechKeepsOneOffsetPerHighlightedWord() async throws {
        let phrase = try #require(await KokoroSentence.make(" The  bird\n sings "))
        #expect(phrase.wordStarts == [0, 3, 9])
        #expect(phrase.tokens == [81, 83, 16, 44, 156, 87, 123, 46, 16, 61, 156, 102, 112, 68, 4])
    }

    @Test func punctuationControlsPausesAndIntonation() async throws {
        let dialog = try #require(await KokoroSentence.make("“Hello,” said the child!"))
        #expect(dialog.wordStarts == [0, 7, 12, 15])
        #expect(dialog.tokens[5] == 3)
        #expect(dialog.tokens.last == 5)
        let question = try #require(await KokoroSentence.make("Don’t you?"))
        #expect(question.wordStarts == [0, 6])
        #expect(question.tokens.last == 6)
    }

    @Test func articleUsesTheNextSpokenSound() async throws {
        let hour = try #require(await KokoroSentence.make("The hour."))
        let unicorn = try #require(await KokoroSentence.make("The unicorn."))
        #expect(hour.tokens.starts(with: [81, 51]))
        #expect(unicorn.tokens.starts(with: [81, 83]))
    }

    @Test func riverExampleUsesTheVerbPronunciation() async throws {
        let river = try #require(await KokoroSentence.make("The river winds through the forest."))
        let weather = try #require(await KokoroSentence.make("The winds blow."))
        #expect(river.tokens.dropFirst(river.wordStarts[2]).starts(with: [65, 156, 25, 56, 46, 68]))
        #expect(weather.tokens.dropFirst(weather.wordStarts[1]).starts(with: [65, 156, 102, 56, 46, 68]))
    }

    @Test func unsupportedOrOverlongSentencesFallBackAsAWhole() async throws {
        for text in [" ", "The zzqvv bird.", "2 cats.", "Go !", String(repeating: "butterfly ", count: 47)] {
            #expect(await KokoroSentence.make(text) == nil)
        }
        let longest = try #require(await KokoroSentence.make(String(repeating: "a ", count: 255)))
        #expect(longest.tokens.count == 510)
    }
}
