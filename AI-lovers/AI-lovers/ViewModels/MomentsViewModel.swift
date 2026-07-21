import Foundation
import Combine
import UIKit
import AVFoundation

@MainActor
class MomentsViewModel: ObservableObject {
    @Published var moments: [Moment] = []
    @Published private(set) var commentsByMoment: [Int: [MomentComment]] = [:]
    @Published private(set) var likesByMoment: [Int: [MomentLike]] = [:]
    @Published private(set) var loadingCommentMomentIds: Set<Int> = []
    @Published private(set) var loadingLikeMomentIds: Set<Int> = []
    @Published var deletedFriends: [Friendship] = []
    @Published var isLoading = false
    @Published var isPosting = false
    @Published var isLoadingMore = false
    @Published var errorMessage: String?
    @Published var currentPage = 1
    @Published var totalPages = 1
    @Published var totalItems = 0
    @Published var hasMorePages = true
    @Published private(set) var replyingToCommentByMoment: [Int: MomentComment] = [:]
    
    func comments(for momentId: Int) -> [MomentComment] {
        commentsByMoment[momentId] ?? []
    }
    
    func likes(for momentId: Int) -> [MomentLike] {
        likesByMoment[momentId] ?? []
    }
    
    func isLoadingComments(for momentId: Int) -> Bool {
        loadingCommentMomentIds.contains(momentId)
    }
    
    func isLoadingLikes(for momentId: Int) -> Bool {
        loadingLikeMomentIds.contains(momentId)
    }
    
    func replyingToComment(for momentId: Int) -> MomentComment? {
        replyingToCommentByMoment[momentId]
    }
    
    var currentUserId: Int {
        CurrentUserManager.shared.currentUserId ?? 0
    }
    
    private let apiService = APIService.shared
    private var cancellables = Set<AnyCancellable>()

    private var listSource: MomentsListSource = .user(userId: -1) // 默认：feed
    private(set) var listQuery = MomentsListQuery()
    private var loadGeneration = 0

    private static let momentsFeedCacheKey = "moments_feed"

    func loadMoments() async {
        listSource = .user(userId: -1)
        listQuery = MomentsListQuery()
        errorMessage = nil
        currentPage = 1

        if let cached = LocalDataCache.shared.load(MomentsResponse.self, forKey: Self.momentsFeedCacheKey) {
            moments = cached.moments
            currentPage = cached.pagination.page
            totalPages = cached.pagination.totalPages
            hasMorePages = currentPage < totalPages
        }

        isLoading = true
        let generation = bumpLoadGeneration()
        do {
            let response = try await apiService.getMomentsAsync(page: 1, query: listQuery)
            guard generation == loadGeneration else { return }
            LocalDataCache.shared.save(response, forKey: Self.momentsFeedCacheKey)
            moments = response.moments
            currentPage = response.pagination.page
            totalPages = response.pagination.totalPages
            totalItems = response.pagination.total
            hasMorePages = currentPage < totalPages
        } catch {
            guard generation == loadGeneration else { return }
            errorMessage = L10n.err("加载失败：", "Failed to load: ", error: error)
            print("❌ [Moments] 加载失败: \(error)")
        }
        if generation == loadGeneration {
            isLoading = false
        }
    }

    func setListSource(_ source: MomentsListSource) {
        listSource = source
    }

    func setListQuery(_ query: MomentsListQuery) {
        listQuery = query
    }

    func applyFilters(
        visibility: MomentVisibilityFilter? = nil,
        contentType: MomentContentTypeFilter? = nil
    ) async {
        if let visibility {
            listQuery.visibility = visibility
        }
        if let contentType {
            listQuery.contentType = contentType
        }
        await loadMomentsForCurrentSource()
    }

