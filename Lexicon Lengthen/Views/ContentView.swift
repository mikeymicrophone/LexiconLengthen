//
//  ContentView.swift
//  Lexicon Lengthen
//
//  Created by Mike Schwab on 1/17/26.
//

import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var audioManager: AudioManager
    @State private var ready = false
    @State private var setupError: String?

    var body: some View {
        Group {
            if ready {
                TabView {
                    Tab("Dictionary", systemImage: "book") { DictionaryTab() }
                    Tab("Learn", systemImage: "brain.head.profile") { LearnTab() }
                    Tab("Sentences", systemImage: "text.quote") { SentencesTab() }
                    Tab("Profile", systemImage: "person.circle") { ProfileTab() }
                }
            } else if let setupError {
                ContentUnavailableView {
                    Label("Couldn’t open your lexicon", systemImage: "book.closed")
                } description: {
                    Text(setupError)
                } actions: {
                    Button("Try Again", action: prepareLibrary)
                }
            } else {
                ProgressView()
            }
        }
        .task { prepareLibrary() }
        .task(id: scenePhase) {
            if scenePhase == .active { await audioManager.monitorVoices() }
        }
    }

    private func prepareLibrary() {
        do {
            try LearningIdentity.backfill(in: modelContext)
            if let profile = try modelContext.fetch(FetchDescriptor<UserProfile>()).first {
                audioManager.preferredAccent = profile.preferredAccentCode
            } else {
                modelContext.insert(UserProfile())
                try modelContext.save()
            }
            ready = true
        } catch {
            modelContext.rollback()
            setupError = error.localizedDescription
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [
            Language.self,
            Spelling.self,
            Word.self,
            LexemeGroup.self,
            Definition.self,
            AccentDialect.self,
            Pronunciation.self,
            Topic.self,
            WordTopic.self,
            SentenceTemplate.self,
            UserProfile.self,
            DefinitionMastery.self,
            PronunciationMastery.self,
            WordReadingMastery.self,
            WordWritingMastery.self,
            UserLexiconEntry.self,
            UserSentence.self,
            UserTopicPreference.self,
            UserSubmission.self,
            AISuggestion.self
        ], inMemory: true)
        .environmentObject(AudioManager())
}
