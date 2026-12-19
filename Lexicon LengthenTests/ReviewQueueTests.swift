import Foundation
import Testing
@testable import Lexicon_Lengthen

@MainActor
struct ReviewQueueTests {
    @Test func dueDefinitionsComeBeforeNewOnesAndRemovedWordsStayOut() {
        let word = Word(spelling: Spelling(text: "bank"), partOfSpeech: "noun")
        let river = Definition(word: word, definitionText: "The land beside a river.")
        let money = Definition(word: word, definitionText: "A place to keep money.")
        let unseen = Definition(word: word, definitionText: "A pile of snow.")
        let tomorrow = Date.now.addingTimeInterval(86_400)
        let saved = record(for: money, next: tomorrow)
        let due = record(for: river, next: .distantPast)
        let removed = record(for: Definition(definitionText: "A word outside the lexicon."), next: .distantPast)

        let queue = ReviewQueue(definitions: [unseen, money, river], records: [removed, saved, due])

        #expect(queue.dueCount == 1)
        #expect(queue.newCount == 1)
        #expect(queue.studied.count == 2)
        #expect(queue.round.map(\.learningID) == [river.learningID, unseen.learningID])
    }

    @Test func reviewSchedulesTheNextSessionWithoutChangingTheOpenRound() {
        let word = Word(spelling: Spelling(text: "owl"), partOfSpeech: "noun")
        let meaning = Definition(word: word, definitionText: "A bird that often hunts at night.")
        let session = ReviewSession(definitions: [meaning])
        var mastery = record(for: meaning, next: .distantPast)
        SpacedRepetitionEngine.applyReview(to: &mastery, quality: .incorrect)
        let queue = ReviewQueue(definitions: [meaning], records: [mastery])

        #expect(session.cards.count == 1)
        #expect(queue.round.isEmpty)
        #expect(queue.nextReview == mastery.nextReviewAt)
        #expect(mastery.isDueForReview == false)
    }

    @Test func newRoundsStayShortAndCoverUnpracticedWordsFirst() {
        let words = ["owl", "fox", "rabbit", "tiger", "bear", "deer"].map {
            Word(spelling: Spelling(text: $0), partOfSpeech: "noun")
        }
        let meanings = words.map { Definition(word: $0, definitionText: "An animal.") }
        let queue = ReviewQueue(definitions: meanings, records: [])
        #expect(queue.newCount == words.count)
        #expect(queue.round.count == ReviewQueue.roundSize)
        #expect(queue.studied.isEmpty)

        let practice = ReviewQueue.practiceOrder(
            words: words,
            attempts: [(words[0].learningID, .now), (words[1].learningID, .now.addingTimeInterval(-60))]
        )
        #expect(practice.map(\.spellingText) == ["rabbit", "tiger", "bear", "deer", "fox", "owl"])
        #expect(ReviewSession(reading: practice).cards.count == ReviewQueue.roundSize)
    }

    private func record(for meaning: Definition, next: Date) -> DefinitionMastery {
        let result = DefinitionMastery(
            definitionID: meaning.learningID,
            wordSpellingText: meaning.word?.spellingText ?? "",
            wordLetterCount: meaning.word?.letterCount ?? 0,
            definitionLength: meaning.definitionLength
        )
        result.lastReviewedAt = .now
        result.nextReviewAt = next
        return result
    }
}
