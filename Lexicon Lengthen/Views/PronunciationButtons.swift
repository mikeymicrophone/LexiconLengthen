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
            Label(title, systemImage: "speaker.wave.2.fill")
        }
        Button {
            audio.speakWord(text, slow: true, ipa: ipa)
        } label: {
            Label("Slow", systemImage: "tortoise.fill")
        }
        .labelStyle(.titleAndIcon)
        .buttonStyle(.bordered)
        .accessibilityHint("Play the same pronunciation more slowly.")
    }
}

struct WordVoicePicker: View {
    @EnvironmentObject private var audio: AudioManager

    var body: some View {
        Picker("Individual sounds", selection: $audio.wordVoice) {
            ForEach(WordVoice.allCases) { voice in
                Text(voice.name).tag(voice)
            }
        }
        .accessibilityIdentifier("word-voice")
    }
}