    func loadMomentsForCurrentSource() async {
        isLoading = true
        errorMessage = nil
        currentPage = 1
        let generation = bumpLoadGeneration()

        do {
            let resp = try await loadBySource(page: 1)
            guard generation == loadGeneration else { return }
            moments = resp.moments
            currentPage = resp.pagination.page
            totalPages = resp.pagination.totalPages
            totalItems = resp.pagination.total
            hasMorePages = currentPage < totalPages
        } catch {
            guard generation == loadGeneration else { return }
            errorMessage = L10n.err("加载失败：", "Failed to load: ", error: error)
        }

        if generation == loadGeneration {
            isLoading = false
        }
    }

    func loadMoreMoments() async {
        guard hasMorePages && !isLoadingMore else { return }

        isLoadingMore = true
        let nextPage = currentPage + 1
        let generation = loadGeneration

        do {
            let response = try await loadBySource(page: nextPage)
            guard generation == loadGeneration else { return }
            let existingIds = Set(moments.map { $0.id })
            let newItems = response.moments.filter { !existingIds.contains($0.id) }
            moments.append(contentsOf: newItems)
            currentPage = response.pagination.page
            totalPages = response.pagination.totalPages
            totalItems = response.pagination.total
            hasMorePages = currentPage < totalPages
        } catch {
            guard generation == loadGeneration else { return }
            errorMessage = L10n.err("加载更多失败：", "Failed to load more: ", error: error)
            print("❌ [Moments] 加载更多失败: \(error)")
        }

        if generation == loadGeneration {
            isLoadingMore = false
        }
    }

    private func bumpLoadGeneration() -> Int {
        loadGeneration += 1
        return loadGeneration
    }

    private func loadBySource(page: Int) async throws -> MomentsResponse {
        switch listSource {
        case .mine:
            return try await apiService.getMyMomentsAsync(page: page, query: listQuery)
        case .myLikes:
            // 点赞/评论不做隐私筛选，只传 content_type
            var q = listQuery
            q.visibility = .all
            return try await apiService.getMyLikedMomentsAsync(page: page, query: q)
        case .myComments:
            var q = listQuery
            q.visibility = .all
            return try await apiService.getMyCommentedMomentsAsync(page: page, query: q)
        case .user(let userId):
            if userId == -1 {
                var q = listQuery
                q.visibility = .all
                return try await apiService.getMomentsAsync(page: page, query: q)
            }
            var q = listQuery
            q.visibility = .all
            return try await apiService.getUserMomentsAsync(userId: userId, page: page, query: q)
        }
    }

    /// 发布动态；返回是否成功（上传+发帖全部完成后才 true）
    @discardableResult
    func postMoment(
        content: String?,
        images: [UIImage],
        gifDataList: [Data] = [],
        video: URL?,
        location: String?,
        visibility: MomentVisibility = .friends,
        exceptedUserIds: [Int] = []
    ) async -> Bool {
        isPosting = true
        errorMessage = nil
        defer { isPosting = false }

        do {
            var videoUrl: String?
            var thumbnailUrl: String?

            if let video = video {
                let uploadResponse = try await apiService.uploadVideoAsync(fileURL: video)
                videoUrl = uploadResponse.url
                if let thumbnail = generateThumbnail(from: video),
                   let thumbnailData = thumbnail.jpegData(compressionQuality: 0.7) {
                    let thumbnailResponse = try await apiService.uploadImageAsync(imageData: thumbnailData)
                    thumbnailUrl = thumbnailResponse.url
                }
            }

            var uploadedUrls: [String] = []
            for image in images {
                guard let imageData = image.jpegData(compressionQuality: 0.8) else {
                    errorMessage = L10n.raw("有图片无法处理，请换一张再试", "Couldn't process an image. Try another.", lang: L10n.lang)
                    return false
                }
                let response = try await apiService.uploadImageAsync(imageData: imageData)
                uploadedUrls.append(response.url)
            }
            for (index, gifData) in gifDataList.enumerated() {
                let response = try await apiService.uploadImageAsync(
                    imageData: gifData,
                    mimeType: "image/gif",
                    filename: "moment_\(index).gif"
                )
                uploadedUrls.append(response.url)
            }

            guard videoUrl != nil || !uploadedUrls.isEmpty || !(content ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                errorMessage = L10n.raw("请添加文字或媒体", "Add text or media", lang: L10n.lang)
                return false
            }

            if visibility == .friendsExcept && exceptedUserIds.isEmpty {
                errorMessage = L10n.raw("请至少选择一位不给看的好友", "Select at least one friend to hide from", lang: L10n.lang)
                return false
            }

            _ = try await apiService.createMomentAsync(
                content: content,
                images: uploadedUrls.isEmpty ? nil : uploadedUrls,
                videoUrl: videoUrl,
                videoThumbnail: thumbnailUrl,
                location: location,
                visibility: visibility,
                exceptedUserIds: exceptedUserIds
            )

            await loadMomentsForCurrentSource()
            // 刷新失败不覆盖「发布成功」；清掉可能被 load 写入的加载错误
            errorMessage = nil
            return true
        } catch {
            errorMessage = L10n.err("发布失败：", "Post failed: ", error: error)
            print("❌ [Moments] 发布失败: \(error)")
            return false
        }
    }

