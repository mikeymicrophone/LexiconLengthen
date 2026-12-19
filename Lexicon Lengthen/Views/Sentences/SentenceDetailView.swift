//
//  SentenceDetailView.swift
//  Lexicon Lengthen
//
//  Created by Mike Schwab on 1/20/26.
//

import SwiftUI
import SwiftData
import AVFoundation
import Combine

struct SentenceDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var audioManager: AudioManager
    @Query private var lexiconEntries: [UserLexiconEntry]
    @Query private var linkedWords: [Word]

    let sentence: UserSentence

    @StateObject private var narrator = SentenceWordNarrator()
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

    private var tokens: [String] {
        sentence.sentenceText
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
    }

    private var highlightedSentence: Text {
        var result = AttributedString()
        for (index, token) in tokens.enumerated() {
            if index > 0 {
                result.append(AttributedString(" "))
            }
            var piece = AttributedString(token)
            if index == narrator.currentTokenIndex {
                piece.font = .system(.title2, design: .rounded, weight: .bold)
                piece.backgroundColor = .teal.opacity(0.25)
            }
            result.append(piece)
        }
        return Text(result)
    }

    var body: some View {
        List {
            Section {
                highlightedSentence
                    .font(.system(.title2, design: .rounded, weight: .medium))
                    .multilineTextAlignment(.leading)

                Button {
                    if narrator.isNarrating {
                        narrator.stop()
                    } else {
                        narrator.start(tokens: tokens, accent: audioManager.preferredAccent)
                    }
                } label: {
                    Label(
                        narrator.isNarrating ? "Stop Narration" : "Narrate Words",
                        systemImage: narrator.isNarrating ? "stop.circle.fill" : "speaker.wave.2.fill"
                    )
                }
                .buttonStyle(.bordered)
                .tint(.indigo)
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
            narrator.stop()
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

@MainActor
private final class SentenceWordNarrator: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    @Published var isNarrating = false
    @Published var currentTokenIndex: Int?

    private let synthesizer = AVSpeechSynthesizer()
    private var voice: AVSpeechSynthesisVoice?
    private var queue: [(index: Int, token: String)] = []

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func start(tokens: [String], accent: String?) {
        stop()
        voice = AVSpeechSynthesisVoice(language: accent ?? "en-US")
        queue = tokens.enumerated().compactMap { index, token in
            let cleaned = token.trimmingCharacters(in: CharacterSet.punctuationCharacters.union(.symbols))
            guard !cleaned.isEmpty else { return nil }
            return (index, cleaned)
        }
        guard !queue.isEmpty else { return }
        isNarrating = true
        speakNext()
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        queue.removeAll()
        currentTokenIndex = nil
        isNarrating = false
    }

    private func speakNext() {
        guard !queue.isEmpty else {
            isNarrating = false
            currentTokenIndex = nil
            return
        }

        let next = queue.removeFirst()
        currentTokenIndex = next.index

        let utterance = AVSpeechUtterance(string: next.token)
        utterance.voice = voice
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        utterance.postUtteranceDelay = 0.1
        synthesizer.speak(utterance)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            speakNext()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            isNarrating = false
            currentTokenIndex = nil
        }
    }
}
