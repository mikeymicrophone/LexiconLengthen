import Foundation

/// Only words in the current lexicon are eligible. Keep each meaning on its own schedule.
struct ReviewQueue {
    static let roundSize = 5

    let studied: [DefinitionMastery]
    let dueCount: Int
    let newCount: Int
    let nextReview: Date?
    let round: [Definition]

    init(definitions: [Definition], records: [DefinitionMastery]) {
        let byID = Dictionary(definitions.map { ($0.learningID, $0) }, uniquingKeysWith: { first, _ in first })
        let active = records.filter { byID[$0.definitionID] != nil }
        let seen = Set(active.map(\.definitionID))
        let unseen = definitions.filter { !seen.contains($0.learningID) }
        let due = SpacedRepetitionEngine.itemsDueForReview(from: active, limit: .max)

        studied = active.filter { $0.lastReviewedAt != nil }
        dueCount = due.count
        newCount = unseen.count
        nextReview = active.compactMap(\.nextReviewAt).min()
        round = Array((due.compactMap { byID[$0.definitionID] } + unseen).prefix(Self.roundSize))
    }

    /// Rotate through every word before repeating a word in the same skill.
    static func practiceOrder(words: [Word], attempts: [(String, Date?)]) -> [Word] {
        let dates = Dictionary(attempts.compactMap { id, date in
            date.map { (id, $0) }
        }, uniquingKeysWith: max)
        return words.sorted {
            dates[$0.learningID, default: .distantPast] < dates[$1.learningID, default: .distantPast]
        }
    }
}