    @discardableResult
    func updateMomentPrivacy(
        momentId: Int,
        visibility: MomentVisibility,
        exceptedUserIds: [Int] = []
    ) async -> Bool {
        do {
            let response = try await apiService.updateMomentPrivacyAsync(
                momentId: momentId,
                visibility: visibility,
                exceptedUserIds: exceptedUserIds
            )
            if let index = moments.firstIndex(where: { $0.id == momentId }) {
                // 若当前列表是「作品」按隐私筛选，改后不再匹配则移除
                if case .mine = listSource,
                   listQuery.visibility != .all,
                   listQuery.visibility.apiValue != visibility.rawValue {
                    moments.remove(at: index)
                } else {
                    moments[index] = response.moment
                }
            }
            return true
        } catch {
            errorMessage = L10n.err("更新隐私失败：", "Failed to update privacy: ", error: error)
            print("❌ [Moments] 更新隐私失败: \(error)")
            return false
        }
    }

    func toggleLike(momentId: Int) async {
        do {
            let response = try await apiService.likeMomentAsync(momentId: momentId)

            // 以服务端返回的 liked 状态为准，避免连点竞态
            if let index = moments.firstIndex(where: { $0.id == momentId }) {
                var moment = moments[index]
                let wasLiked = moment.is_liked == true
                moment.is_liked = response.liked

                if wasLiked != response.liked {
                    let delta = response.liked ? 1 : -1
                    moment.like_count = max(0, (moment.like_count ?? 0) + delta)
                }

                moments[index] = moment
            }
        } catch {
            errorMessage = L10n.err("点赞失败：", "Like failed: ", error: error)
            print("❌ [Moments] 点赞失败: \(error)")
        }
    }
    
    func loadLikes(momentId: Int) async {
        loadingLikeMomentIds.insert(momentId)
        errorMessage = nil
        
        do {
            let response = try await apiService.getMomentLikesAsync(momentId: momentId)
            likesByMoment[momentId] = response.likes
        } catch {
            errorMessage = L10n.err("加载点赞列表失败：", "Failed to load likes: ", error: error)
            print("❌ [Moments] 加载点赞列表失败: \(error)")
        }
        
        loadingLikeMomentIds.remove(momentId)
    }
    
    func loadComments(momentId: Int) async {
        loadingCommentMomentIds.insert(momentId)
        errorMessage = nil
        
        do {
            let response = try await apiService.getMomentCommentsAsync(momentId: momentId)
            commentsByMoment[momentId] = response.comments
        } catch {
            errorMessage = L10n.err("加载评论失败：", "Failed to load comments: ", error: error)
            print("❌ [Moments] 加载评论失败: \(error)")
        }
        
        loadingCommentMomentIds.remove(momentId)
    }
    
