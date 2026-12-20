//
//  AudioManager.swift
//  Lexicon Lengthen
//
//  Created by Mike Schwab on 1/17/26.
//

import Foundation
import AVFoundation
import Combine

/// Manages audio playback and recording for pronunciations.
@MainActor
final class AudioManager: NSObject, ObservableObject {

    enum SpeechRequest: Equatable {
        case word(slow: Bool)
        case phoneme
        case syllables(Int?)
        case sentence(String)
    }

    // MARK: - Published Properties

    @Published var isPlaying = false
    @Published var isRecording = false
    @Published var playbackProgress: Double = 0
    @Published var recordingDuration: TimeInterval = 0
    @Published var preferredAccent: String?
    @Published private(set) var activeSegment: Int?
    @Published private(set) var preparing: SpeechRequest?
    @Published var wordVoice: WordVoice {
        didSet {
            stopPlayback()
            defaults.set(wordVoice.rawValue, forKey: Self.wordVoiceKey)
        }
    }
    @Published private var installedVoices: [String: [SpeechVoice]] = [:]
    @Published private var voiceIDs: [String: String]

    // MARK: - Private Properties

    private var audioPlayer: AVAudioPlayer?
    private var audioRecorder: AVAudioRecorder?
    private var speechSynthesizer: AVSpeechSynthesizer?
    private var syllableCount = 0
    private var segmentStarts: [TimeInterval] = []
    private var systemWordStarts: [Int] = []
    private var synthesis: Task<Void, Never>?
    private var progressTimer: Timer?
    private let defaults: UserDefaults
    private static let voicesKey = "selectedSpeechVoices"
    private static let wordVoiceKey = "usWordVoice"

