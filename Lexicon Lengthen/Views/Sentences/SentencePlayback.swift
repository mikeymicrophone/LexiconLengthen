import SwiftUI

struct SentencePlayback: View {
    @EnvironmentObject private var audio: AudioManager
    let text: String
    var isDraft = false

    private var highlightedText: Text {
        guard let index = audio.activeSegment else { return Text(text) }
        let words = text.split(whereSeparator: \.isWhitespace)
        guard words.indices.contains(index) else { return Text(text) }
        let word = words[index]
        var result = AttributedString(text[..<word.startIndex])
        var active = AttributedString(word)
        active.backgroundColor = .teal.opacity(0.25)
        active.underlineStyle = .single
        result.append(active)
        result.append(AttributedString(text[word.endIndex...]))
        return Text(result)
    }

    var body: some View {
        VStack(alignment: isDraft ? .center : .leading, spacing: 12) {
            highlightedText
                .font(.system(isDraft ? .title : .title2, design: .rounded, weight: isDraft ? .bold : .medium))
                .multilineTextAlignment(isDraft ? .center : .leading)
                .accessibilityAddTraits(isDraft ? .isHeader : [])

            ViewThatFits(in: .horizontal) {
                HStack { controls }
                VStack(alignment: isDraft ? .center : .leading) { controls }
            }
            .buttonStyle(.bordered)
            .tint(.indigo)

            if audio.usesUSAccent {
                WordVoicePicker()
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .font(.subheadline)
                if audio.usingSystemSpeech && audio.wordVoice != .system {
                    Text("Using the system voice for this sentence.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder private var controls: some View {
        if audio.isPlaying {
            Button(isDraft ? "Stop" : "Stop Narration", systemImage: "stop.circle.fill") {
                audio.stopPlayback()
            }
            if audio.preparing == .sentence(text) {
                ProgressView().accessibilityLabel("Preparing narration")
            }
        } else {
            Button(isDraft ? "Narrate" : "Narrate Words", systemImage: "speaker.wave.2.fill") {
                audio.speakSentence(text)
            }
            Button("Slow", systemImage: "tortoise.fill") {
                audio.speakSentence(text, slow: true)
            }
        }
    }
}
