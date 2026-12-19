//
//  SentencesTab.swift
//  Lexicon Lengthen
//
//  Created by Mike Schwab on 1/17/26.
//

import SwiftUI
import SwiftData

struct SentencesTab: View {
    @Query(sort: \UserSentence.createdAt, order: .reverse) private var sentences: [UserSentence]
    @Query private var templates: [SentenceTemplate]

    @State private var selectedTemplateID = "all"

    private var filteredSentences: [UserSentence] {
        guard selectedTemplateID != "all" else { return sentences }
        return sentences.filter { ($0.templateID ?? "unspecified") == selectedTemplateID }
    }

    private var templateCounts: [String: Int] {
        Dictionary(grouping: sentences) { $0.templateID ?? "unspecified" }.mapValues(\.count)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        SentenceBuilderView()
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "text.badge.plus")
                                .font(.title2)
                                .foregroundStyle(.indigo)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Build a Sentence")
                                    .font(.system(.title3, design: .rounded, weight: .bold))
                                Text("Pick words from your lexicon and hear how they sound together.")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 8)
                    }
                    .accessibilityLabel("Build a Sentence")
                    .accessibilityIdentifier("buildSentence")
                }

                if sentences.isEmpty {
                    ContentUnavailableView {
                        Label("Your first sentence", systemImage: "text.quote")
                    } description: {
                        Text("Try a noun and a verb, like “The bird sings.” Saved sentences will appear here.")
                    }
                    .listRowBackground(Color.clear)
                } else {
                    Section("My Sentences (\(filteredSentences.count))") {
                        if templateCounts.count > 1 {
                            filter
                        }
                        ForEach(filteredSentences) { sentence in
                            NavigationLink {
                                SentenceDetailView(sentence: sentence)
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(sentence.sentenceText)
                                        .font(.system(.headline, design: .rounded))
                                    HStack {
                                        Text("\(sentence.sentenceText.split(whereSeparator: \.isWhitespace).count) words")
                                        Text("\(sentence.pointsEarned) pts")
                                            .foregroundStyle(.indigo)
                                        Spacer()
                                        Text(sentence.createdAt, style: .date)
                                    }
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                }
                                .padding(.vertical, 5)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Sentences")
            .onChange(of: sentences.count) {
                selectedTemplateID = "all"
            }
        }
    }

    private var filter: some View {
        let counts = templateCounts
        let ids = counts.keys.sorted { templateName(for: $0) < templateName(for: $1) }
        return Picker("Template", selection: $selectedTemplateID) {
            Text("All Sentences (\(sentences.count))").tag("all")
            ForEach(ids, id: \.self) { id in
                Text("\(templateName(for: id)) (\(counts[id] ?? 0))").tag(id)
            }
        }
        .pickerStyle(.menu)
    }

    private func templateName(for id: String) -> String {
        if id == "unspecified" { return "Unspecified" }
        if let pattern = SentencePattern.builtIns.first(where: { $0.id == id }) {
            return pattern.name
        }
        // Older saved sentences used one shared store identifier for every custom template.
        return templates.first { "template:\($0.learningID)" == id }?.structure ?? "Saved Template"
    }
}
