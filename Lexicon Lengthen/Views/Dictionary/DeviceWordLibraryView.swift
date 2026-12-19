//
//  DeviceWordLibraryView.swift
//  Lexicon Lengthen
//
//  Created by Mike Schwab on 1/19/26.
//

import SwiftUI
import SwiftData

struct DeviceWordLibraryView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Query private var words: [Word]
    @Query private var lexiconEntries: [UserLexiconEntry]

    @State private var showOnlyNotInLexicon = true
    @State private var searchText = ""
    @State private var statusMessage: String?

    private var lexiconIDs: Set<Word.ID> {
        Set(lexiconEntries.compactMap { $0.word?.id })
    }

    private var filteredWords: [Word] {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let members = lexiconIDs
        return words
            .filter { word in
                let matchesSearch = trimmed.isEmpty ||
                word.spellingText.localizedCaseInsensitiveContains(trimmed) ||
                word.partOfSpeech.localizedCaseInsensitiveContains(trimmed)
                let matchesLexicon = !showOnlyNotInLexicon || !members.contains(word.id)
                return matchesSearch && matchesLexicon
            }
            .sorted {
                let left = $0.spellingText.localizedCaseInsensitiveCompare($1.spellingText)
                if left != .orderedSame {
                    return left == .orderedAscending
                }
                let right = $0.partOfSpeech.localizedCaseInsensitiveCompare($1.partOfSpeech)
                return right == .orderedAscending
            }
    }

    var body: some View {
        NavigationStack {
            List {
                if searchText.isEmpty || statusMessage != nil {
                    Section {
                        Button("Try Starter Words", systemImage: "leaf.fill") {
                            do {
                                try StarterWords.add(to: modelContext)
                                statusMessage = "All 12 starter words are in your dictionary."
                            } catch {
                                statusMessage = error.localizedDescription
                            }
                        }
                    } footer: {
                        Text(statusMessage ?? "Add 12 nature words with definitions and examples.")
                    }
                }
                let results = filteredWords
                let members = lexiconIDs
                if results.isEmpty {
                    if !searchText.isEmpty {
                        ContentUnavailableView.search(text: searchText)
                    } else if !words.isEmpty {
                        ContentUnavailableView("All words added", systemImage: "checkmark.circle",
                            description: Text("Turn off the filter to see your full library."))
                    }
                } else {
                    ForEach(results) { word in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(word.spellingText)
                                    .font(.headline)
                                Text(word.partOfSpeech)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if members.contains(word.id) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                            } else {
                                Button("Add") {
                                    addToLexicon(word)
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Word Library")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
            .safeAreaInset(edge: .top) {
                VStack(spacing: 8) {
                    Toggle("Only show words not in my lexicon", isOn: $showOnlyNotInLexicon)
                        .padding(.horizontal)
                    Divider()
                }
                .background(.ultraThinMaterial)
            }
            .searchable(text: $searchText, prompt: "Search words")
        }
    }

    private func addToLexicon(_ word: Word) {
        do {
            statusMessage = nil
            try LexiconWordService.addToLexicon(word, entries: lexiconEntries, in: modelContext)
        } catch {
            modelContext.rollback()
            statusMessage = error.localizedDescription
        }
    }
}
