import Foundation
import Speech
import Speech

enum SpeechTranscriber {
    static func transcribe(fileURL: URL, lang: AppLanguage = L10n.lang) async -> String? {
        let status = await requestAuthorization()
        guard status == .authorized else { return nil }

        let localeId = lang == .en ? "en-US" : "zh-CN"
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: localeId)), recognizer.isAvailable else {
            return nil
        }

        let request = SFSpeechURLRecognitionRequest(url: fileURL)
        request.shouldReportPartialResults = false

        return await withCheckedContinuation { continuation in
            var resumed = false
            recognizer.recognitionTask(with: request) { result, error in
                if resumed { return }
                if let error {
                    print("❌ [Speech] 识别失败: \(error)")
                    resumed = true
                    continuation.resume(returning: nil)
                    return
                }
                guard let result, result.isFinal else { return }
                resumed = true
                let text = result.bestTranscription.formattedString.trimmingCharacters(in: .whitespacesAndNewlines)
                continuation.resume(returning: text.isEmpty ? nil : text)
            }
        }
    }

    private static func requestAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
    }
}
