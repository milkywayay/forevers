import SwiftUI
import AVKit

struct ChatImagePreviewView: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss
    @State private var uiImage: UIImage?

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()

            Group {
                if let uiImage {
                    ZoomableImageView(image: uiImage)
                        .ignoresSafeArea()
                } else {
                    SecureAsyncImage(
                        url: url,
                        onUIImage: { img in
                            self.uiImage = img
                        },
                        content: { image in
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .padding(.horizontal, 12)
                        },
                        placeholder: {
                            ProgressView()
                                .progressViewStyle(.circular)
                                .tint(.white)
                        }
                    )
                }
            }

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 28))
                    .foregroundColor(.white.opacity(0.9))
                    .padding(16)
            }
        }
        .statusBarHidden(true)
    }
}

struct ChatVideoPreviewView: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()

            if let player {
                VideoPlayer(player: player)
                    .ignoresSafeArea()
                    .onAppear { player.play() }
                    .onDisappear { player.pause() }
            } else {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(.white)
            }

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 28))
                    .foregroundColor(.white.opacity(0.9))
                    .padding(16)
            }
        }
        .onAppear {
            player = AVPlayer(url: url)
        }
        .statusBarHidden(true)
    }
}

