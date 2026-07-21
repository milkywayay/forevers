import AVFoundation
import Combine
import Foundation

/// Client-side TTS for AI text replies using AVSpeechSynthesizer (no server TTS).
@MainActor
final class AISpeechPlayer: NSObject, ObservableObject {
    static let shared = AISpeechPlayer()

    @Published private(set) var speakingMessageId: Int?

    private let synthesizer = AVSpeechSynthesizer()

    private override init() {
        super.init()
        synthesizer.delegate = self
    }

    func speak(text: String, messageId: Int? = nil, language: AppLanguage = L10n.lang) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        stop()

        let utterance = AVSpeechUtterance(string: trimmed)
        utterance.voice = preferredVoice(for: language)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.95
        utterance.pitchMultiplier = 1.02

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try session.setActive(true)
        } catch {
            print("⚠️ [TTS] audio session: \(error.localizedDescription)")
        }

        speakingMessageId = messageId
        synthesizer.speak(utterance)
    }

    func stop() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        speakingMessageId = nil
    }

    func toggle(text: String, messageId: Int, language: AppLanguage = L10n.lang) {
        if speakingMessageId == messageId, synthesizer.isSpeaking {
            stop()
        } else {
            speak(text: text, messageId: messageId, language: language)
        }
    }

    private func preferredVoice(for language: AppLanguage) -> AVSpeechSynthesisVoice? {
        let effective = L10n.effectiveLanguage(from: language)
        let code = effective == .en ? "en-US" : "zh-CN"
        return AVSpeechSynthesisVoice(language: code)
            ?? AVSpeechSynthesisVoice.speechVoices().first { $0.language.hasPrefix(String(code.prefix(2))) }
    }
}

extension AISpeechPlayer: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.speakingMessageId = nil
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.speakingMessageId = nil
        }
    }
}
