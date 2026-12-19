//
//  LearnTab.swift
//  Lexicon Lengthen
//
//  Created by Mike Schwab on 1/17/26.
//

import SwiftUI
import SwiftData

struct LearnTab: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \UserLexiconEntry.addedAt) private var entries: [UserLexiconEntry]
    @Query private var definitions: [DefinitionMastery]
    @Query private var pronunciations: [PronunciationMastery]
    @Query private var reading: [WordReadingMastery]
    @Query private var writing: [WordWritingMastery]

    @State private var session: ReviewSession?
    @State private var spellingWord: Word?
    @State private var showingBrowse = false
    @State private var starterFailed = false

    private var words: [Word] {
        var seen = Set<String>()
        return entries.compactMap(\.word).filter { seen.insert($0.learningID).inserted }
    }

    var body: some View {
        NavigationStack {
            let lexicon = words
            Group {
                if let first = lexicon.first {
                    TimelineView(.everyMinute) { _ in
                        dashboard(lexicon, first: first)
                    }
                } else {
                    ContentUnavailableView {
                        Label("Ready to practice?", systemImage: "books.vertical")
                    } description: {
                        Text("Try a few words with definitions and examples, or add your own in Dictionary.")
                    } actions: {
                        Button("Try Starter Words") {
                            do {
                                try StarterWords.add(to: modelContext)
                            } catch {
                                starterFailed = true
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.indigo)
                        .controlSize(.large)
                    }
                }
            }
            .navigationTitle("Learn")
            .toolbar {
                if !lexicon.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Browse", systemImage: "textformat.size") { showingBrowse = true }
                    }
                }
            }
        }
        .sheet(item: $session) { ReviewSessionView(session: $0) }
        .sheet(item: $spellingWord) { SpellingPracticeView(word: $0) }
        .sheet(isPresented: $showingBrowse) { WordBrowseView(words: words) }
        .alert("Couldn’t add starter words", isPresented: $starterFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Please try again.")
        }
    }

    private func dashboard(_ lexicon: [Word], first: Word) -> some View {
        let meanings = lexicon.flatMap { $0.definitions.sorted { $0.sortOrder < $1.sortOrder } }
        let queue = ReviewQueue(definitions: meanings, records: definitions)
        return List {
            Section {
                definitionReview(queue, first: first)
                    .padding(.vertical, 12)
                    .listRowBackground(Color.indigo.opacity(0.09))
            }

            Section("Practice") {
                Button {
                    let order = ReviewQueue.practiceOrder(
                        words: lexicon, attempts: reading.map { ($0.wordID, $0.lastReviewedAt) }
                    )
                    session = ReviewSession(reading: order)
                } label: {
                    practiceLabel("Practice Reading", icon: "book.fill", color: .teal)
                }
                Button {
                    spellingWord = ReviewQueue.practiceOrder(
                        words: lexicon, attempts: writing.map { ($0.wordID, $0.lastReviewedAt) }
                    ).first
                } label: {
                    practiceLabel("Practice Spelling", icon: "pencil.line", color: .indigo)
                }
                NavigationLink {
                    SentenceBuilderView()
                } label: {
                    practiceLabel("Build a Sentence", icon: "text.quote", color: .teal)
                }
            }

            progress(for: lexicon, studied: queue.studied)
        }
    }

    private func practiceLabel(_ title: LocalizedStringKey, icon: String, color: Color) -> some View {
        Label {
            Text(title)
                .foregroundStyle(.primary)
                .font(.body.weight(.medium))
        } icon: {
            Image(systemName: icon)
                .foregroundStyle(color)
        }
        .padding(.vertical, 5)
    }

    private func definitionReview(_ queue: ReviewQueue, first: Word) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Definitions", systemImage: "rectangle.stack.fill")
                .font(.headline)
                .foregroundStyle(.indigo)
            if !queue.round.isEmpty {
                let total = queue.dueCount + queue.newCount
                Text(total == 1 ? "1 card ready" : "\(total) cards ready")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                Group {
                    if total > queue.round.count {
                        Text("Practice \(queue.round.count) at a time, starting with any due cards.")
                    } else {
                        Text("Recall each meaning, then check your answer.")
                    }
                }
                .foregroundStyle(.secondary)
                Button {
                    session = ReviewSession(definitions: queue.round)
                } label: {
                    Text("Start Review Session")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(.indigo)
            } else if let next = queue.nextReview {
                Text("Next review")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                Text(next, format: .dateTime.month().day().hour().minute())
                    .foregroundStyle(.secondary)
            } else {
                Text("Add a definition to make your first flashcard.")
                NavigationLink {
                    WordDetailView(word: first)
                } label: {
                    Text("Open “\(first.spellingText)”")
                        .font(.headline)
                        .foregroundStyle(.indigo)
                }
            }
        }
    }

    private func progress(for lexicon: [Word], studied: [DefinitionMastery]) -> some View {
        let wordIDs = Set(lexicon.map(\.learningID))
        let pronunciationIDs = wordIDs.union(lexicon.flatMap(\.pronunciations).map(\.learningID))
        let practiced = pronunciations.filter { pronunciationIDs.contains($0.pronunciationID) && $0.practiceCount > 0 }
        let read = reading.filter { wordIDs.contains($0.wordID) }
        let spelled = writing.filter { wordIDs.contains($0.wordID) }

        return Section("Your progress") {
            LabeledContent("Reading", value: score(read.map { ($0.correctCount, $0.incorrectCount) }))
            LabeledContent("Spelling", value: score(spelled.map { ($0.correctCount, $0.incorrectCount) }))
            LabeledContent("Pronunciations Practiced", value: practiced.count.formatted())
            LabeledContent("Definitions Studied", value: studied.count.formatted())

            if !studied.isEmpty {
                let rate = SpacedRepetitionEngine.retentionRate(for: studied)
                LabeledContent("Retention Rate", value: rate.formatted(.percent.precision(.fractionLength(0))))
                DisclosureGroup("Mastery Distribution") {
                    let distribution = SpacedRepetitionEngine.masteryDistribution(for: studied)
                    ForEach(0...5, id: \.self) { level in
                        LabeledContent("Level \(level)", value: distribution[level, default: 0].formatted())
                    }
                }
            }
        }
    }

    private func score(_ attempts: [(Int, Int)]) -> String {
        let correct = attempts.reduce(0) { $0 + $1.0 }
        let total = correct + attempts.reduce(0) { $0 + $1.1 }
        return total == 0 ? "Not started" : "\(correct) of \(total) correct"
    }
}
