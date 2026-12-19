import SwiftUI
import SwiftData

struct SpellingPracticeView: View {
    let word: Word

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var audioManager: AudioManager
    @FocusState private var typing: Bool
    @State private var attempt = ""
    @State private var isCorrect: Bool?
    @State private var errorMessage: String?

    private var answer: String { attempt.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Button {
                        audioManager.speakText(word.spellingText)
                    } label: {
                        Label("Play Word", systemImage: "speaker.wave.2.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    VStack(spacing: 4) {
                        Text("Spell the word you hear")
                            .font(.system(.title2, design: .rounded, weight: .bold))
                        Text("\(word.letterCount) letters · \(word.partOfSpeech)")
                            .foregroundStyle(.secondary)
                    }
                    TextField("Type the spelling", text: $attempt)
                        .font(.title2)
                        .multilineTextAlignment(.center)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .textFieldStyle(.roundedBorder)
                        .focused($typing)
                        .disabled(isCorrect != nil)
                        .submitLabel(.done)
                        .onSubmit(evaluateAttempt)

                    if let isCorrect {
                        Label(isCorrect ? "Nice work!" : "The spelling is \(word.spellingText).",
                              systemImage: isCorrect ? "checkmark.circle.fill" : "lightbulb.fill")
                            .font(.headline)
                            .foregroundStyle(isCorrect ? .teal : .primary)
                        if !isCorrect {
                            Button("Try Again") {
                                attempt = ""
                                self.isCorrect = nil
                                typing = true
                            }
                            .buttonStyle(.bordered)
                        }
                    } else {
                        Button("Check", action: evaluateAttempt)
                            .buttonStyle(.bordered)
                            .disabled(answer.isEmpty)
                    }
                    if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
                }
                .frame(maxWidth: 440)
                .padding()
                .frame(maxWidth: .infinity)
            }
            .navigationTitle("Spelling")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .onAppear { typing = true }
            .onDisappear { audioManager.stopPlayback() }
        }
    }

    private func evaluateAttempt() {
        guard isCorrect == nil, !answer.isEmpty else { return }
        let correct = answer.caseInsensitiveCompare(word.spellingText) == .orderedSame
        do {
            try PracticeService.recordWriting(word, correct: correct, in: modelContext)
            isCorrect = correct
            typing = false
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
