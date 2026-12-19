import SwiftData
import Testing
@testable import Lexicon_Lengthen

@MainActor
struct SentenceDraftTests {
    @Test func chooseWordsAndReplaceTheSubject() {
        var draft = SentenceDraft()
        #expect(draft.pattern.id == "builtin:subject-verb")
        #expect(draft.selectedSlot == 0)
        draft.assign(word("bird", "noun"), to: 0)
        #expect(draft.selectedSlot == 1)
        draft.assign(word("fly", "verb"), to: 1)
        #expect(draft.selectedSlot == nil)
        #expect(draft.preview == "The bird flies.")

        draft.clear(0)
        #expect(!draft.isComplete)
        #expect(draft.selectedSlot == 0)
        draft.assign(word("birds", "noun"), to: 0)
        #expect(draft.preview == "The birds fly.")
        draft.assign(word("they", "pronoun"), to: 0)
        #expect(draft.preview == "They fly.")
    }

    @Test func slotTypesStayDistinctAndChangingPatternsResetsTheDraft() throws {
        let pattern = try #require(SentencePattern.builtIns.first { $0.id == "builtin:subject-verb-adverb" })
        var draft = SentenceDraft(pattern: pattern)
        draft.assign(word("rabbit", "noun"), to: 0)
        draft.assign(word("softly", "adverb"), to: 1)
        #expect(draft.selectedSlot == 1)
        #expect(draft.words[1] == nil)
        draft.assign(word("play", "verb"), to: 1)
        draft.assign(word("bright", "adjective"), to: 2)
        #expect(!draft.isComplete)
        draft.assign(word("softly", "adv."), to: 2)
        #expect(draft.preview == "The rabbit plays softly.")

        let other = try #require(SentencePattern.builtIns.first { $0.id == "builtin:adjective-subject-verb" })
        draft = SentenceDraft(pattern: other)
        #expect(draft.selectedSlot == 0)
        #expect(draft.words.allSatisfy { $0 == nil })
        #expect(draft.accepts(word("bright", "adjective"), at: 0))
    }

    @Test func savingOneCompositionTwiceAwardsPointsOnce() throws {
        let container = try ModelContainer(
            for: UserSentence.self, UserProfile.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let context = container.mainContext
        let template = SentenceTemplate(
            templateText: "The {noun} {verb} the {noun}.", structure: "Two nouns",
            partsOfSpeechRequired: ["noun", "verb", "noun"]
        )
        var draft = SentenceDraft(pattern: SentencePattern(template))
        let words = [word("bird", "noun"), word("watch", "verb"), word("river", "noun")]
        for (index, word) in words.enumerated() {
            draft.assign(word, to: index)
        }

        let first = try draft.save(in: context)
        let second = try draft.save(in: context)
        let sentences = try context.fetch(FetchDescriptor<UserSentence>())
        #expect(sentences.count == 1)
        let sentence = try #require(sentences.first)
        #expect(sentence.sentenceText == "The bird watches the river.")
        #expect(sentence.wordIDs == words.map(\.learningID))
        #expect(sentence.templateID == "template:\(template.learningID)")
        #expect(sentence.wordSpellings == ["bird", "watches", "river"])
        let points = PointsCalculator.pointsForSentenceCreated(sentence: sentence) + template.pointsValue
        #expect(first == .saved(points))
        #expect(second == .alreadySaved)
        let profiles = try context.fetch(FetchDescriptor<UserProfile>())
        #expect(profiles.first?.sentencesCreatedCount == 1)
        #expect(profiles.first?.totalPoints == points)
    }

    private func word(_ spelling: String, _ part: String) -> Word {
        Word(spelling: Spelling(text: spelling), partOfSpeech: part)
    }
}