    // MARK: - Initialization

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        wordVoice = defaults.string(forKey: Self.wordVoiceKey).flatMap(WordVoice.init) ?? .heart
        voiceIDs = defaults.dictionary(forKey: Self.voicesKey) as? [String: String] ?? [:]
        super.init()
    }

    // MARK: - Audio Session Configuration

    /// Configures the audio session for playback and recording
    func configureAudioSession() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP])
        try session.setActive(true)
    }

    // MARK: - Playback

    /// Plays audio from data
    func play(data: Data) throws {
        stopPlayback()
        try startPlayer(AVAudioPlayer(data: data))
        startProgressTracking()
    }

    private func startPlayer(_ player: AVAudioPlayer) throws {
        player.delegate = self
        guard player.play() else { throw AudioManagerError.cannotPlay }
        audioPlayer = player
        isPlaying = true
    }

    /// Plays audio from a URL
    func play(url: URL) throws {
        stopPlayback()
        try startPlayer(AVAudioPlayer(contentsOf: url))
        startProgressTracking()
    }

    /// Plays a pronunciation, falling back to TTS if no audio data
    func play(pronunciation: Pronunciation) throws {
        if let audioData = pronunciation.audioData {
            try play(data: audioData)
        } else if let ttsText = pronunciation.ttsOptimizedText ?? pronunciation.word?.spellingText {
            let languageCode = pronunciation.accentDialect?.language?.code ?? "en"
            speakWord(ttsText, languageCode: languageCode, ipa: pronunciation.ipaTranscription)
        }
    }

    /// Plays backwards audio for a pronunciation
    func playBackwards(pronunciation: Pronunciation) throws {
        guard let backwardsData = pronunciation.audioBackwardsData else {
            throw AudioManagerError.noBackwardsAudio
        }
        try play(data: backwardsData)
    }

    /// Stops current playback
    func stopPlayback() {
        synthesis?.cancel()
        synthesis = nil
        preparing = nil
        audioPlayer?.stop()
        audioPlayer = nil
        speechSynthesizer?.stopSpeaking(at: .immediate)
        speechSynthesizer = nil
        activeSegment = nil
        segmentStarts = []
        systemWordStarts = []
        isPlaying = false
        playbackProgress = 0
        stopProgressTracking()
    }

    /// Pauses current playback
    func pausePlayback() {
        audioPlayer?.pause()
        speechSynthesizer?.pauseSpeaking(at: .immediate)
        isPlaying = false
        stopProgressTracking()
    }

    /// Resumes paused playback
    func resumePlayback() {
        audioPlayer?.play()
        speechSynthesizer?.continueSpeaking()
        isPlaying = true
        startProgressTracking()
    }

    // MARK: - Text-to-Speech

    static let slowRate: Float = 0.27

    var usingSystemSpeech: Bool { speechSynthesizer != nil && isPlaying }
    var usesUSAccent: Bool { localeCode(for: "en") == "en-US" }

    func speakWord(
        _ text: String, languageCode: String = "en", slow: Bool = false,
        ipa: String? = nil, reading: PhoneticBreakdown? = nil
    ) {
        let rate = slow ? Self.slowRate : AVSpeechUtteranceDefaultSpeechRate
        let notation = reading?.speechIPA ?? ipa
        narrate(.word(slow: slow), languageCode: languageCode, slow: slow) { voice in
            let data = try await KokoroSynthesizer.shared.pronunciation(text, voice: voice, ipa: ipa, reading: reading)
            return data.map { SpeechTrack(data: $0) }
        } fallback: {
            self.speakText(text, languageCode: languageCode, rate: rate, ipa: notation)
        }
    }

    func speakPhoneme(_ sound: PhoneticBreakdown.Sound, languageCode: String) {
        narrate(.phoneme, languageCode: languageCode, slow: false) { voice in
            try await voice.phoneme(sound)
        } fallback: {
            self.speakText(sound.example ?? sound.ipa, languageCode: languageCode, rate: 0.32, ipa: sound.ipa)
        }
    }

    func speakSyllables(_ reading: PhoneticBreakdown, only index: Int? = nil, languageCode: String) {
        narrate(.syllables(index), languageCode: languageCode, slow: true) { voice in
            try await KokoroSynthesizer.shared.syllables(reading, voice: voice, only: index)
        } fallback: {
            let syllables = index.map { [reading.syllables[$0]] } ?? reading.syllables
            let parts = syllables.map { syllable in
                self.utterance(syllable.letters ?? syllable.ipa, languageCode: languageCode,
                               rate: Self.slowRate, ipa: syllable.ipa)
            }
            for part in parts.dropLast() { part.postUtteranceDelay = 0.22 }
            self.speak(parts)
            self.activeSegment = index ?? 0
        }
    }

    func speakSentence(_ text: String, slow: Bool = false, highlightWords: Bool = true) {
        narrate(.sentence(text), languageCode: "en", slow: slow) { voice in
            guard var track = try await KokoroSynthesizer.shared.sentence(text, voice: voice) else { return nil }
            if !highlightWords { track.starts = [] }
            return track
        } fallback: {
            self.speakText(text, rate: slow ? Self.slowRate : AVSpeechUtteranceDefaultSpeechRate)
            guard highlightWords else { return }
            self.systemWordStarts = text.split(whereSeparator: \.isWhitespace).map {
                $0.startIndex.utf16Offset(in: text)
            }
        }
    }

    private func narrate(
        _ request: SpeechRequest, languageCode: String, slow: Bool,
        render: @escaping (WordVoice) async throws -> SpeechTrack?, fallback: @escaping () -> Void
    ) {
        guard localeCode(for: languageCode) == "en-US", wordVoice != .system else {
            fallback()
            return
        }

        stopPlayback()
        let voice = wordVoice
        isPlaying = true
        preparing = request
        synthesis = Task {
            do {
                guard let track = try await render(voice) else { throw AudioManagerError.cannotPlay }
                try Task.checkCancellation()
                let player = try await Self.preparePlayer(track.data, slow: slow)
                try Task.checkCancellation()
                try startPlayer(player)
                segmentStarts = track.starts
                if case let .syllables(index) = request {
                    activeSegment = index ?? 0
                } else if !segmentStarts.isEmpty {
                    activeSegment = 0
                }
                if segmentStarts.count > 1 { startProgressTracking() }
                preparing = nil
                synthesis = nil
            } catch {
                guard !Task.isCancelled else { return }
                fallback()
            }
        }
    }

    // Preparing a player can activate the audio session synchronously.
    @concurrent private static func preparePlayer(_ data: Data, slow: Bool) async throws -> sending AVAudioPlayer {
        let player = try AVAudioPlayer(data: data)
        if slow {
            // Slowing the recording preserves pitch and avoids extra sounds from slower synthesis.
            player.enableRate = true
            player.rate = 0.75
        }
        guard player.prepareToPlay() else { throw AudioManagerError.cannotPlay }
        return player
    }

    func monitorVoices() async {
        let changes = NotificationCenter.default.notifications(named: AVSpeechSynthesizer.availableVoicesDidChangeNotification)
        await refreshVoices()
        for await _ in changes { await refreshVoices() }
    }

    func refreshVoices() async {
        let voices = await SpeechVoice.installed()
        if !Task.isCancelled { installedVoices = voices }
    }

    var englishVoices: [SpeechVoice] {
        installedVoices[localeCode(for: "en")] ?? []
    }

    var selectedVoiceID: String? {
        get {
            let id = voiceIDs[localeCode(for: "en")]
            return englishVoices.first { $0.id == id }?.id
        }
        set {
            stopPlayback()
            voiceIDs[localeCode(for: "en")] = newValue
            defaults.set(voiceIDs, forKey: Self.voicesKey)
        }
    }

    func voice(for languageCode: String = "en", forIPA: Bool = false) -> AVSpeechSynthesisVoice? {
        let locale = localeCode(for: languageCode)
        let choice = SpeechVoice.resolve(in: installedVoices[locale] ?? [], preferredID: voiceIDs[locale], forIPA: forIPA)
        return choice.flatMap { AVSpeechSynthesisVoice(identifier: $0.id) } ?? AVSpeechSynthesisVoice(language: locale)
    }

    func speakText(
        _ text: String,
        languageCode: String = "en",
        rate: Float = AVSpeechUtteranceDefaultSpeechRate,
        ipa: String? = nil
    ) {
        speak([utterance(text, languageCode: languageCode, rate: rate, ipa: ipa)])
    }

    private func speak(_ parts: [AVSpeechUtterance]) {
        stopPlayback()
        guard !parts.isEmpty else { return }
        let synthesizer = AVSpeechSynthesizer()
        speechSynthesizer = synthesizer
        synthesizer.delegate = self
        syllableCount = parts.count
        isPlaying = true
        for part in parts { synthesizer.speak(part) }
    }

    func utterance(_ text: String, languageCode: String, rate: Float, ipa: String?) -> AVSpeechUtterance {
        let utterance: AVSpeechUtterance
        let ipa = ipa?.trimmingCharacters(in: CharacterSet(charactersIn: "/[] "))
        if let ipa, !ipa.isEmpty {
            // US speech voices repeat the vowel in words like “bird” if the length mark is sent.
            let notation = localeCode(for: languageCode) == "en-US"
                ? ipa.replacingOccurrences(of: "ː", with: "") : ipa
            let attributed = NSAttributedString(
                string: text,
                attributes: [NSAttributedString.Key(AVSpeechSynthesisIPANotationAttribute): notation]
            )
            utterance = AVSpeechUtterance(attributedString: attributed)
        } else {
            utterance = AVSpeechUtterance(string: text)
        }
        utterance.rate = rate
        utterance.voice = voice(for: languageCode, forIPA: ipa?.isEmpty == false)
        return utterance
    }

    private func localeCode(for languageCode: String) -> String {
        switch languageCode {
        case "en": return preferredAccent ?? "en-US"
        case "es": return "es-ES"
        case "fr": return "fr-FR"
        case "de": return "de-DE"
        case "it": return "it-IT"
        case "pt": return "pt-BR"
        case "ja": return "ja-JP"
        case "zh": return "zh-CN"
        case "ko": return "ko-KR"
        default: return languageCode
        }
    }

    // MARK: - Recording

    /// Starts recording audio
    func startRecording() throws -> URL {
        _ = stopRecording()

        let url = temporaryRecordingURL()

        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44100,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]

        try configureAudioSession()

        audioRecorder = try AVAudioRecorder(url: url, settings: settings)
        audioRecorder?.delegate = self
        audioRecorder?.record()

        isRecording = true
        startRecordingTimer()

        return url
    }

    /// Stops recording and returns the recorded data
    func stopRecording() -> Data? {
        guard let recorder = audioRecorder, recorder.isRecording else {
            return nil
        }

        let url = recorder.url
        recorder.stop()
        audioRecorder = nil
        isRecording = false
        recordingDuration = 0
        stopRecordingTimer()

        return try? Data(contentsOf: url)
    }

    /// Generates a temporary URL for recording
    private func temporaryRecordingURL() -> URL {
        let directory = FileManager.default.temporaryDirectory
        let filename = "recording_\(UUID().uuidString).m4a"
        return directory.appendingPathComponent(filename)
    }

    // MARK: - Progress Tracking

    private func startProgressTracking() {
        let interval = segmentStarts.isEmpty ? 0.1 : 0.03
        progressTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let player = self.audioPlayer else { return }
                let time = player.currentTime
                if segmentStarts.isEmpty {
                    playbackProgress = time / player.duration
                } else if segmentStarts.count > 1, let index = segmentStarts.lastIndex(where: { $0 <= time }),
                          activeSegment != index {
                    activeSegment = index
                }
            }
        }
    }

    private func stopProgressTracking() {
        progressTimer?.invalidate()
        progressTimer = nil
    }

    private func startRecordingTimer() {
        progressTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self = self, let recorder = self.audioRecorder else { return }
                self.recordingDuration = recorder.currentTime
            }
        }
    }

    private func stopRecordingTimer() {
        progressTimer?.invalidate()
        progressTimer = nil
    }

    // MARK: - Audio Processing

    /// Reverses audio data for backwards playback feature
    static func reverseAudio(data: Data) throws -> Data {
        // Create a temporary file for the input
        let tempInputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("input_\(UUID().uuidString).m4a")
        let tempOutputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("output_\(UUID().uuidString).m4a")

        defer {
            try? FileManager.default.removeItem(at: tempInputURL)
            try? FileManager.default.removeItem(at: tempOutputURL)
        }

        try data.write(to: tempInputURL)

        // Use AVAsset to read and reverse the audio
        let asset = AVURLAsset(url: tempInputURL)

        guard let audioTrack = asset.tracks(withMediaType: .audio).first else {
            throw AudioManagerError.noAudioTrack
        }

        // Read all samples
        guard let reader = try? AVAssetReader(asset: asset) else {
            throw AudioManagerError.cannotCreateReader
        }

        let outputSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false
        ]

        let readerOutput = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: outputSettings)
        reader.add(readerOutput)
        reader.startReading()

        var samples: [Data] = []
        while let sampleBuffer = readerOutput.copyNextSampleBuffer() {
            if let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) {
                var length = 0
                var dataPointer: UnsafeMutablePointer<Int8>?
                CMBlockBufferGetDataPointer(blockBuffer, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &length, dataPointerOut: &dataPointer)
                if let pointer = dataPointer {
                    samples.append(Data(bytes: pointer, count: length))
                }
            }
        }

        // Reverse the samples
        samples.reverse()

        // Combine reversed samples
        var reversedData = Data()
        for sample in samples {
            reversedData.append(sample)
        }

        return reversedData
    }
}

