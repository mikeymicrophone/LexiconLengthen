import SwiftData

enum LexiconWordService {
    static func lexiconWordIDs(from entries: [UserLexiconEntry]) -> Set<Word.ID> {
        Set(entries.compactMap { $0.word?.id })
    }

    static func isInLexicon(_ word: Word, entries: [UserLexiconEntry]) -> Bool {
        entries.contains { $0.word?.id == word.id }
    }

    static func removeFromLexicon(_ word: Word, entries: [UserLexiconEntry], in context: ModelContext) throws {
        try context.transaction {
            removeMembership(of: word, from: entries, in: context)
        }
    }

    static func deleteWord(_ word: Word, entries: [UserLexiconEntry], in context: ModelContext) throws {
        try context.transaction {
            removeMembership(of: word, from: entries, in: context)
            context.delete(word)
        }
    }

    static func addToLexicon(_ word: Word, entries: [UserLexiconEntry], in context: ModelContext) throws {
        guard !isInLexicon(word, entries: entries) else { return }
        try context.transaction {
            context.insert(UserLexiconEntry(word: word))
        }
    }

    private static func removeMembership(of word: Word, from entries: [UserLexiconEntry], in context: ModelContext) {
        // Older entries can share the same wordID. Only the relationship is authoritative.
        for entry in entries where entry.word?.id == word.id {
            context.delete(entry)
        }
    }
}
