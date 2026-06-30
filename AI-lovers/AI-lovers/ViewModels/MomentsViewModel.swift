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
    @Published var isLoadingMore = false
    @Published var errorMessage: String?
    @Published var currentPage = 1
    @Published var totalPages = 1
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
    
    private static let momentsFeedCacheKey = "moments_feed"
    
    func loadMoments() async {
        listSource = .user(userId: -1)
        errorMessage = nil
        currentPage = 1
        
        if let cached = LocalDataCache.shared.load(MomentsResponse.self, forKey: Self.momentsFeedCacheKey) {
            moments = cached.moments
            currentPage = cached.pagination.page
            totalPages = cached.pagination.totalPages
            hasMorePages = currentPage < totalPages
        }
        
        isLoading = true
        do {
            let response = try await apiService.getMomentsAsync(page: 1)
            LocalDataCache.shared.save(response, forKey: Self.momentsFeedCacheKey)
            moments = response.moments
            currentPage = response.pagination.page
            totalPages = response.pagination.totalPages
            hasMorePages = currentPage < totalPages
        } catch {
            errorMessage = L10n.err("加载失败：", "Failed to load: ", error: error)
            print("❌ [Moments] 加载失败: \(error)")
        }
        isLoading = false
    }

    func setListSource(_ source: MomentsListSource) {
        listSource = source
    }

    func loadMomentsForCurrentSource() async {
        isLoading = true
        errorMessage = nil
        currentPage = 1

        do {
            let resp = try await loadBySource(page: 1)
            moments = resp.moments
            currentPage = resp.pagination.page
            totalPages = resp.pagination.totalPages
            hasMorePages = currentPage < totalPages
        } catch {
            errorMessage = L10n.err("加载失败：", "Failed to load: ", error: error)
        }

        isLoading = false
    }
    
    func loadMoreMoments() async {
        guard hasMorePages && !isLoadingMore else { return }
        
        isLoadingMore = true
        let nextPage = currentPage + 1
        
        do {
            let response: MomentsResponse
            if case .user(let uid) = listSource, uid == -1 {
                // feed
                response = try await apiService.getMomentsAsync(page: nextPage)
            } else {
                response = try await loadBySource(page: nextPage)
            }
            moments.append(contentsOf: response.moments)
            currentPage = response.pagination.page
            totalPages = response.pagination.totalPages
            hasMorePages = currentPage < totalPages
        } catch {
            errorMessage = L10n.err("加载更多失败：", "Failed to load more: ", error: error)
            print("❌ [Moments] 加载更多失败: \(error)")
        }
        
        isLoadingMore = false
    }

    private func loadBySource(page: Int) async throws -> MomentsResponse {
        switch listSource {
        case .mine:
            return try await apiService.getMyMomentsAsync(page: page)
        case .myLikes:
            return try await apiService.getMyLikedMomentsAsync(page: page)
        case .myComments:
            return try await apiService.getMyCommentedMomentsAsync(page: page)
        case .user(let userId):
            if userId == -1 {
                return try await apiService.getMomentsAsync(page: page)
            }
            return try await apiService.getUserMomentsAsync(userId: userId, page: page)
        }
    }
    
    func postMoment(content: String?, images: [UIImage], video: URL?, location: String?) {
        isLoading = true
        errorMessage = nil
        
        // 先上传视频
        if let video = video {
            Task {
                do {
                    let uploadResponse = try await apiService.uploadVideoAsync(fileURL: video)
                    
                    // 生成视频缩略图
                    var thumbnailUrl: String? = nil
                    if let thumbnail = generateThumbnail(from: video) {
                        if let thumbnailData = thumbnail.jpegData(compressionQuality: 0.7) {
                            let thumbnailResponse = try await apiService.uploadImageAsync(imageData: thumbnailData)
                            thumbnailUrl = thumbnailResponse.url
                        }
                    }
                    
                    try await apiService.createMomentAsync(
                        content: content,
                        images: nil,
                        videoUrl: uploadResponse.url,
                        videoThumbnail: thumbnailUrl,
                        location: location
                    )
                    
                    await loadMoments()
                } catch {
                    errorMessage = L10n.err("视频上传失败：", "Video upload failed: ", error: error)
                    print("❌ [Moments] 视频上传失败: \(error)")
                }
                
                isLoading = false
            }
            return
        }

        // 先上传图片
        if !images.isEmpty {
            Task {
                do {
                    var uploadedUrls: [String] = []
                    
                    for image in images {
                        if let imageData = image.jpegData(compressionQuality: 0.8) {
                            let response = try await apiService.uploadImageAsync(imageData: imageData)
                            uploadedUrls.append(response.url)
                        }
                    }
                    
                    try await apiService.createMomentAsync(
                        content: content,
                        images: uploadedUrls,
                        videoUrl: nil,
                        videoThumbnail: nil,
                        location: location
                    )
                    
                    await loadMoments()
                } catch {
                    errorMessage = L10n.err("图片上传失败：", "Image upload failed: ", error: error)
                    print("❌ [Moments] 图片上传失败: \(error)")
                }
                
                isLoading = false
            }
        } else {
            Task {
                do {
                    try await apiService.createMomentAsync(
                        content: content,
                        images: nil,
                        videoUrl: nil,
                        videoThumbnail: nil,
                        location: location
                    )
                    
                    await loadMoments()
                } catch {
                    errorMessage = L10n.err("发布失败：", "Post failed: ", error: error)
                    print("❌ [Moments] 发布失败: \(error)")
                }
                
                isLoading = false
            }
        }
    }
    
    func toggleLike(momentId: Int) async {
        do {
            let response = try await apiService.likeMomentAsync(momentId: momentId)
            
            // 更新本地状态
            if let index = moments.firstIndex(where: { $0.id == momentId }) {
                var moment = moments[index]
                let wasLiked = moment.is_liked == true
                moment.is_liked = !wasLiked
                
                if wasLiked {
                    moment.like_count = (moment.like_count ?? 1) - 1
                } else {
                    moment.like_count = (moment.like_count ?? 0) + 1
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
    
    func postComment(momentId: Int, content: String, replyToCommentId: Int? = nil) async {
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
        } catch {
            errorMessage = L10n.err("评论失败：", "Comment failed: ", error: error)
            print("❌ [Moments] 评论失败: \(error)")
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
    
    func deleteMoment(momentId: Int) async {
        do {
            try await apiService.deleteMomentAsync(momentId: momentId)
            
            moments.removeAll(where: { $0.id == momentId })
            commentsByMoment.removeValue(forKey: momentId)
            likesByMoment.removeValue(forKey: momentId)
        } catch {
            errorMessage = L10n.err("删除失败：", "Delete failed: ", error: error)
            print("❌ [Moments] 删除失败: \(error)")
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
