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
            SpeechLabel(title: title, image: "speaker.wave.2.fill", request: .word(slow: false))
        }
        Button {
            audio.speakWord(text, slow: true, ipa: ipa)
        } label: {
            SpeechLabel(title: "Slow", image: "tortoise.fill", request: .word(slow: true))
        }
        .labelStyle(.titleAndIcon)
        .buttonStyle(.bordered)
        .accessibilityHint("Play the same pronunciation more slowly.")
    }
}

struct SpeechLabel: View {
    let title: LocalizedStringKey
    let image: String
    let request: AudioManager.SpeechRequest

    @EnvironmentObject private var audio: AudioManager

    var body: some View {
        Label {
            Text(title)
        } icon: {
            if audio.preparing == request {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: image)
            }
        }
    }
}

struct WordVoicePicker: View {
    @EnvironmentObject private var audio: AudioManager

    var body: some View {
        Picker("Reading voice", selection: $audio.wordVoice) {
            ForEach(WordVoice.allCases) { voice in
                Text(voice.name).tag(voice)
            }
        }
        .accessibilityIdentifier("word-voice")
    }
}
