import SwiftUI
import SwiftData

struct ProfileTab: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var audioManager: AudioManager
    @Query private var profiles: [UserProfile]
    @Query private var entries: [UserLexiconEntry]
    @Query private var reading: [WordReadingMastery]
    @Query private var writing: [WordWritingMastery]
    @Query private var speaking: [PronunciationMastery]
    @State private var editingName = false
    @State private var name = ""
    @State private var saveFailed = false

    var body: some View {
        NavigationStack {
            List {
                if let profile = profiles.first {
                    overview(profile)
                    progress(profile)
                    settings(profile)
                }
            }
            .navigationTitle("Profile")
            .alert("Couldn’t save your settings", isPresented: $saveFailed) {}
            .onDisappear { audioManager.stopPlayback() }
        }
    }

    private func overview(_ profile: UserProfile) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(profile.displayName ?? "Vocabulary Builder")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                    Spacer()
                    Button("Edit name", systemImage: "pencil") {
                        name = profile.displayName ?? ""
                        editingName = true
                    }
                    .buttonStyle(.borderless)
                    .labelStyle(.iconOnly)
                }
                HStack {
                    Label("Level \(profile.totalPoints / 1000 + 1)", systemImage: "star.fill")
                        .foregroundStyle(.indigo)
                    Spacer()
                    Text("\(profile.totalPoints) points").bold()
                }
                ProgressView(value: Double(profile.totalPoints % 1000), total: 1000)
                    .tint(.teal)
                    .accessibilityLabel("Progress to next level")
                Text("\(1000 - profile.totalPoints % 1000) points to the next level")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 10)
            .listRowBackground(Color.indigo.opacity(0.09))
        }
        .alert("Your name", isPresented: $editingName) {
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                profile.displayName = trimmed.isEmpty ? nil : trimmed
                saveSettings(profile)
            }
        }
    }

    private func progress(_ profile: UserProfile) -> some View {
        let ids = Set(entries.compactMap { $0.word?.learningID })
        let reads = reading.filter { ids.contains($0.wordID) }.reduce(0) { $0 + $1.correctCount + $1.incorrectCount }
        let spells = writing.filter { ids.contains($0.wordID) }.reduce(0) { $0 + $1.correctCount + $1.incorrectCount }
        let spoken = speaking.filter { ids.contains($0.pronunciationID) }.reduce(0) { $0 + $1.practiceCount }

        return Group {
            Section("Your lexicon") {
                LabeledContent("Words", value: ids.count.formatted())
                LabeledContent("Reading attempts", value: reads.formatted())
                LabeledContent("Spelling attempts", value: spells.formatted())
                LabeledContent("Pronunciation attempts", value: spoken.formatted())
            }
            Section("Achievements") {
                LabeledContent("Words Known", value: profile.wordsKnownCount.formatted())
                LabeledContent("Definitions Mastered", value: profile.definitionsMasteredCount.formatted())
                LabeledContent("Pronunciations Mastered", value: profile.pronunciationsMasteredCount.formatted())
                LabeledContent("Sentences Created", value: profile.sentencesCreatedCount.formatted())
                LabeledContent("Current streak", value: days(profile.activeStreak))
                LabeledContent("Longest streak", value: days(profile.longestStreak))
            }
        }
    }

    private func days(_ count: Int) -> String { count == 1 ? "1 day" : "\(count) days" }

    @ViewBuilder private func settings(_ profile: UserProfile) -> some View {
        Section {
            Picker("Accent", selection: Binding(
                get: { profile.preferredAccentCode ?? "en-US" },
                set: { accent in
                    audioManager.stopPlayback()
                    profile.preferredAccentCode = accent
                    saveSettings(profile)
                }
            )) {
                Text("United States").tag("en-US")
                Text("United Kingdom").tag("en-GB")
                Text("Australia").tag("en-AU")
                Text("Ireland").tag("en-IE")
                Text("South Africa").tag("en-ZA")
            }
            .accessibilityIdentifier("speech-accent")
            if audioManager.usesUSAccent {
                WordVoicePicker()
            }
            Picker("System voice", selection: $audioManager.selectedVoiceID) {
                Text("Automatic").tag(String?.none)
                ForEach(audioManager.englishVoices) { voice in
                    Text(voice.label).tag(Optional(voice.id))
                }
            }
            .accessibilityIdentifier("speech-voice")
            PronunciationButtons(text: "butterfly", title: "Preview Voice")
                .buttonStyle(.bordered)
                .controlSize(.large)
        } header: {
            Text("Speech")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                if audioManager.usesUSAccent {
                    Text("Heart and Michael pronounce US English words on this device. Try “butterfly” at both speeds.")
                    Text("The system voice reads definitions, sentences, syllables, and words without a phonetic entry.")
                } else {
                    Text("The system voice reads words and definitions in your accent. The sound guide uses US English.")
                }
                if audioManager.selectedVoiceID == nil, let voice = audioManager.englishVoices.first {
                    Text("Automatic selects \(voice.label).")
                }
            }
        }
        Section {
            NavigationLink("Pronunciation dictionary credits") {
                ScrollView {
                    Text(dictionaryCredits).font(.footnote).padding().textSelection(.enabled)
                }
                .navigationTitle("Dictionary credits")
                .navigationBarTitleDisplayMode(.inline)
            }
            NavigationLink("AI voice credits") {
                List {
                    Text("Heart and Michael use Kokoro by hexgrad, with the ONNX Community model and Microsoft ONNX Runtime.")
                    if let url = URL(string: "https://huggingface.co/onnx-community/Kokoro-82M-v1.0-ONNX") {
                        Link("Kokoro 82M v1.0", destination: url)
                    }
                    license("Kokoro · Apache 2.0", file: "kokoro-license")
                    license("ONNX Runtime", file: "onnxruntime-license")
                    license("Third-party notices", file: "onnxruntime-third-party-notices")
                }
                .navigationTitle("AI voice credits")
            }
        }
    }

    private func license(_ title: String, file: String) -> some View {
        NavigationLink(title) {
            ScrollView {
                if let url = Bundle.main.url(forResource: file, withExtension: "txt"),
                   let text = try? String(contentsOf: url, encoding: .utf8) {
                    Text(verbatim: text).font(.footnote).padding().textSelection(.enabled)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var dictionaryCredits: String {
        guard let url = Bundle.main.url(forResource: "cmudict-license", withExtension: "txt"),
              let notice = try? String(contentsOf: url, encoding: .utf8) else {
            return "Carnegie Mellon University Pronouncing Dictionary"
        }
        return notice
    }

    private func saveSettings(_ profile: UserProfile) {
        do {
            profile.updatedAt = Date()
            try modelContext.save()
            audioManager.preferredAccent = profile.preferredAccentCode
        } catch {
            modelContext.rollback()
            saveFailed = true
        }
    }
}
