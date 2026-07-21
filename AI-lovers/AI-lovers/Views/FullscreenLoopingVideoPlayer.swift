import SwiftUI
import AVKit

struct FullscreenLoopingVideoPlayer: View {
    let url: String
    let isActive: Bool
    let isMuted: Bool

    @State private var player: AVPlayer?

    var body: some View {
        Group {
            if let player {
                VideoPlayer(player: player)
                    .ignoresSafeArea()
            } else {
                Color.black.ignoresSafeArea()
            }
        }
        .onAppear { setupPlayerIfNeeded() }
        .onChange(of: url) { _ in
            teardownPlayer()
            setupPlayerIfNeeded()
        }
        .onChange(of: isActive) { active in
            guard let player else { return }
            if active {
                player.play()
            } else {
                player.pause()
            }
        }
        .onChange(of: isMuted) { muted in
            player?.isMuted = muted
        }
        .onDisappear { teardownPlayer() }
    }

    private func setupPlayerIfNeeded() {
        guard !url.isEmpty, let videoURL = URL(string: url) else { return }
        let item = AVPlayerItem(url: videoURL)
        let avPlayer = AVPlayer(playerItem: item)
        avPlayer.isMuted = isMuted
        avPlayer.actionAtItemEnd = .none

        NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { _ in
            avPlayer.seek(to: .zero)
            if isActive {
                avPlayer.play()
            }
        }

        player = avPlayer
        if isActive {
            avPlayer.play()
        }
    }

    private func teardownPlayer() {
        player?.pause()
        player = nil
    }
}
