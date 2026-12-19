import SwiftUI
import SwiftData

struct WordDetailView: View {
    let word: Word
    @EnvironmentObject private var audioManager: AudioManager
    @Environment(\.modelContext) private var modelContext
    @Query private var reading: [WordReadingMastery]
    @Query private var writing: [WordWritingMastery]
    @Query private var speaking: [PronunciationMastery]

    @State private var showingSpellingPractice = false
    @State private var addingDefinition = false
    @State private var definitionText = ""
    @State private var example = ""
    @State private var isFetchingDefinition = false
    @State private var errorMessage: String?

    init(word: Word) {
        self.word = word
        let id = word.learningID
        _reading = Query(filter: #Predicate { $0.wordID == id })
        _writing = Query(filter: #Predicate { $0.wordID == id })
        _speaking = Query(filter: #Predicate { $0.pronunciationID == id })
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        wordHeading
                        Spacer()
                        wordPlayback.fixedSize(horizontal: true, vertical: false)
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        wordHeading
                        wordPlayback
                    }
                }
                if let etymology = word.etymology {
                    Text(etymology).font(.subheadline).foregroundStyle(.secondary)
                }

                definitions
                PhoneticsView(word: word)
                savedPronunciations

                Button {
                    audioManager.stopPlayback()
                    showingSpellingPractice = true
                } label: {
                    Label("Practice Spelling", systemImage: "pencil.line")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                practice
                if !word.topics.isEmpty {
                    Text("Topics").font(.headline)
                    FlowLayout {
                        ForEach(word.topics) { topic in
                            Label(topic.name, systemImage: topic.iconName)
                                .padding(8)
                                .background(.quaternary, in: .capsule)
                        }
                    }
                }
            }
            .frame(maxWidth: 590)
            .padding(20)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Word Detail")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if audioManager.isPlaying {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Stop", systemImage: "stop.fill") { audioManager.stopPlayback() }
                }
            }
        }
        .onDisappear { audioManager.stopPlayback() }
        .sheet(isPresented: $showingSpellingPractice) { SpellingPracticeView(word: word) }
        .alert("Add Definition", isPresented: $addingDefinition) {
            TextField("Meaning", text: $definitionText)
            TextField("Example sentence (optional)", text: $example)
            Button("Cancel", role: .cancel) { }
            Button("Save") {
                addDefinition(definitionText, example: example)
            }
            .disabled(definitionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .alert("Couldn’t complete this action", isPresented: Binding(
            get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
        )) { } message: { Text(errorMessage ?? "") }
        .task(id: isFetchingDefinition) {
            guard isFetchingDefinition else { return }
            let suggestion = await DefinitionSuggestionService.suggestDefinition(
                word: word.spellingText, partOfSpeech: word.partOfSpeech
            )
            isFetchingDefinition = false
            guard !Task.isCancelled, word.modelContext != nil, word.definitions.isEmpty else { return }
            if let suggestion {
                addDefinition(suggestion.definition, example: suggestion.example)
            } else {
                errorMessage = "Apple Intelligence couldn’t suggest a definition. You can add your own meaning and example."
            }
        }
    }

    private var wordHeading: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(word.spellingText)
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
            Text(word.partOfSpeech)
                .font(.headline)
                .foregroundStyle(.tint)
        }
    }

    private var wordPlayback: some View {
        PronunciationButtons(text: word.spellingText, ipa: word.pronunciations.first?.ipaTranscription, title: "Speak word")
            .labelStyle(.iconOnly)
            .buttonStyle(.bordered)
            .controlSize(.large)
    }

    private var definitions: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(word.definitions.sorted { $0.sortOrder < $1.sortOrder }) { definition in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(definition.definitionText).font(.title3)
                        Spacer()
                        speechButton("Speak definition", text: definition.definitionText)
                    }
                    if let sentence = definition.exampleSentence, !sentence.isEmpty {
                        HStack {
                            Text(sentence).italic().foregroundStyle(.secondary)
                            Spacer()
                            speechButton("Speak example sentence", text: sentence)
                        }
                    }
                    if definition.register != "neutral" || definition.domain != nil {
                        Text([definition.register, definition.domain].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption)
                    }
                }
            }
            if word.definitions.isEmpty {
                Text("Add a meaning to practice this word in Learn.")
                    .foregroundStyle(.secondary)
            }
            FlowLayout(spacing: 12) {
                Button("Add Definition", systemImage: "plus") {
                    definitionText = ""
                    example = ""
                    addingDefinition = true
                }
                if word.definitions.isEmpty {
                    Button(isFetchingDefinition ? "Generating…" : "Generate Definition", systemImage: "sparkles") {
                        isFetchingDefinition = true
                    }
                    .disabled(isFetchingDefinition)
                }
            }
            .font(.subheadline.weight(.medium))
        }
    }

    private func speechButton(_ title: LocalizedStringKey, text: String) -> some View {
        Button {
            audioManager.speakSentence(text, highlightWords: false)
        } label: {
            SpeechLabel(title: title, image: "speaker.wave.2", request: .sentence(text))
        }
        .labelStyle(.iconOnly)
        .frame(minWidth: 44, minHeight: 44)
    }

    @ViewBuilder private var savedPronunciations: some View {
        if !word.pronunciations.isEmpty {
            DisclosureGroup("Saved pronunciations") {
                ForEach(word.pronunciations) { pronunciation in
                    Button {
                        perform { try audioManager.play(pronunciation: pronunciation) }
                    } label: {
                        Label([pronunciation.accentDialect?.name, pronunciation.ipaTranscription,
                               pronunciation.respelling, pronunciation.ttsOptimizedText]
                            .compactMap { $0 }.joined(separator: " · "), systemImage: "speaker.wave.2")
                    }
                    .frame(minHeight: 44)
                }
            }
        }
    }

    private var practice: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Self-check")
                .font(.system(.title2, design: .rounded, weight: .bold))
            Text("Try each skill, then mark how it went.")
                .foregroundStyle(.secondary)
            check("Pronunciation", level: speaking.first?.masteryLevelDescription ?? "Not Practiced",
                  details: "\(speaking.first?.practiceCount ?? 0) attempts") { success in
                try PracticeService.recordPronunciation(word, successful: success, in: modelContext)
            }
            Divider()
            check("Reading", level: reading.first?.masteryLevelDescription ?? "Not Started",
                  details: "\(reading.first?.correctCount ?? 0) correct • \(reading.first?.incorrectCount ?? 0) missed") { success in
                try PracticeService.recordReading(word, correct: success, in: modelContext)
            }
            Divider()
            check("Writing", level: writing.first?.masteryLevelDescription ?? "Not Started",
                  details: "\(writing.first?.correctCount ?? 0) correct • \(writing.first?.incorrectCount ?? 0) missed") { success in
                try PracticeService.recordWriting(word, correct: success, in: modelContext)
            }
        }
    }

    private func check(_ title: String, level: String, details: String,
                       record: @escaping (Bool) throws -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            Text("\(level) · \(details)").font(.subheadline).foregroundStyle(.secondary)
            FlowLayout {
                Button("Correct", systemImage: "checkmark") { perform { try record(true) } }
                    .accessibilityLabel("\(title) correct")
                Button("Missed", systemImage: "arrow.counterclockwise") { perform { try record(false) } }
                    .accessibilityLabel("\(title) missed")
            }
            .buttonStyle(.bordered)
        }
    }

    private func addDefinition(_ text: String, example: String?) {
        let meaning = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let sentence = example?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !meaning.isEmpty, !word.definitions.contains(where: { $0.definitionText == meaning }) else { return }
        let definition = Definition(word: word, definitionText: meaning,
                                    exampleSentence: sentence.isEmpty ? nil : sentence, sortOrder: word.definitions.count)
        modelContext.insert(definition)
        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            errorMessage = error.localizedDescription
        }
    }

    private func perform(_ action: () throws -> Void) {
        do { try action() } catch { errorMessage = error.localizedDescription }
    }
}
