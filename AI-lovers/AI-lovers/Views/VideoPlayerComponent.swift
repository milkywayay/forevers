import SwiftUI
import AVKit

struct VideoPlayerComponent: View {
    let url: String
    let thumbnail: String?
    let enableTapToTogglePlay: Bool
    let onOpenFullScreen: (() -> Void)?
    let autoplayMutedInFeed: Bool
    @State private var player: AVPlayer?
    @State private var isPlaying = false
    @State private var isLoading = false
    @State private var error: Error?

    init(
        url: String,
        thumbnail: String?,
        enableTapToTogglePlay: Bool = true,
        onOpenFullScreen: (() -> Void)? = nil,
        autoplayMutedInFeed: Bool = false
    ) {
        self.url = url
        self.thumbnail = thumbnail
        self.enableTapToTogglePlay = enableTapToTogglePlay
        self.onOpenFullScreen = onOpenFullScreen
        self.autoplayMutedInFeed = autoplayMutedInFeed
    }
    
    var body: some View {
        ZStack {
            if isPlaying, let player = player {
                VideoPlayer(player: player)
                    .aspectRatio(contentMode: .fit)
                    .onDisappear {
                        player.pause()
                        isPlaying = false
                    }
            } else {
                // 缩略图
                if let thumbnail = thumbnail, let thumbnailUrl = URL(string: thumbnail) {
                    SecureAsyncImage(url: thumbnailUrl) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } placeholder: {
                        Rectangle()
                            .fill(Color.gray.opacity(0.3))
                    }
                } else {
                    Rectangle()
                        .fill(Color.gray.opacity(0.3))
                }
                
                // 播放按钮或加载指示器
                if isLoading {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        .scaleEffect(1.5)
                } else {
                    Button(action: { playVideo() }) {
                        Image(systemName: "play.circle.fill")
                            .resizable()
                            .frame(width: 50, height: 50)
                            .foregroundColor(.white)
                            .shadow(radius: 3)
                    }
                }
                
                // 错误提示
                if let error = error {
                    VStack {
                        Spacer()
                        Text(L10n.raw("加载失败: \(error.localizedDescription)", "Load failed: \(error.localizedDescription)", lang: L10n.lang))
                            .font(.caption)
                            .foregroundColor(.white)
                            .padding(8)
                            .background(Color.black.opacity(0.7))
                            .cornerRadius(5)
                            .padding(.bottom, 8)
                    }
                }
            }

            // 右上角：全屏预览
            if let onOpenFullScreen {
                VStack {
                    HStack {
                        Spacer()
                        Button(action: onOpenFullScreen) {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.white)
                                .padding(10)
                                .background(Color.black.opacity(0.45))
                                .clipShape(Circle())
                        }
                        .padding(8)
                    }
                    Spacer()
                }
            }
        }
        .aspectRatio(16/9, contentMode: .fit)
        .cornerRadius(8)
        .contentShape(Rectangle())
        .onTapGesture {
            guard enableTapToTogglePlay else { return }
            if isPlaying {
                player?.pause()
                isPlaying = false
            } else {
                playVideo()
            }
        }
        .onAppear {
            if autoplayMutedInFeed {
                playVideo(muted: true)
            }
        }
    }
    
    private func playVideo(muted: Bool = false) {
        guard let videoUrl = URL(string: url) else {
            error = NSError(
                domain: "VideoPlayerError",
                code: 0,
                userInfo: [NSLocalizedDescriptionKey: L10n.raw("无效的视频URL", "Invalid video URL", lang: L10n.lang)]
            )
            return
        }
        
        isLoading = true
        error = nil
        
        let asset = AVAsset(url: videoUrl)
        asset.loadValuesAsynchronously(forKeys: ["playable"]) {
            DispatchQueue.main.async {
                var error: NSError? = nil
                let status = asset.statusOfValue(forKey: "playable", error: &error)
                
                if status == .loaded {
                    let playerItem = AVPlayerItem(asset: asset)
                    self.player = AVPlayer(playerItem: playerItem)
                    self.player?.isMuted = muted
                    if muted {
                        self.player?.actionAtItemEnd = .pause
                    }
                    self.player?.play()
                    self.isPlaying = true
                } else {
                    self.error = error ?? NSError(domain: "VideoPlayerError", code: 1, userInfo: [NSLocalizedDescriptionKey: "视频无法播放"])
                }
                self.isLoading = false
            }
        }
    }
}

struct VideoThumbnailView: View {
    let video: URL
    @State private var thumbnail: UIImage?
    
    var body: some View {
        Group {
            if let img = thumbnail {
                ZStack {
                    Image(uiImage: img)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                    
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 30))
                        .foregroundColor(.white)
                        .shadow(radius: 2)
                }
            } else {
                ZStack {
                    Rectangle()
                        .fill(Color.gray.opacity(0.3))
                    
                    ProgressView()
                }
                .onAppear {
                    generateThumbnail()
                }
            }
        }
    }
    
    private func generateThumbnail() {
        let asset = AVAsset(url: video)
        let imageGenerator = AVAssetImageGenerator(asset: asset)
        imageGenerator.appliesPreferredTrackTransform = true
        
        let time = CMTime(seconds: 1, preferredTimescale: 60)
        
        imageGenerator.generateCGImagesAsynchronously(forTimes: [NSValue(time: time)]) { _, cgImage, _, _, _ in
            if let cgImage = cgImage {
                let uiImage = UIImage(cgImage: cgImage)
                DispatchQueue.main.async {
                    self.thumbnail = uiImage
                }
            }
        }
    }
}