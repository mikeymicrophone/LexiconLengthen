import Foundation
import SwiftData

/// Save the attempt, points and streak together, regardless of which screen started practice.
enum PracticeService {
    static func recordReading(_ word: Word, correct: Bool, in context: ModelContext) throws {
        let id = word.learningID
        let query = FetchDescriptor<WordReadingMastery>(predicate: #Predicate { $0.wordID == id })
        let record = try context.fetch(query).first ?? WordReadingMastery(
            wordID: id, wordSpellingText: word.spellingText, wordLetterCount: word.letterCount
        )
        try save(in: context) { profile in
            if record.modelContext == nil { context.insert(record) }
            record.recordAttempt(correct: correct)
            let earned = max(0, record.masteryLevel - record.pointsEarned)
            record.pointsEarned += earned
            profile.addPoints(earned)
        }
    }

    static func recordWriting(_ word: Word, correct: Bool, in context: ModelContext) throws {
        let id = word.learningID
        let query = FetchDescriptor<WordWritingMastery>(predicate: #Predicate { $0.wordID == id })
        let record = try context.fetch(query).first ?? WordWritingMastery(
            wordID: id, wordSpellingText: word.spellingText, wordLetterCount: word.letterCount
        )
        try save(in: context) { profile in
            if record.modelContext == nil { context.insert(record) }
            record.recordAttempt(correct: correct)
            let earned = max(0, record.masteryLevel - record.pointsEarned)
            record.pointsEarned += earned
            profile.addPoints(earned)
        }
    }

    static func recordPronunciation(_ word: Word, successful: Bool, in context: ModelContext) throws {
        let id = word.learningID
        let query = FetchDescriptor<PronunciationMastery>(predicate: #Predicate { $0.pronunciationID == id })
        let existing = try context.fetch(query).first
        try save(in: context) { profile in
            let record = existing ?? PronunciationMastery(
                pronunciationID: id, wordSpellingText: word.spellingText,
                accentDialectCode: profile.preferredAccentCode ?? "en-US"
            )
            if existing == nil { context.insert(record) }
            record.recordPractice(successful: successful)
            if record.isMastered && record.pointsEarned == 0 {
                record.pointsEarned = PointsCalculator.pointsForPronunciationMastered()
                profile.recordPronunciationMastered()
                profile.addPoints(record.pointsEarned)
            }
        }
    }

    static func recordDefinition(
        _ definition: Definition, quality: DefinitionMastery.ReviewQuality, in context: ModelContext
    ) throws {
        guard let word = definition.word else { return }
        let ids = word.definitions.map(\.learningID)
        let query = FetchDescriptor<DefinitionMastery>(predicate: #Predicate { ids.contains($0.definitionID) })
        let records = try context.fetch(query)
        var record = records.first { $0.definitionID == definition.learningID } ?? DefinitionMastery(
            definitionID: definition.learningID, wordSpellingText: word.spellingText,
            wordLetterCount: word.letterCount, definitionLength: definition.definitionLength
        )

        try save(in: context) { profile in
            if record.modelContext == nil { context.insert(record) }
            let wasKnown = records.contains { $0.pointsEarned >= PointsCalculator.pointsForDefinitionMastered(mastery: $0) }
            let previousPoints = record.pointsEarned
            SpacedRepetitionEngine.applyReview(to: &record, quality: quality)
            let earned = record.pointsEarned - previousPoints
            profile.addPoints(earned)
            if earned > 0 && record.isMastered {
                profile.recordDefinitionMastered()
                if !wasKnown {
                    profile.recordWordLearned()
                    profile.addPoints(PointsCalculator.pointsForWordKnown(word: word))
                }
            }
        }
    }

    static func save(in context: ModelContext, attempt: (UserProfile) -> Void) throws {
        let profile = try context.fetch(FetchDescriptor<UserProfile>()).first ?? UserProfile()
        if profile.modelContext == nil { context.insert(profile) }
        attempt(profile)
        profile.recordActivity()
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}
