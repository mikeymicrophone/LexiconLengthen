import SwiftData
import Testing
@testable import Lexicon_Lengthen

@MainActor
struct PracticeTests {
    private func container() throws -> ModelContainer {
        let schema = Lexicon_LengthenApp.schema
        return try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true))
    }

    @Test func startersAreOptionalAndPreserveUserContent() throws {
        let store = try container()
        let context = store.mainContext
        let bird = Word(spelling: Spelling(text: "Bird"), partOfSpeech: "noun")
        context.insert(bird)
        context.insert(Definition(word: bird, definitionText: "My special meaning"))
        try context.save()

        try StarterWords.add(to: context)
        try StarterWords.add(to: context)
        let entries = try context.fetch(FetchDescriptor<UserLexiconEntry>())
        #expect(entries.count == 12)
        #expect(Set(entries.map(\.wordID)).count == 12)
        #expect(entries.allSatisfy { $0.wordID == $0.word?.learningID })
        #expect(try context.fetchCount(FetchDescriptor<Word>()) == 12)
        #expect(try context.fetchCount(FetchDescriptor<Definition>()) == 12)
        #expect(bird.primaryDefinition?.definitionText == "My special meaning")
        #expect(bird.definitions.count == 1)
    }

    @Test func progressStaysWithItsWordAcrossSavesAndRelearning() throws {
        let store = try container()
        let context = store.mainContext
        let spelling = Spelling(text: "play")
        let noun = Word(spelling: spelling, partOfSpeech: "noun")
        let verb = Word(spelling: spelling, partOfSpeech: "verb")
        context.insert(noun)
        context.insert(verb)
        let key = noun.learningID
        try PracticeService.recordWriting(noun, correct: true, in: context)
        try PracticeService.recordWriting(noun, correct: false, in: context)
        try PracticeService.recordWriting(noun, correct: true, in: context)
        try PracticeService.recordReading(verb, correct: false, in: context)
        try PracticeService.recordWriting(verb, correct: false, in: context)
        for _ in 1...6 { try PracticeService.recordPronunciation(noun, successful: true, in: context) }

        let reopened = ModelContext(store)
        let written = try reopened.fetch(FetchDescriptor<WordWritingMastery>())
        let read = try reopened.fetch(FetchDescriptor<WordReadingMastery>())
        let profile = try #require(try reopened.fetch(FetchDescriptor<UserProfile>()).first)
        #expect(noun.learningID == key)
        #expect(written.count == 2)
        #expect(written.first { $0.wordID == key }?.correctCount == 2)
        #expect(written.first { $0.wordID == verb.learningID }?.correctCount == 0)
        #expect(read.count == 1)
        #expect(read.first?.wordID == verb.learningID)
        #expect(profile.activeStreak == 1)
        #expect(profile.totalPoints == 1 + PointsCalculator.pointsForPronunciationMastered())
        #expect(profile.pronunciationsMasteredCount == 1)
    }

    @Test func definitionReviewSchedulesEachMeaningAndCreditsOneWordOnce() throws {
        let store = try container()
        let context = store.mainContext
        let word = Word(spelling: Spelling(text: "bank"), partOfSpeech: "noun")
        context.insert(word)
        let first = Definition(word: word, definitionText: "The edge of a river.")
        let second = Definition(word: word, definitionText: "A place to keep money.")
        context.insert(first)
        context.insert(second)
        try context.save()
        try PracticeService.recordDefinition(first, quality: .perfectResponse, in: context)
        let progress = try #require(try context.fetch(FetchDescriptor<DefinitionMastery>()).first)
        #expect(progress.correctCount == 1)
        #expect(progress.pointsEarned > 0)
        #expect(progress.intervalDays == 1)
        #expect(!progress.isDueForReview)
        #expect(ReviewQueue(definitions: word.definitions, records: [progress]).round == [second])
        for definition in [first, second] {
            for _ in 0..<5 {
                try PracticeService.recordDefinition(definition, quality: .perfectResponse, in: context)
            }
            try PracticeService.recordDefinition(definition, quality: .incorrect, in: context)
            try PracticeService.recordDefinition(definition, quality: .perfectResponse, in: context)
        }
        let profile = try #require(try context.fetch(FetchDescriptor<UserProfile>()).first)
        #expect(profile.wordsKnownCount == 1)
        #expect(profile.definitionsMasteredCount == 2)
        #expect(profile.totalPoints == PointsCalculator.totalPotentialPoints(for: word))
    }

    @Test func upgradeMapsOnlyUnambiguousScoresAndDoesNotRepeat() throws {
        let store = try container()
        let context = store.mainContext
        let bird = Word(spelling: Spelling(text: "bird"), partOfSpeech: "noun")
        let play = Spelling(text: "play")
        let noun = Word(spelling: play, partOfSpeech: "noun")
        let verb = Word(spelling: play, partOfSpeech: "verb")
        for word in [bird, noun, verb] {
            word.learningID = ""
            context.insert(word)
            context.insert(UserLexiconEntry(wordID: "old-store", word: word))
        }
        let score = WordReadingMastery(wordID: "old-store", wordSpellingText: "bird", wordLetterCount: 4)
        let ambiguous = WordWritingMastery(wordID: "old-store", wordSpellingText: "play", wordLetterCount: 4)
        context.insert(score)
        context.insert(ambiguous)
        try context.save()
        try LearningIdentity.backfill(in: context)
        let key = bird.learningID
        try LearningIdentity.backfill(in: context)
        let entries = try context.fetch(FetchDescriptor<UserLexiconEntry>())
        #expect(Set(entries.map(\.wordID)).count == 3)
        #expect(entries.allSatisfy { $0.wordID == $0.word?.learningID })
        #expect(!key.isEmpty)
        #expect(bird.learningID == key)
        #expect(score.wordID == key)
        #expect(ambiguous.wordID == "old-store")
    }
}
