import SwiftUI

struct PronunciationButtons: View {
    let text: String
    var ipa: String?
    var title: LocalizedStringKey = "Listen"

    @EnvironmentObject private var audio: AudioManager

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { buttons }
            VStack(spacing: 10) { buttons }
        }
    }

    @ViewBuilder private var buttons: some View {
        Button {
            audio.speakWord(text, ipa: ipa)
        } label: {
            Label {
                Text(title)
            } icon: {
                if audio.preparingWord {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "speaker.wave.2.fill")
                }
            }
        }
        Button("Slow", systemImage: "tortoise.fill") {
            audio.speakWord(text, slow: true, ipa: ipa)
        }
        .labelStyle(.titleAndIcon)
        .buttonStyle(.bordered)
        .accessibilityHint("Play the same pronunciation more slowly.")
    }
}

struct WordVoicePicker: View {
    @EnvironmentObject private var audio: AudioManager

    var body: some View {
        Picker("Word voice", selection: $audio.wordVoice) {
            ForEach(WordVoice.allCases) { voice in
                Text(voice.name).tag(voice)
            }
        }
        .accessibilityIdentifier("word-voice")
    }
}
