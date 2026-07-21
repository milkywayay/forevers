import AVFoundation
import Combine
import Foundation

@MainActor
final class VoiceRecorder: NSObject, ObservableObject {
    @Published private(set) var isRecording = false
    @Published private(set) var recordingDuration: TimeInterval = 0
    @Published private(set) var audioLevels: [CGFloat] = Array(repeating: 0.15, count: 16)

    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private(set) var lastRecordingURL: URL?

    func startRecording() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP])
        try session.setActive(true)

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("voice-\(UUID().uuidString).m4a")

        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44100,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]

        recorder = try AVAudioRecorder(url: url, settings: settings)
        recorder?.delegate = self
        recorder?.isMeteringEnabled = true
        guard recorder?.record() == true else {
            throw NSError(
                domain: "VoiceRecorder",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: L10n.raw("无法开始录音", "Unable to start recording", lang: L10n.lang)]
            )
        }

        lastRecordingURL = url
        isRecording = true
        recordingDuration = 0
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.recordingDuration = self.recorder?.currentTime ?? 0
                self.pushAudioLevel(self.currentNormalizedLevel())
            }
        }
    }

    private func currentNormalizedLevel() -> CGFloat {
        recorder?.updateMeters()
        let power = recorder?.averagePower(forChannel: 0) ?? -160
        let minDb: Float = -55
        let maxDb: Float = -5
        let clamped = min(max(power, minDb), maxDb)
        let norm = (clamped - minDb) / (maxDb - minDb)
        return CGFloat(max(0.12, norm))
    }

    private func pushAudioLevel(_ level: CGFloat) {
        var next = audioLevels
        next.removeFirst()
        next.append(level)
        audioLevels = next
    }

    @discardableResult
    func stopRecording() -> URL? {
        timer?.invalidate()
        timer = nil
        recorder?.stop()
        isRecording = false
        let url = lastRecordingURL
        recorder = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        return url
    }

    func cancelRecording() {
        let url = stopRecording()
        if let url {
            try? FileManager.default.removeItem(at: url)
        }
        lastRecordingURL = nil
        recordingDuration = 0
        audioLevels = Array(repeating: 0.15, count: 16)
    }
}

extension VoiceRecorder: AVAudioRecorderDelegate {}
