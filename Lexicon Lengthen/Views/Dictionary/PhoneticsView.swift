import SwiftUI

/// One pronunciation at a time, so alternate readings never get mixed into a single word.
struct PhoneticsView: View {
    let word: Word

    @EnvironmentObject private var audio: AudioManager
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    @State private var readings: [PhoneticBreakdown]?
    @State private var selected: PhoneticBreakdown?
    @State private var isDictionaryReading = true
    @State private var selectedSound: Int?

    private var languageCode: String { isDictionaryReading ? "en-US" : "en" }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let readings, let reading = selected ?? readings.first {
                guide(for: reading, readings: readings)
            } else if readings == nil {
                ProgressView("Finding sounds…")
            }
        }
        .task(id: word.spellingText) {
            selected = nil
            selectedSound = nil
            readings = nil
            let spelling = word.spellingText
            let dictionary = await PhoneticService.shared.lookup(spelling)
            guard !Task.isCancelled else { return }
            isDictionaryReading = !dictionary.isEmpty
            readings = isDictionaryReading ? dictionary : word.pronunciations.compactMap { pronunciation in
                guard let ipa = pronunciation.ipaTranscription else { return nil }
                return PhoneticBreakdown(word: spelling, ipa: ipa)
            }
        }
    }

    private func guide(for reading: PhoneticBreakdown, readings: [PhoneticBreakdown]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("How to say it")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if isDictionaryReading && audio.usesUSAccent {
                    WordVoicePicker()
                        .pickerStyle(.menu)
                        .labelsHidden()
                        .font(.subheadline)
                } else {
                    Text(isDictionaryReading ? "US English" : "Saved IPA")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            playback(for: reading, readings: readings)
            if reading.syllables.count > 1 {
                syllables(for: reading)
            }
            sounds(for: reading)
        }
        .padding()
        .background(.indigo.opacity(0.06), in: .rect(cornerRadius: 18))
    }

    private func playback(for reading: PhoneticBreakdown, readings: [PhoneticBreakdown]) -> some View {
        HStack {
            Button {
                audio.speakWord(word.spellingText, languageCode: languageCode, slow: true, reading: reading)
            } label: {
                Label("/\(reading.ipa)/", systemImage: "speaker.wave.2.fill")
                    .font(.title3)
                    .frame(minHeight: 44)
            }
            .tint(.indigo)
            .accessibilityLabel("Hear \(word.spellingText)")
            .accessibilityValue("IPA \(reading.ipa)")
            .accessibilityHint("Play this pronunciation slowly.")

            if readings.count > 1 {
                Spacer()
                Picker("Pronunciation", selection: $selected) {
                    ForEach(readings.indices, id: \.self) { index in
                        Text("Option \(index + 1)").tag(index == 0 ? nil : Optional(readings[index]))
                    }
                }
                .pickerStyle(.menu)
                .onChange(of: selected) {
                    selectedSound = nil
                    audio.stopPlayback()
                }
            }
        }
    }

    private func syllables(for reading: PhoneticBreakdown) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(reading.syllables.count) syllables")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button {
                    selectedSound = nil
                    audio.speakSyllables(reading, languageCode: languageCode)
                } label: {
                    SpeechLabel(title: "By syllable", image: "play.fill", request: .syllables(nil))
                }
                .font(.subheadline.weight(.medium))
                .frame(minHeight: 44)
                .tint(.indigo)
                .accessibilityHint("Hear each syllable in order with a pause in between.")
            }
            FlowLayout {
                ForEach(reading.syllables.indices, id: \.self) { index in
                    let syllable = reading.syllables[index]
                    let text = syllable.letters ?? syllable.ipa
                    let playing = audio.activeSegment == index || audio.preparing == .syllables(index)
                    Button {
                        selectedSound = nil
                        audio.speakSyllables(reading, only: index, languageCode: languageCode)
                    } label: {
                        Text(text)
                            .font(.system(.title3, design: .rounded))
                            .bold(syllable.isStressed)
                            .underline(syllable.isStressed)
                            .padding(.horizontal, 12)
                            .frame(minWidth: 44, minHeight: 44)
                            .background(.indigo.opacity(syllable.isStressed ? 0.18 : 0.08), in: .rect(cornerRadius: 12))
                            .overlay {
                                if playing {
                                    RoundedRectangle(cornerRadius: 12).stroke(.indigo, lineWidth: 3)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Syllable \(index + 1), \(text)")
                    .accessibilityValue(syllable.isStressed ? "Stressed" : "")
                }
            }
            if reading.syllables.contains(where: \.isStressed) {
                Text("Say the underlined part a little louder.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func sounds(for reading: PhoneticBreakdown) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(reading.sounds.count == 1 ? "1 sound" : "\(reading.sounds.count) sounds")
                .font(.subheadline.weight(.semibold))
            FlowLayout(spacing: reading.sounds.count >= 7 ? 3 : 6) {
                ForEach(reading.sounds.indices, id: \.self) { index in
                    let sound = reading.sounds[index]
                    Button {
                        selectedSound = index
                        audio.speakPhoneme(sound, languageCode: languageCode)
                    } label: {
                        VStack(spacing: 2) {
                            if let letters = sound.letters {
                                Text(letters)
                                    .font(.system(.headline, design: .rounded))
                            }
                            Text("/\(sound.ipa)/")
                                .font(sound.letters == nil ? .headline : .subheadline)
                            if differentiateWithoutColor {
                                Text(sound.kind.rawValue)
                                    .font(.caption)
                            }
                        }
                        .padding(6)
                        .frame(minWidth: 44, minHeight: 44)
                        .background(sound.kind.color.opacity(0.15), in: .rect(cornerRadius: 10))
                        .overlay(alignment: .bottom) {
                            Capsule().fill(sound.kind.color).frame(width: 18, height: 3)
                        }
                        .overlay {
                            if selectedSound == index {
                                RoundedRectangle(cornerRadius: 10).stroke(sound.kind.color, lineWidth: 2)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Sound \(index + 1), \(sound.description)")
                    .accessibilityAddTraits(selectedSound == index ? .isSelected : [])
                }
            }
            if let selectedSound, reading.sounds.indices.contains(selectedSound) {
                Text(reading.sounds[selectedSound].description)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Text("Tap a sound to hear it.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private extension PhoneticBreakdown.Sound {
    var description: String {
        let help = example.map { " as in “\($0)”" } ?? ""
        return "/\(ipa)/\(help) · \(kind.rawValue)"
    }
}

private extension PhoneticBreakdown.Sound.Kind {
    var color: Color {
        switch self {
        case .vowel: .orange
        case .voiced: .indigo
        case .unvoiced: .teal
        }
    }
}
