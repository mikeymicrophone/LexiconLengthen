//
//  WordBrowseView.swift
//  Lexicon Lengthen
//
//  Created by Mike Schwab on 1/18/26.
//

import SwiftUI

struct WordBrowseView: View {
    let words: [Word]
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var audioManager: AudioManager

    @State private var useRandomOrder = false
    @State private var useUppercase = false
    @State private var randomOrder: [Word] = []
    @State private var currentWordID: String?

    init(words: [Word]) {
        self.words = words.sorted {
            let order = $0.spellingText.localizedCaseInsensitiveCompare($1.spellingText)
            if order != .orderedSame { return order == .orderedAscending }
            return $0.partOfSpeech.localizedCaseInsensitiveCompare($1.partOfSpeech) == .orderedAscending
        }
    }

    private var activeOrder: [Word] {
        useRandomOrder && !randomOrder.isEmpty ? randomOrder : words
    }

    private var currentIndex: Int {
        activeOrder.firstIndex { $0.learningID == currentWordID } ?? 0
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if !activeOrder.isEmpty {
                    let word = activeOrder[currentIndex]
                    VStack(spacing: 24) {
                        Text("\(currentIndex + 1) of \(activeOrder.count)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        VStack(spacing: 16) {
                            Text(useUppercase ? word.spellingText.uppercased() : word.spellingText.lowercased())
                                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                                .multilineTextAlignment(.center)
                            Text(word.partOfSpeech)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Button("Listen", systemImage: "speaker.wave.2") {
                                audioManager.speakText(word.spellingText, ipa: word.pronunciations.first?.ipaTranscription)
                            }
                            .buttonStyle(.bordered)
                            NavigationLink("Word Details") {
                                WordDetailView(word: word)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(24)
                        .background(.indigo.opacity(0.08), in: .rect(cornerRadius: 24))

                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 16) { controls }
                            VStack(spacing: 12) { controls }
                        }
                        .controlSize(.large)
                        .disabled(activeOrder.count < 2)

                        Picker("Order", selection: $useRandomOrder) {
                            Text("In Order").tag(false)
                            Text("Random").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: useRandomOrder) { _, random in
                            if random {
                                randomOrder = [word] + words.filter { $0.learningID != word.learningID }.shuffled()
                            }
                            currentWordID = word.learningID
                        }

                        Button(useUppercase ? "Lowercase" : "Uppercase") {
                            useUppercase.toggle()
                        }
                        .buttonStyle(.bordered)
                    }
                    .tint(.indigo)
                    .frame(maxWidth: 540)
                    .padding()
                    .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("Browse Words")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onDisappear { audioManager.stopPlayback() }
        }
    }

    @ViewBuilder
    private var controls: some View {
        Button("Previous", systemImage: "chevron.left") { move(by: -1) }
            .buttonStyle(.bordered)
        Button("Next", systemImage: "chevron.right") { move(by: 1) }
            .buttonStyle(.borderedProminent)
    }

    private func move(by step: Int) {
        audioManager.stopPlayback()
        let index = (currentIndex + step + activeOrder.count) % activeOrder.count
        currentWordID = activeOrder[index].learningID
    }
}
