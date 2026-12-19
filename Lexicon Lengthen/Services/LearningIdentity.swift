import Foundation
import SwiftData

enum LearningIdentity {
    /// The original app stored the ID of the entire database on every entry.
    /// SwiftData gives pre-upgrade rows an empty key during lightweight migration.
    static func backfill(in context: ModelContext) throws {
        let words = try context.fetch(FetchDescriptor<Word>(predicate: #Predicate { $0.learningID == "" }))
        for word in words {
            word.learningID = UUID().uuidString
        }
        for definition in try context.fetch(FetchDescriptor<Definition>(predicate: #Predicate { $0.learningID == "" })) {
            definition.learningID = UUID().uuidString
        }
        for pronunciation in try context.fetch(FetchDescriptor<Pronunciation>(predicate: #Predicate { $0.learningID == "" })) {
            pronunciation.learningID = UUID().uuidString
        }
        for template in try context.fetch(FetchDescriptor<SentenceTemplate>(predicate: #Predicate { $0.learningID == "" })) {
            template.learningID = UUID().uuidString
        }

        if !words.isEmpty {
            for entry in try context.fetch(FetchDescriptor<UserLexiconEntry>()) {
                if let word = entry.word { entry.wordID = word.learningID }
            }

            // A legacy record only remembers its original spelling. Keep ambiguous
            // records intact without assigning the same score to multiple senses.
            let bySpelling = Dictionary(grouping: words) { $0.spellingText.lowercased() }
            let keys = bySpelling.compactMapValues { $0.count == 1 ? $0.first?.learningID : nil }
            for record in try context.fetch(FetchDescriptor<WordReadingMastery>()) {
                if let key = keys[record.wordSpellingText.lowercased()] { record.wordID = key }
            }
            for record in try context.fetch(FetchDescriptor<WordWritingMastery>()) {
                if let key = keys[record.wordSpellingText.lowercased()] { record.wordID = key }
            }
        }
        if context.hasChanges { try context.save() }
    }
}
