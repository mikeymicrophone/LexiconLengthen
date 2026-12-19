import SwiftUI
import SwiftData

/// Freeze the cards when starting a session so saving an answer can't reorder the round.
struct ReviewSession: Identifiable {
    struct Card: Identifiable {
        let word: Word
        let definition: Definition?
        var id: String { definition?.learningID ?? word.learningID }
    }

    let id = UUID()
    let cards: [Card]

    init(definitions: [Definition]) {
        cards = definitions.compactMap { definition in
            definition.word.map { Card(word: $0, definition: definition) }
        }
    }

    init(reading words: [Word]) {
        cards = words.prefix(ReviewQueue.roundSize).map { Card(word: $0, definition: nil) }
    }
}

struct ReviewSessionView: View {
    let session: ReviewSession
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var audioManager: AudioManager
    @State private var index = 0
    @State private var revealed = false
    @State private var missed: [ReviewSession.Card] = []
    @State private var saveFailed = false

    private var isReading: Bool { session.cards.first?.definition == nil }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    ProgressView(value: Double(index), total: Double(session.cards.count))
                        .tint(.teal)
                        .accessibilityLabel("Session progress")

                    if index < session.cards.count {
                        flashcard(session.cards[index])
                            .id(index)
                    } else {
                        summary
                    }
                }
                .frame(maxWidth: 540)
                .padding()
                .frame(maxWidth: .infinity)
            }
            .navigationTitle(isReading ? "Reading" : "Definition Review")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .onDisappear { audioManager.stopPlayback() }
        .alert("Couldn’t save this answer", isPresented: $saveFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your card is still here. Please try again.")
        }
    }

    @ViewBuilder
    private func flashcard(_ card: ReviewSession.Card) -> some View {
        Text("Card \(index + 1) of \(session.cards.count)")
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)

        VStack(spacing: 16) {
            Text(isReading ? "Read the word aloud." : "What does this word mean?")
                .foregroundStyle(.secondary)
            Text(card.word.spellingText)
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            Text(card.word.partOfSpeech)
                .foregroundStyle(.secondary)
            Button("Listen", systemImage: "speaker.wave.2") {
                audioManager.speakText(card.word.spellingText, ipa: card.word.pronunciations.first?.ipaTranscription)
            }
            .buttonStyle(.bordered)
            .tint(.indigo)

            if let definition = card.definition, revealed {
                Divider()
                Text(definition.definitionText)
                    .font(.title3.weight(.medium))
                if let example = definition.exampleSentence, !example.isEmpty {
                    Text(example)
                        .italic()
                        .foregroundStyle(.secondary)
                }
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(24)
        .background(.indigo.opacity(0.08), in: .rect(cornerRadius: 24))

        if isReading || revealed {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) { grades(card) }
                VStack(spacing: 12) { grades(card) }
            }
            .controlSize(.large)
        } else {
            Button("Show Definition") { revealed = true }
                .buttonStyle(.borderedProminent)
                .tint(.indigo)
                .controlSize(.large)
        }
    }

    @ViewBuilder
    private func grades(_ card: ReviewSession.Card) -> some View {
        Button("Missed", systemImage: "arrow.counterclockwise") { grade(card, correct: false) }
            .buttonStyle(.bordered)
            .tint(.indigo)
        Button("Got It", systemImage: "checkmark") { grade(card, correct: true) }
            .buttonStyle(.borderedProminent)
            .tint(.indigo)
    }

    private var summary: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.seal.fill")
                .font(.largeTitle)
                .foregroundStyle(.teal)
                .accessibilityHidden(true)
            Text("Round complete")
                .font(.system(.title, design: .rounded, weight: .bold))
            Text("\(session.cards.count - missed.count) of \(session.cards.count) correct")
                .font(.title3)
            if !isReading {
                Text("You’ll see these definitions again when they’re due.")
                    .foregroundStyle(.secondary)
            }
            Button("Done") { dismiss() }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(.indigo)
            if !missed.isEmpty {
                Divider()
                Text("Take another look")
                    .font(.headline)
                ForEach(missed) { card in
                    VStack(spacing: 6) {
                        Button(card.word.spellingText, systemImage: "speaker.wave.2") {
                            audioManager.speakText(card.word.spellingText, ipa: card.word.pronunciations.first?.ipaTranscription)
                        }
                        .font(.headline)
                        if let definition = card.definition {
                            Text(definition.definitionText)
                        }
                    }
                }
            }
        }
        .multilineTextAlignment(.center)
    }

    private func grade(_ card: ReviewSession.Card, correct: Bool) {
        do {
            if let definition = card.definition {
                try PracticeService.recordDefinition(
                    definition, quality: correct ? .perfectResponse : .incorrect, in: modelContext
                )
            } else {
                try PracticeService.recordReading(card.word, correct: correct, in: modelContext)
            }
            audioManager.stopPlayback()
            if !correct { missed.append(card) }
            revealed = false
            index += 1
        } catch {
            saveFailed = true
        }
    }
}
