import AVFoundation
import Combine
import Foundation

@MainActor
final class AudioMessagePlayer: NSObject, ObservableObject {
    static let shared = AudioMessagePlayer()

    @Published private(set) var playingMessageId: Int?
    @Published private(set) var loadingMessageId: Int?

    private var player: AVAudioPlayer?
    private var cache: [String: Data] = [:]

    func toggle(messageId: Int, urlString: String) {
        if playingMessageId == messageId {
            stop()
            return
        }
        Task { await play(messageId: messageId, urlString: urlString) }
    }

    private func play(messageId: Int, urlString: String) async {
        guard let url = URL(string: urlString) else { return }
        stop()
        loadingMessageId = messageId
        defer {
            if loadingMessageId == messageId { loadingMessageId = nil }
        }

        let data: Data
        if let cached = cache[urlString] {
            data = cached
        } else {
            do {
                data = try await downloadAudio(from: url)
                cache[urlString] = data
            } catch {
                print("❌ [Audio] 下载失败 url=\(urlString): \(error)")
                return
            }
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.duckOthers])
            try session.setActive(true)
            player = try AVAudioPlayer(data: data)
            player?.delegate = self
            guard player?.prepareToPlay() == true else {
                print("❌ [Audio] prepareToPlay 失败")
                return
            }
            player?.play()
            playingMessageId = messageId
        } catch {
            print("❌ [Audio] 播放失败: \(error)")
        }
    }

    /// 远程语音需先下载；使用 APIService 的 URLSession 以兼容自定义证书域名
    private func downloadAudio(from url: URL) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            APIService.shared.session.dataTask(with: url) { data, response, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let data, !data.isEmpty else {
                    continuation.resume(throwing: URLError(.badServerResponse))
                    return
                }
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    continuation.resume(throwing: URLError(.badServerResponse))
                    return
                }
                continuation.resume(returning: data)
            }.resume()
        }
    }

    func stop() {
        player?.stop()
        player = nil
        playingMessageId = nil
        loadingMessageId = nil
    }
}

extension AudioMessagePlayer: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.stop()
        }
    }
}