// MARK: - AVAudioPlayerDelegate

extension AudioManager: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let source = ObjectIdentifier(player)
        Task { @MainActor in
            guard let current = audioPlayer, ObjectIdentifier(current) == source else { return }
            stopPlayback()
        }
    }
}

// MARK: - AVAudioRecorderDelegate

extension AudioManager: AVAudioRecorderDelegate {
    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        Task { @MainActor in
            isRecording = false
        }
    }
}

// MARK: - AVSpeechSynthesizerDelegate

extension AudioManager: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString range: NSRange,
        utterance: AVSpeechUtterance
    ) {
        let source = ObjectIdentifier(synthesizer)
        Task { @MainActor in
            guard let current = speechSynthesizer, ObjectIdentifier(current) == source,
                  let index = systemWordStarts.lastIndex(where: { $0 <= range.location }) else { return }
            activeSegment = index
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        finishSpeech(from: ObjectIdentifier(synthesizer))
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        finishSpeech(from: ObjectIdentifier(synthesizer), cancelled: true)
    }

    // A quick second tap can start another sound before a cancellation arrives.
    private nonisolated func finishSpeech(from source: ObjectIdentifier, cancelled: Bool = false) {
        Task { @MainActor in
            guard let current = speechSynthesizer, ObjectIdentifier(current) == source else { return }
            if !cancelled, let index = activeSegment, index + 1 < syllableCount {
                activeSegment = index + 1
                return
            }
            speechSynthesizer = nil
            systemWordStarts = []
            activeSegment = nil
            isPlaying = false
        }
    }
}

// MARK: - Errors

enum AudioManagerError: LocalizedError {
    case cannotPlay
    case noBackwardsAudio
    case noAudioTrack
    case cannotCreateReader
    case recordingFailed

    var errorDescription: String? {
        switch self {
        case .cannotPlay:
            return "Could not play this pronunciation."
        case .noBackwardsAudio:
            return "No backwards audio available for this pronunciation"
        case .noAudioTrack:
            return "No audio track found in the audio file"
        case .cannotCreateReader:
            return "Cannot create audio reader"
        case .recordingFailed:
            return "Recording failed"
        }
    }
}