    @discardableResult
    func postComment(momentId: Int, content: String, replyToCommentId: Int? = nil) async -> Bool {
        do {
            let response = try await apiService.commentMomentAsync(
                momentId: momentId, 
                content: content,
                replyToCommentId: replyToCommentId
            )
            
            var list = commentsByMoment[momentId] ?? []
            list.append(response.comment)
            commentsByMoment[momentId] = list
            
            if let index = moments.firstIndex(where: { $0.id == momentId }) {
                var moment = moments[index]
                moment.comment_count = (moment.comment_count ?? 0) + 1
                moments[index] = moment
            }
            
            replyingToCommentByMoment[momentId] = nil
            return true
        } catch {
            errorMessage = L10n.err("评论失败：", "Comment failed: ", error: error)
            print("❌ [Moments] 评论失败: \(error)")
            return false
        }
    }
    
    func setReplyingTo(momentId: Int, comment: MomentComment?) {
        if let comment {
            replyingToCommentByMoment[momentId] = comment
        } else {
            replyingToCommentByMoment.removeValue(forKey: momentId)
        }
    }
    
    func clearReplyingTo(momentId: Int) {
        replyingToCommentByMoment.removeValue(forKey: momentId)
    }
    
    func deleteComment(momentId: Int, commentId: Int) async {
        do {
            try await apiService.deleteCommentAsync(momentId: momentId, commentId: commentId)
            
            var list = commentsByMoment[momentId] ?? []
            list.removeAll(where: { $0.id == commentId })
            commentsByMoment[momentId] = list
            
            // 更新动态的评论数
            if let index = moments.firstIndex(where: { $0.id == momentId }) {
                var moment = moments[index]
                moment.comment_count = max(0, (moment.comment_count ?? 1) - 1)
                moments[index] = moment
            }
        } catch {
            errorMessage = L10n.err("删除评论失败：", "Failed to delete comment: ", error: error)
            print("❌ [Moments] 删除评论失败: \(error)")
        }
    }
    
    @discardableResult
    func deleteMoment(momentId: Int) async -> Bool {
        do {
            try await apiService.deleteMomentAsync(momentId: momentId)

            moments.removeAll(where: { $0.id == momentId })
            commentsByMoment.removeValue(forKey: momentId)
            likesByMoment.removeValue(forKey: momentId)
            if totalItems > 0 { totalItems -= 1 }
            return true
        } catch {
            errorMessage = L10n.err("删除失败：", "Delete failed: ", error: error)
            print("❌ [Moments] 删除失败: \(error)")
            return false
        }
    }
    
    func loadDeletedFriends() async {
        do {
            let response = try await apiService.getDeletedFriendsAsync()
            deletedFriends = response.friends
        } catch {
            print("❌ [Moments] 加载已删除好友失败: \(error)")
        }
    }
    
    func generateAIComment(momentId: Int, friendId: Int, lang: AppLanguage = L10n.lang) async {
        do {
            let response = try await apiService.generateAICommentAsync(
                momentId: momentId,
                friendId: friendId,
                lang: L10n.apiLanguageCode(from: lang)
            )
            
            var list = commentsByMoment[momentId] ?? []
            list.append(response.comment)
            commentsByMoment[momentId] = list
            
            // 更新动态的评论数
            if let index = moments.firstIndex(where: { $0.id == momentId }) {
                var moment = moments[index]
                moment.comment_count = (moment.comment_count ?? 0) + 1
                moments[index] = moment
            }
        } catch {
            errorMessage = L10n.err("生成AI评论失败：", "AI comment failed: ", error: error)
            print("❌ [Moments] 生成AI评论失败: \(error)")
        }
    }
    
    private func generateThumbnail(from videoURL: URL) -> UIImage? {
        let asset = AVAsset(url: videoURL)
        let imageGenerator = AVAssetImageGenerator(asset: asset)
        imageGenerator.appliesPreferredTrackTransform = true
        
        let time = CMTime(seconds: 1, preferredTimescale: 60)
        
        do {
            var actualTime = CMTime.zero
            let cgImage = try imageGenerator.copyCGImage(at: time, actualTime: &actualTime)
            return UIImage(cgImage: cgImage)
        } catch {
            print("❌ [Moments] 生成视频缩略图失败: \(error)")
            return nil
        }
    }
}
