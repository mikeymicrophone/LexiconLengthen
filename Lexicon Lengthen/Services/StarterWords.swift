import SwiftData

/// A small, offline set with enough variety to use every built-in sentence pattern.
enum StarterWords {
    private static let entries: [(text: String, part: String, meaning: String, example: String)] = [
        ("bird", "noun", "An animal with feathers, wings and a beak.", "A bird sings outside my window."),
        ("rabbit", "noun", "A small animal with long ears and strong back legs.", "The rabbit jumps over a log."),
        ("butterfly", "noun", "An insect with four large, colorful wings.", "A butterfly rests on a leaf."),
        ("river", "noun", "A large stream of water that flows across the land.", "The river winds through the forest."),
        ("sing", "verb", "To make music with your voice.", "We sing a song together."),
        ("jump", "verb", "To push off the ground and into the air.", "Can you jump over the puddle?"),
        ("fly", "verb", "To move through the air.", "The birds fly south for winter."),
        ("ripple", "verb", "To move in small waves.", "The breeze makes the water ripple."),
        ("bright", "adjective", "Giving off a lot of light or full of color.", "I found a bright yellow feather."),
        ("curious", "adjective", "Eager to find out about something.", "The curious rabbit peeks into a hole."),
        ("softly", "adverb", "In a quiet or gentle way.", "Rain falls softly on the leaves."),
        ("quickly", "adverb", "At a fast speed.", "The rabbit hops quickly into the grass.")
    ]

    static func add(to context: ModelContext) throws {
        let spellings = try context.fetch(FetchDescriptor<Spelling>())
        let existing = try context.fetch(FetchDescriptor<UserLexiconEntry>())
        let memberIDs = LexiconWordService.lexiconWordIDs(from: existing)
        for item in entries {
            let spelling = spellings.first { $0.textLowercase == item.text } ?? Spelling(text: item.text)
            if spelling.modelContext == nil { context.insert(spelling) }
            let word = spelling.words.first { $0.partOfSpeech.lowercased() == item.part }
                ?? Word(spelling: spelling, partOfSpeech: item.part, sourceType: "starter")
            if word.modelContext == nil { context.insert(word) }
            if word.definitions.isEmpty {
                context.insert(Definition(word: word, definitionText: item.meaning, exampleSentence: item.example))
            }
            if !memberIDs.contains(word.id) { context.insert(UserLexiconEntry(word: word)) }
        }
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}
