import Foundation
import Combine

// MARK: - Moments (朋友圈) 异步方法扩展
extension APIService {
    // 获取朋友圈列表
    func getMomentsAsync(page: Int = 1, limit: Int = 20) async throws -> MomentsResponse {
        return try await getMoments(page: page, limit: limit).async()
    }

    // 我的发布
    func getMyMomentsAsync(page: Int = 1, limit: Int = 20) async throws -> MomentsResponse {
        return try await requestPublic(endpoint: "/moments/mine?page=\(page)&limit=\(limit)").async()
    }

    // 我点赞过的朋友圈
    func getMyLikedMomentsAsync(page: Int = 1, limit: Int = 20) async throws -> MomentsResponse {
        return try await requestPublic(endpoint: "/moments/my-likes?page=\(page)&limit=\(limit)").async()
    }

    // 我评论过的朋友圈
    func getMyCommentedMomentsAsync(page: Int = 1, limit: Int = 20) async throws -> MomentsResponse {
        return try await requestPublic(endpoint: "/moments/my-comments?page=\(page)&limit=\(limit)").async()
    }

    // 指定用户的朋友圈（用于“TA的朋友圈”）
    func getUserMomentsAsync(userId: Int, page: Int = 1, limit: Int = 20) async throws -> MomentsResponse {
        return try await requestPublic(endpoint: "/moments/user/\(userId)?page=\(page)&limit=\(limit)").async()
    }
    
    // 创建朋友圈
    func createMomentAsync(content: String?, images: [String]?, videoUrl: String?, videoThumbnail: String? = nil, location: String?) async throws -> MomentResponse {
        var body: [String: Any] = [:]
        if let content = content { body["content"] = content }
        if let images = images { body["images"] = images }
        if let videoUrl = videoUrl { body["video_url"] = videoUrl }
        if let videoThumbnail = videoThumbnail { body["video_thumbnail"] = videoThumbnail }
        if let location = location { body["location"] = location }
        let data = try? JSONSerialization.data(withJSONObject: body)
        return try await requestPublic(endpoint: "/moments", method: "POST", body: data).async()
    }
    
    // 点赞/取消点赞
    func likeMomentAsync(momentId: Int) async throws -> LikeResponse {
        return try await likeMoment(momentId: momentId).async()
    }
    
    // 获取点赞列表
    func getMomentLikesAsync(momentId: Int) async throws -> MomentLikesResponse {
        return try await requestPublic(endpoint: "/moments/\(momentId)/likes").async()
    }
    
    // 评论
    func commentMomentAsync(momentId: Int, content: String, replyToCommentId: Int? = nil) async throws -> CommentResponse {
        var body: [String: Any] = ["content": content]
        if let replyToCommentId = replyToCommentId {
            body["reply_to_comment_id"] = replyToCommentId
        }
        let data = try? JSONSerialization.data(withJSONObject: body)
        return try await requestPublic(endpoint: "/moments/\(momentId)/comments", method: "POST", body: data).async()
    }
    
    // 获取评论列表
    func getMomentCommentsAsync(momentId: Int) async throws -> MomentCommentsResponse {
        return try await getMomentComments(momentId: momentId).async()
    }
    
    // 删除朋友圈
    func deleteMomentAsync(momentId: Int) async throws -> DeleteResponse {
        return try await deleteMoment(momentId: momentId).async()
    }
    
    // 删除评论
    func deleteCommentAsync(momentId: Int, commentId: Int) async throws -> DeleteResponse {
        return try await requestPublic(endpoint: "/moments/\(momentId)/comments/\(commentId)", method: "DELETE").async()
    }
    
    // 获取已删除但允许AI评论的好友
    func getDeletedFriendsAsync() async throws -> FriendshipsResponse {
        return try await requestPublic(endpoint: "/friendship/deleted-ai-enabled").async()
    }
    
    // 生成AI评论
    func generateAICommentAsync(momentId: Int, friendId: Int, lang: String? = nil) async throws -> CommentResponse {
        var bodyDict: [String: Any] = ["friend_id": friendId]
        if let lang = lang {
            bodyDict["lang"] = lang
        }
        let body = try? JSONSerialization.data(withJSONObject: bodyDict)
        return try await requestPublic(endpoint: "/moments/\(momentId)/ai-comment", method: "POST", body: body).async()
    }
}

// MARK: - 朋友圈响应模型