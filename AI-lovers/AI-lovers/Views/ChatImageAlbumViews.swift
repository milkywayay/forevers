import SwiftUI

/// 微信式聊天图片折叠宫格（连续多张图片消息合并展示）
struct ChatImageAlbumBubble: View {
    let imageURLs: [String]
    let isCurrentUser: Bool
    var onTapIndex: ((Int) -> Void)? = nil

    private let spacing: CGFloat = 3
    private let corner: CGFloat = 6

    private var displayURLs: [String] {
        Array(imageURLs.prefix(9))
    }

    private var overflowCount: Int {
        max(0, imageURLs.count - 9)
    }

    private var columnCount: Int {
        let n = displayURLs.count
        if n == 1 { return 1 }
        if n == 2 || n == 4 { return 2 }
        return 3
    }

    private var albumWidth: CGFloat {
        let n = displayURLs.count
        switch n {
        case 1: return 200
        case 2, 4: return 196
        default: return 228
        }
    }

    private var cellSide: CGFloat {
        let cols = CGFloat(columnCount)
        return (albumWidth - spacing * (cols - 1)) / cols
    }

    var body: some View {
        let urls = displayURLs
        let columns = Array(repeating: GridItem(.fixed(cellSide), spacing: spacing), count: columnCount)

        LazyVGrid(columns: columns, spacing: spacing) {
            ForEach(Array(urls.enumerated()), id: \.offset) { index, urlString in
                ZStack(alignment: .bottomTrailing) {
                    cellImage(urlString)
                        .frame(width: cellSide, height: cellSide)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
                        .contentShape(Rectangle())
                        .onTapGesture { onTapIndex?(index) }

                    if index == urls.count - 1, overflowCount > 0 {
                        Text("+\(overflowCount)")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color.black.opacity(0.45))
                            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
                            .allowsHitTesting(false)
                    }
                }
            }
        }
        .frame(width: albumWidth, alignment: isCurrentUser ? .trailing : .leading)
    }

    @ViewBuilder
    private func cellImage(_ urlString: String) -> some View {
        if let url = URL(string: urlString) {
            SecureAsyncImage(url: url) { image in
                image.resizable().aspectRatio(contentMode: .fill)
            } placeholder: {
                Rectangle()
                    .fill(Color(.systemGray5))
                    .overlay(ProgressView().scaleEffect(0.7))
            }
        } else {
            Rectangle().fill(Color(.systemGray5))
        }
    }
}

/// 发送前选中图片的折叠宫格预览（微信风格）
struct ChatPendingImageGrid: View {
    @Binding var images: [UIImage]
    @Binding var videoURL: URL?
    var onClearVideo: (() -> Void)? = nil

    private let spacing: CGFloat = 6
    private let cell: CGFloat = 72

    private var columnCount: Int {
        let n = images.count + (videoURL != nil ? 1 : 0)
        if n <= 1 { return 1 }
        if n == 2 || n == 4 { return 2 }
        return 3
    }

    var body: some View {
        let columns = Array(repeating: GridItem(.fixed(cell), spacing: spacing), count: max(1, columnCount))
        LazyVGrid(columns: columns, alignment: .leading, spacing: spacing) {
            ForEach(images.indices, id: \.self) { index in
                ZStack(alignment: .topTrailing) {
                    Image(uiImage: images[index])
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: cell, height: cell)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    Button {
                        images.remove(at: index)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 18))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, Color.black.opacity(0.55))
                    }
                    .buttonStyle(.plain)
                    .offset(x: 4, y: -4)
                }
            }
            if videoURL != nil {
                ZStack(alignment: .topTrailing) {
                    if let video = videoURL {
                        VideoThumbnailView(video: video)
                            .frame(width: cell, height: cell)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    Button {
                        videoURL = nil
                        onClearVideo?()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 18))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, Color.black.opacity(0.55))
                    }
                    .buttonStyle(.plain)
                    .offset(x: 4, y: -4)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

/// 聊天消息列表中的折叠图组气泡宿主（含预览 / 菜单）
struct AlbumBubbleHost: View {
    let imageURLs: [String]
    let isCurrentUser: Bool
    var themeColor: Color = AppTheme.accentGreen
    var avatarURL: String? = nil
    var avatarFallbackName: String = ""
    var onReply: (() -> Void)? = nil
    var onForward: (() -> Void)? = nil

    @EnvironmentObject var languageSettings: AppLanguageSettings
    @State private var showViewer = false
    @State private var viewerIndex = 0

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            if isCurrentUser {
                Spacer(minLength: 36)
            } else {
                ChatBubbleAvatar(
                    urlString: avatarURL,
                    fallbackName: avatarFallbackName,
                    accentColor: themeColor
                )
            }

            ChatImageAlbumBubble(
                imageURLs: imageURLs,
                isCurrentUser: isCurrentUser,
                onTapIndex: { index in
                    viewerIndex = index
                    showViewer = true
                }
            )
            .contextMenu {
                if let onReply {
                    Button { onReply() } label: {
                        Label(L10n.raw("回复", "Reply", lang: languageSettings.current), systemImage: "arrowshape.turn.up.left")
                    }
                }
                if let onForward {
                    Button { onForward() } label: {
                        Label(L10n.raw("转发", "Forward", lang: languageSettings.current), systemImage: "arrowshape.turn.up.right")
                    }
                }
            }

            if isCurrentUser {
                ChatBubbleAvatar(
                    urlString: avatarURL,
                    fallbackName: avatarFallbackName,
                    accentColor: themeColor
                )
            } else {
                Spacer(minLength: 36)
            }
        }
        .fullScreenCover(isPresented: $showViewer) {
            ImageViewer(
                images: imageURLs,
                initialIndex: viewerIndex,
                isPresented: $showViewer
            )
        }
    }
}
