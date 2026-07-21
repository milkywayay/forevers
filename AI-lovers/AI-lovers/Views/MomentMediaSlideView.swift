import SwiftUI
import ImageIO

struct MomentMediaCarousel: View {
    let slides: [MomentMediaSlide]
    let isActive: Bool
    let isMuted: Bool
    @Binding var currentIndex: Int

    var body: some View {
        ZStack {
            if slides.isEmpty {
                Color.black.ignoresSafeArea()
            } else if slides.count == 1, let slide = slides.first {
                MomentMediaSlideView(slide: slide, isActive: isActive, isMuted: isMuted)
            } else {
                TabView(selection: $currentIndex) {
                    ForEach(Array(slides.enumerated()), id: \.element.id) { index, slide in
                        MomentMediaSlideView(
                            slide: slide,
                            isActive: isActive && currentIndex == index,
                            isMuted: isMuted
                        )
                        .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .automatic))
                .ignoresSafeArea()
            }
        }
    }
}

struct MomentMediaSlideView: View {
    let slide: MomentMediaSlide
    let isActive: Bool
    let isMuted: Bool

    var body: some View {
        Group {
            switch slide {
            case .video(let url, _):
                FullscreenLoopingVideoPlayer(url: url, isActive: isActive, isMuted: isMuted)
            case .image(let url):
                RemoteFeedImageView(url: url)
            case .gif(let url):
                RemoteAnimatedGIFView(url: url)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
    }
}

private struct RemoteFeedImageView: View {
    let url: String

    var body: some View {
        GeometryReader { geo in
            if let imageURL = URL(string: url) {
                SecureAsyncImage(url: imageURL) { image in
                    image
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                } placeholder: {
                    ProgressView().tint(.white)
                }
            }
        }
        .ignoresSafeArea()
    }
}

struct RemoteAnimatedGIFView: View {
    let url: String
    @State private var animatedImage: UIImage?

    var body: some View {
        Group {
            if let animatedImage {
                GeometryReader { geo in
                    Image(uiImage: animatedImage)
                        .resizable()
                        .scaledToFit()
                        .frame(width: geo.size.width, height: geo.size.height)
                }
            } else {
                ProgressView().tint(.white)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
        .task(id: url) {
            await loadGIF()
        }
    }

    @MainActor
    private func loadGIF() async {
        guard let imageURL = URL(string: url) else { return }
        do {
            let (data, _) = try await URLSession.shared.data(from: imageURL)
            animatedImage = Self.decodeGIF(data: data)
        } catch {
            animatedImage = nil
        }
    }

    private static func decodeGIF(data: Data) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let count = CGImageSourceGetCount(source)
        guard count > 0 else { return nil }
        if count == 1 {
            guard let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
            return UIImage(cgImage: cgImage)
        }

        var images: [UIImage] = []
        var duration: Double = 0
        for index in 0..<count {
            guard let cgImage = CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
            images.append(UIImage(cgImage: cgImage))
            let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let gifProperties = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let frameDuration = gifProperties?[kCGImagePropertyGIFUnclampedDelayTime] as? Double
                ?? gifProperties?[kCGImagePropertyGIFDelayTime] as? Double
                ?? 0.1
            duration += max(frameDuration, 0.02)
        }
        guard !images.isEmpty else { return nil }
        return UIImage.animatedImage(with: images, duration: duration)
    }
}
