//
//  SentenceDraft.swift
//  Lexicon Lengthen
//

import Foundation
import SwiftData

struct SentencePattern: Identifiable {
    let id: String
    let name: String
    let text: String
    let slots: [String]
    let template: SentenceTemplate?

    init(_ template: SentenceTemplate) {
        id = "template:\(template.learningID)"
        name = template.structure
        text = template.templateText
        slots = template.partsOfSpeechRequired
        self.template = template
    }

    private init(_ name: String, _ text: String) {
        self.name = name
        self.text = text
        id = "builtin:" + name.lowercased().replacingOccurrences(of: " ", with: "-")
        slots = text.matches(of: #/\{([^}]+)\}/#).map { String($0.output.1) }
        template = nil
    }

    static let simple = SentencePattern("Subject Verb", "The {subject} {verb}.")
    static let builtIns = [
        simple,
        SentencePattern("Subject Verb Object", "The {subject} {verb} the {object}."),
        SentencePattern("Subject Verb Adverb", "The {subject} {verb} {adverb}."),
        SentencePattern("Adjective Subject Verb", "The {adjective} {subject} {verb}."),
        SentencePattern("Subject Verb Object Adverb", "The {subject} {verb} the {object} {adverb}."),
        SentencePattern("Adjective Subject Verb Object", "The {adjective} {subject} {verb} the {object}."),
        SentencePattern("Subject Verb Adjective", "The {subject} {verb} {adjective}."),
        SentencePattern("Subject Verb Adjective Object", "The {subject} {verb} the {adjective} {object}."),
        SentencePattern("Subject Verb Object Adjective", "The {subject} {verb} the {object} as {adjective}."),
        SentencePattern("Subject Verb Noun", "The {subject} {verb} a {noun}."),
        SentencePattern("Subject Verb Object Noun", "The {subject} {verb} the {object} near the {noun}."),
        SentencePattern("Subject Verb Object After Noun", "The {subject} {verb} the {object} after the {noun}."),
        SentencePattern("Subject Verb Object Before Noun", "The {subject} {verb} the {object} before the {noun}.")
    ]
}

struct SentenceDraft {
    let pattern: SentencePattern
    private(set) var words: [Word?]
    var selectedSlot: Int?

    init(pattern: SentencePattern = .simple) {
        self.pattern = pattern
        words = Array(repeating: nil, count: pattern.slots.count)
        selectedSlot = pattern.slots.indices.first
    }

    var isComplete: Bool {
        !words.isEmpty && words.allSatisfy { $0 != nil }
    }

    var displayWords: [String] {
        let subject = pattern.slots.firstIndex { $0.lowercased() == "subject" }
            ?? pattern.slots.firstIndex { ["noun", "pronoun"].contains($0.lowercased()) }
        return words.indices.map { index in
            guard let word = words[index] else { return "____" }
            if role(at: index) == "verb", let subject, let noun = words[subject] {
                return Self.present(verb: word.spellingText, subject: noun.spellingText)
            }
            return word.spellingText
        }
    }

    var preview: String {
        let parts = displayWords
        guard pattern.text.contains("{") else { return parts.joined(separator: " ") }
        var remaining = pattern.text[...]
        var result = ""
        for (index, part) in parts.enumerated() {
            guard let start = remaining.firstIndex(of: "{"),
                  let end = remaining[start...].firstIndex(of: "}") else { break }
            var prefix = remaining[..<start]
            if let word = words[index] {
                if prefix.lowercased().hasSuffix("the "),
                   ["pronoun", "proper noun"].contains(word.partOfSpeech.lowercased()) {
                    prefix = prefix.dropLast(4)
                } else if prefix.hasSuffix(" a "), let first = part.lowercased().first, "aeiou".contains(first) {
                    prefix = prefix.dropLast(2) + "an "
                }
            }
            result += prefix + part
            remaining = remaining[remaining.index(after: end)...]
        }
        result += remaining
        return result.prefix(1).uppercased() + result.dropFirst()
    }

    func role(at index: Int) -> String {
        let role = pattern.slots[index].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch role {
        case "subject", "object", "n": return "noun"
        case "v": return "verb"
        case "adj": return "adjective"
        case "adv": return "adverb"
        default: return role
        }
    }

    func accepts(_ word: Word, at index: Int) -> Bool {
        guard words.indices.contains(index), !word.spellingText.isEmpty else { return false }
        let tags = word.partOfSpeech.lowercased().split { !$0.isLetter }
        switch role(at: index) {
        case "noun": return tags.contains("noun") || tags.contains("n") || tags.contains("pronoun")
        case "verb": return tags.contains("verb") || tags.contains("v")
        case "adjective": return tags.contains("adjective") || tags.contains("adj")
        case "adverb": return tags.contains("adverb") || tags.contains("adv")
        default: return tags.contains(Substring(role(at: index)))
        }
    }

    @discardableResult
    mutating func assign(_ word: Word, to index: Int) -> Bool {
        guard accepts(word, at: index) else { return false }
        words[index] = word
        selectedSlot = words.indices.first { $0 > index && words[$0] == nil }
            ?? words.firstIndex(where: { $0 == nil })
        return true
    }

    mutating func clear(_ index: Int) {
        words[index] = nil
        selectedSlot = index
    }

    enum SaveResult: Equatable {
        case saved(Int)
        case alreadySaved
        case incomplete
    }

    func save(in context: ModelContext) throws -> SaveResult {
        guard isComplete else { return .incomplete }
        let text = preview
        let existing = FetchDescriptor<UserSentence>(predicate: #Predicate { $0.sentenceText == text })
        guard try context.fetchCount(existing) == 0 else { return .alreadySaved }

        let sentence = UserSentence(
            sentenceText: text,
            templateID: pattern.id,
            wordIDs: words.compactMap { $0?.learningID },
            wordSpellings: displayWords
        )
        let points = PointsCalculator.pointsForSentenceCreated(sentence: sentence) + (pattern.template?.pointsValue ?? 0)
        sentence.pointsEarned = points

        try PracticeService.save(in: context) { profile in
            context.insert(sentence)
            profile.recordSentenceCreated()
            profile.addPoints(points)
        }
        return .saved(points)
    }

    // The word bank contains English base forms, including phrasal verbs.
    static func present(verb: String, subject: String) -> String {
        var pieces = verb.split(separator: " ").map(String.init)
        guard let first = pieces.first else { return verb }
        let base = first.lowercased()
        let noun = subject.lowercased()
        let plural = ["you", "we", "they", "children", "people", "men", "women", "mice", "geese", "feet", "teeth"].contains(noun)
            || (noun.hasSuffix("s") && !["ss", "us", "is", "news"].contains(where: { noun.hasSuffix($0) }))
        let form: String
        if base == "be" {
            form = noun == "i" ? "am" : (plural ? "are" : "is")
        } else if noun == "i" || plural || ["can", "could", "must", "may", "might", "will", "would", "shall", "should"].contains(base) {
            return verb
        } else if let irregular = ["have": "has", "do": "does", "go": "goes"][base] {
            form = irregular
        } else if ["ch", "sh", "s", "x", "z"].contains(where: { base.hasSuffix($0) }) {
            form = base + "es"
        } else if base.hasSuffix("y"), let beforeY = base.dropLast().last, !"aeiou".contains(beforeY) {
            form = base.dropLast() + "ies"
        } else {
            form = base + "s"
        }
        if first == first.uppercased() {
            pieces[0] = form.uppercased()
        } else {
            pieces[0] = first.first?.isUppercase == true ? form.capitalized : form
        }
        return pieces.joined(separator: " ")
    }
}
