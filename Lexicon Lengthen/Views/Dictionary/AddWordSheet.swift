//
//  AddWordSheet.swift
//  Lexicon Lengthen
//
//  Created by Mike Schwab on 1/18/26.
//

import SwiftUI
import SwiftData

struct AddWordSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let existingSpellings: [Spelling]
    let onSave: (Word) -> Void

    @Query private var entries: [UserLexiconEntry]
    @State private var errorMessage: String?
    @State private var spellingText = ""
    @State private var partOfSpeech = ""
    @State private var definitionText = ""
    @State private var pronunciationText = ""
    @State private var suggestedPartOfSpeech = "noun"
    @State private var suggestedPronunciation: String?
    @State private var fallbackIPA: String?
    @State private var lookupTask: Task<Void, Never>?

    private var trimmedSpelling: String {
        spellingText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedPartOfSpeech: String {
        partOfSpeech.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedDefinition: String {
        definitionText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedPronunciation: String {
        pronunciationText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSave: Bool {
        !trimmedSpelling.isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Word") {
                    TextField("Spelling", text: $spellingText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    LabeledContent("Part of speech") {
                        HStack {
                            TextField("Part of Speech", text: $partOfSpeech, prompt: Text(suggestedPartOfSpeech))
                                .multilineTextAlignment(.trailing)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                            Menu("Choose part of speech", systemImage: "chevron.up.chevron.down") {
                                ForEach(["noun", "verb", "adjective", "adverb", "pronoun", "preposition", "conjunction", "interjection"], id: \.self) { part in
                                    Button(part) { partOfSpeech = part }
                                }
                            }
                            .labelStyle(.iconOnly)
                        }
                    }
                }

                Section("Meaning") {
                    TextField("Optional definition", text: $definitionText, axis: .vertical)
                        .lineLimit(2...5)
                }

                Section("Pronunciation") {
                    if let suggestedPronunciation {
                        Text(suggestedPronunciation).font(.title3)
                    }
                    TextField("Custom IPA (optional)", text: $pronunciationText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }
            .navigationTitle("Add Word")
            .alert("Couldn’t add word", isPresented: Binding(
                get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
            )) { } message: { Text(errorMessage ?? "") }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        saveWord()
                    }
                    .disabled(!canSave)
                }
            }
            .onChange(of: spellingText) { _, _ in
                scheduleLookup()
            }
            .onDisappear {
                lookupTask?.cancel()
            }
        }
    }

    private func saveWord() {
        let spellingText = trimmedSpelling
        let partOfSpeech = trimmedPartOfSpeech.isEmpty ? suggestedPartOfSpeech : trimmedPartOfSpeech
        guard !spellingText.isEmpty, !partOfSpeech.isEmpty else { return }

        let spelling = existingSpellings.first(where: {
            $0.textLowercase == spellingText.lowercased()
        }) ?? Spelling(text: spellingText)

        if spelling.modelContext == nil {
            modelContext.insert(spelling)
        }

        let word = spelling.words.first { $0.partOfSpeech.caseInsensitiveCompare(partOfSpeech) == .orderedSame }
            ?? Word(spelling: spelling, partOfSpeech: partOfSpeech)
        if word.modelContext == nil { modelContext.insert(word) }
        if !LexiconWordService.isInLexicon(word, entries: entries) {
            modelContext.insert(UserLexiconEntry(word: word))
        }

        if !trimmedDefinition.isEmpty, !word.definitions.contains(where: { $0.definitionText == trimmedDefinition }) {
            let definition = Definition(word: word, definitionText: trimmedDefinition, sortOrder: word.definitions.count)
            modelContext.insert(definition)
        }

        if let ipa = trimmedPronunciation.isEmpty ? fallbackIPA : trimmedPronunciation,
           !word.pronunciations.contains(where: { $0.ipaTranscription == ipa }) {
            let entry = Pronunciation(word: word, ipaTranscription: ipa)
            modelContext.insert(entry)
        }

        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            errorMessage = error.localizedDescription
            return
        }
        onSave(word)
        dismiss()

        Task {
            await LexemeGroupDiscoveryService.discoverRelatedForms(for: word, in: modelContext)
        }
    }

    private func scheduleLookup() {
        lookupTask?.cancel()

        let spelling = trimmedSpelling
        suggestedPartOfSpeech = "noun"
        suggestedPronunciation = nil
        fallbackIPA = nil
        guard !spelling.isEmpty else { return }

        lookupTask = Task {
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            let local = await PhoneticService.shared.lookup(spelling)
            guard !Task.isCancelled else { return }
            if !local.isEmpty {
                suggestedPronunciation = local.map { "/\($0.ipa)/" }.joined(separator: "  ")
            }
            let suggestion = await PartOfSpeechResolver.shared.lookup(for: spelling)
            guard !Task.isCancelled else { return }
            suggestedPartOfSpeech = suggestion.partOfSpeech ?? "noun"
            if local.isEmpty {
                fallbackIPA = suggestion.ipa
                suggestedPronunciation = suggestion.ipa
            }
        }
    }
}
