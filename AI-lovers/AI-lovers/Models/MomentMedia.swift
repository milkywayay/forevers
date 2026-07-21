import Foundation

enum MomentMediaSlide: Identifiable, Equatable {
    case video(url: String, thumbnail: String?)
    case image(url: String)
    case gif(url: String)

    var id: String {
        switch self {
        case .video(let url, _), .image(let url), .gif(let url):
            return url
        }
    }

    var isVideo: Bool {
        if case .video = self { return true }
        return false
    }
}

extension Moment {
    static func isGifURL(_ url: String) -> Bool {
        let lower = url.lowercased()
        return lower.hasSuffix(".gif") || lower.contains(".gif?")
    }

    var mediaSlides: [MomentMediaSlide] {
        var slides: [MomentMediaSlide] = []
        if let video = video_url, !video.isEmpty {
            slides.append(.video(url: video, thumbnail: video_thumbnail))
        }
        for url in images ?? [] where !url.isEmpty {
            if Self.isGifURL(url) {
                slides.append(.gif(url: url))
            } else {
                slides.append(.image(url: url))
            }
        }
        return slides
    }

    var hasFeedMedia: Bool {
        !mediaSlides.isEmpty
    }

    var gridCoverURL: String? {
        if let thumb = video_thumbnail, !thumb.isEmpty { return thumb }
        // 不要用 video_url 当封面：UIImage 无法解码视频，网格会一直灰块
        return images?.first(where: { !$0.isEmpty })
    }

    /// 有视频但没有可用封面图（无缩略图且无配图）
    var needsVideoCoverPlaceholder: Bool {
        guard let video = video_url, !video.isEmpty else { return false }
        if let thumb = video_thumbnail, !thumb.isEmpty { return false }
        return images?.first(where: { !$0.isEmpty }) == nil
    }

    var isTextOnlyPost: Bool {
        !hasFeedMedia && !(content?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }

    var gridMediaCount: Int {
        mediaSlides.count
    }

    /// 与服务端互斥分类一致：视频优先，其次图片，否则文字
    var contentTypeCategory: MomentContentTypeFilter {
        if let video = video_url, !video.isEmpty { return .video }
        if let images, images.contains(where: { !$0.isEmpty }) { return .image }
        return .text
    }

    func visibilityBadge(lang: AppLanguage) -> String {
        let v = resolvedVisibility
        if v == .friendsExcept {
            let count = excepted_user_ids?.count ?? 0
            if count > 0 {
                return L10n.raw("不给 \(count) 人看", "Hidden from \(count)", lang: lang)
            }
        }
        return v.label(lang: lang)
    }
}
