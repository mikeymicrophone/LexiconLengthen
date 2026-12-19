//
//  SentenceDetailView.swift
//  Lexicon Lengthen
//
//  Created by Mike Schwab on 1/20/26.
//

import SwiftUI
import SwiftData

struct SentenceDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var audioManager: AudioManager
    @Query private var lexiconEntries: [UserLexiconEntry]
    @Query private var linkedWords: [Word]

    let sentence: UserSentence

    @State private var suggestions: [SuggestedWord] = []
    @State private var isLoadingSuggestions = false
    @State private var statusMessage: String?

    init(sentence: UserSentence) {
        self.sentence = sentence
        let ids = sentence.wordIDs.filter { !$0.isEmpty }
        _linkedWords = Query(filter: #Predicate<Word> { ids.contains($0.learningID) })
    }

    private var wordsInOrder: [Word] {
        let ids = sentence.wordIDs
        return linkedWords.sorted {
            (ids.firstIndex(of: $0.learningID) ?? ids.count) < (ids.firstIndex(of: $1.learningID) ?? ids.count)
        }
    }

    var body: some View {
        List {
            Section {
                SentencePlayback(text: sentence.sentenceText)
            }

            if !linkedWords.isEmpty {
                Section("Words in this sentence") {
                    ForEach(wordsInOrder) { word in
                        NavigationLink {
                            WordDetailView(word: word)
                        } label: {
                            LabeledContent(word.spellingText, value: word.partOfSpeech)
                        }
                    }
                }
            }

            Section("Suggestions") {
                Button {
                    suggestWords()
                } label: {
                    if isLoadingSuggestions {
                        Label("Suggesting...", systemImage: "sparkles")
                    } else {
                        Label("Suggest 10 Words", systemImage: "sparkles")
                    }
                }
                .disabled(isLoadingSuggestions)

                if let statusMessage {
                    Text(statusMessage)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if suggestions.isEmpty && !isLoadingSuggestions && statusMessage == nil {
                    Text("Apple Intelligence can suggest more words for sentences like this one.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(suggestions) { suggestion in
                        HStack(alignment: .top, spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(suggestion.word.spellingText)
                                    .font(.headline)
                                Text(suggestion.word.partOfSpeech)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                if !suggestion.definition.isEmpty {
                                    Text(suggestion.definition)
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                            }

                            Spacer()

                            if isInLexicon(suggestion.word) {
                                Text("In Lexicon")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            } else {
                                Button("Add") {
                                    addToLexicon(suggestion.word)
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
        .navigationTitle("Sentence")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            audioManager.stopPlayback()
        }
    }

    private func suggestWords() {
        guard !isLoadingSuggestions else { return }
        isLoadingSuggestions = true
        statusMessage = nil

        Task {
            let results = await SentenceWordSuggestionService.suggestWords(for: sentence.sentenceText)
            do {
                try applySuggestions(results)
            } catch {
                modelContext.rollback()
                statusMessage = "Couldn’t save the suggestions. \(error.localizedDescription)"
            }
            isLoadingSuggestions = false
        }
    }

    private func applySuggestions(_ results: [SentenceWordSuggestion]) throws {
        guard !results.isEmpty else {
            statusMessage = "No suggestions this time. Check that Apple Intelligence is available and try again."
            return
        }
        var created: [SuggestedWord] = []
        var seen = Set(try modelContext.fetch(FetchDescriptor<Spelling>()).map(\.textLowercase))

        for result in results {
            let text = result.word.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty, seen.insert(text.lowercased()).inserted else { continue }
            let pos = result.partOfSpeech.trimmingCharacters(in: .whitespacesAndNewlines)
            let definition = result.definition.trimmingCharacters(in: .whitespacesAndNewlines)
            let spelling = Spelling(text: text)
            modelContext.insert(spelling)
            let word = Word(
                spelling: spelling,
                partOfSpeech: pos.isEmpty ? "noun" : pos,
                sourceType: "sentence-suggestion"
            )
            modelContext.insert(word)
            if !definition.isEmpty {
                modelContext.insert(Definition(word: word, definitionText: definition))
            }
            created.append(SuggestedWord(word: word, definition: definition))
        }

        guard !created.isEmpty else {
            statusMessage = "The suggested words are already on your device."
            return
        }
        try modelContext.save()
        suggestions = created
        statusMessage = created.count == 1 ? "Added one word to your device." : "Added \(created.count) words to your device."
    }

    private func isInLexicon(_ word: Word) -> Bool {
        LexiconWordService.isInLexicon(word, entries: lexiconEntries)
    }

    private func addToLexicon(_ word: Word) {
        do {
            try LexiconWordService.addToLexicon(word, entries: lexiconEntries, in: modelContext)
        } catch {
            modelContext.rollback()
            statusMessage = error.localizedDescription
        }
    }
}

private struct SuggestedWord: Identifiable {
    let word: Word
    let definition: String

    var id: Word.ID {
        word.id
    }
}
