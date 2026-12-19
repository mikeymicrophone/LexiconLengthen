//
//  SentenceBuilderView.swift
//  Lexicon Lengthen
//
//  Created by Mike Schwab on 1/19/26.
//

import SwiftUI
import SwiftData

struct SentenceBuilderView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var audioManager: AudioManager
    @Query private var lexiconEntries: [UserLexiconEntry]
    @Query(sort: \SentenceTemplate.createdAt, order: .reverse) private var templates: [SentenceTemplate]

    @State private var draft = SentenceDraft()
    @State private var searchText = ""
    @State private var isSearching = false
    @State private var savedMessage: String?
    @State private var errorMessage: String?
    @ScaledMetric private var minimumWidth: CGFloat = 130

    private var patterns: [SentencePattern] {
        let custom = templates.filter { $0.isActive && $0.slotCount > 0 }.map { SentencePattern($0) }
        return SentencePattern.builtIns + custom
    }

    private func wordBank(for index: Int) -> [Word] {
        let words = lexiconEntries.compactMap(\.word)
        var choices = words
        if ["adjective", "adverb"].contains(draft.role(at: index)) {
            choices += words.flatMap { $0.lexemeGroup?.words ?? [] }
        }

        let search = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        var seen = Set<Word.ID>()
        return choices.filter { word in
            seen.insert(word.id).inserted && draft.accepts(word, at: index)
                && (search.isEmpty || word.spellingText.localizedCaseInsensitiveContains(search)
                    || word.partOfSpeech.localizedCaseInsensitiveContains(search))
        }.sorted { $0.spellingText.localizedStandardCompare($1.spellingText) == .orderedAscending }
    }

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    composition.id("composition")
                    slots
                    if let index = draft.selectedSlot {
                        bank(for: index)
                    } else {
                        completion
                    }
                }
                .frame(maxWidth: 540)
                .padding()
                .frame(maxWidth: .infinity)
            }
            .onChange(of: draft.selectedSlot) {
                scroll.scrollTo("composition", anchor: .top)
            }
        }
        .navigationTitle("Sentence Builder")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, isPresented: $isSearching, prompt: "Search the word bank")
        .onDisappear { audioManager.stopPlayback() }
        .alert("Couldn’t save changes", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var composition: some View {
        VStack(spacing: 16) {
            Menu {
                ForEach(patterns) { pattern in
                    Button {
                        if pattern.id != draft.pattern.id { start(pattern) }
                    } label: {
                        if draft.pattern.id == pattern.id {
                            Label(pattern.name, systemImage: "checkmark")
                        } else {
                            Text(pattern.name)
                        }
                    }
                }
            } label: {
                Label(draft.pattern.name, systemImage: "chevron.up.chevron.down")
                    .font(.subheadline.weight(.semibold))
            }
            .tint(.indigo)
            .accessibilityHint("Choose a sentence template")

            Text(draft.preview)
                .font(.system(.title, design: .rounded, weight: .bold))
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)

            if draft.isComplete {
                Button(audioManager.isPlaying ? "Stop" : "Narrate",
                       systemImage: audioManager.isPlaying ? "stop.circle.fill" : "speaker.wave.2.fill") {
                    if audioManager.isPlaying {
                        audioManager.stopPlayback()
                    } else {
                        audioManager.speakText(draft.preview)
                    }
                }
                .buttonStyle(.bordered)
                .tint(.indigo)
            } else {
                ProgressView(value: Double(draft.words.compactMap { $0 }.count), total: Double(draft.words.count))
                    .tint(.teal)
                    .accessibilityLabel("Sentence progress")
            }
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .background(.indigo.opacity(0.08), in: .rect(cornerRadius: 24))
    }

    private var slots: some View {
        let display = draft.displayWords
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: minimumWidth), spacing: 12)], spacing: 12) {
            ForEach(draft.words.indices, id: \.self) { index in
                let selected = draft.selectedSlot == index
                let name = draft.pattern.slots[index].capitalized
                let value = draft.words[index] == nil ? "Choose" : display[index]

                Button {
                    updateSelection(index)
                } label: {
                    VStack(spacing: 5) {
                        Text(name)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                        Text(value)
                            .font(.headline)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .padding(6)
                    .background(selected ? Color.teal.opacity(0.12) : Color.secondary.opacity(0.06),
                                in: .rect(cornerRadius: 16))
                    .overlay {
                        RoundedRectangle(cornerRadius: 16)
                            .strokeBorder(selected ? Color.teal : Color.secondary.opacity(0.2),
                                          lineWidth: selected ? 2 : 1)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(name)
                .accessibilityValue(value)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .dropDestination(for: String.self, isEnabled: true) { items, _ in
                    if let word = wordBank(for: index).first(where: { $0.learningID == items.first }) {
                        choose(word, for: index)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func bank(for index: Int) -> some View {
        let choices = wordBank(for: index)
        let role = draft.role(at: index)
        let article = ["adjective", "adverb"].contains(role) ? "an" : "a"

        HStack {
            Text("Choose \(article) \(role)")
                .font(.system(.title3, design: .rounded, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if draft.words[index] != nil {
                Button("Clear") {
                    draft.clear(index)
                    savedMessage = nil
                    updateSelection(index)
                }
                .buttonStyle(.bordered)
            }
        }

        if choices.isEmpty {
            VStack(spacing: 12) {
                if !searchText.isEmpty {
                    Text("No matching words.")
                    Button("Clear Search") { clearSearch() }
                } else {
                    Text("Add \(article) \(role) in Dictionary or try the starter words.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                    Button("Try Starter Words", systemImage: "plus.circle") {
                        do {
                            try StarterWords.add(to: modelContext)
                        } catch {
                            errorMessage = "Couldn’t add starter words. \(error.localizedDescription)"
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.indigo)
                }
            }
            .frame(maxWidth: .infinity)
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: minimumWidth), spacing: 12)], spacing: 12) {
                ForEach(choices) { word in
                    Button {
                        choose(word, for: index)
                    } label: {
                        Text(word.spellingText)
                            .font(.system(.headline, design: .rounded))
                            .frame(maxWidth: .infinity, minHeight: 34)
                    }
                    .buttonStyle(.bordered)
                    .tint(.indigo)
                    .accessibilityHint("Use as the \(draft.pattern.slots[index])")
                    .draggable(word.learningID)
                }
            }
        }
    }

    private var completion: some View {
        VStack(spacing: 14) {
            if let savedMessage {
                Label(savedMessage, systemImage: "checkmark.circle.fill")
                    .font(.headline)
                    .foregroundStyle(.teal)
                Button("New Sentence", systemImage: "plus") {
                    start(draft.pattern)
                }
                .buttonStyle(.bordered)
            } else {
                Button("Save Sentence", systemImage: "tray.and.arrow.down") {
                    saveSentence()
                }
                .accessibilityIdentifier("saveSentence")
                .buttonStyle(.borderedProminent)
            }
            Text("Tap a word above to replace it.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .controlSize(.large)
        .tint(.indigo)
        .frame(maxWidth: .infinity)
    }

    private func clearSearch() {
        isSearching = false
        searchText = ""
    }

    private func start(_ pattern: SentencePattern) {
        audioManager.stopPlayback()
        draft = SentenceDraft(pattern: pattern)
        savedMessage = nil
        clearSearch()
    }

    private func updateSelection(_ index: Int) {
        audioManager.stopPlayback()
        draft.selectedSlot = index
        clearSearch()
    }

    private func choose(_ word: Word, for index: Int) {
        guard draft.assign(word, to: index) else { return }
        audioManager.stopPlayback()
        savedMessage = nil
        clearSearch()
    }

    private func saveSentence() {
        guard savedMessage == nil else { return }
        do {
            switch try draft.save(in: modelContext) {
            case .saved(let points):
                savedMessage = "Saved · +\(points) points"
            case .alreadySaved:
                savedMessage = "Already in My Sentences"
            case .incomplete:
                break
            }
        } catch {
            errorMessage = "Your sentence is still here. \(error.localizedDescription)"
        }
    }
}
