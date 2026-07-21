import Foundation

extension APIService {
    func getLiveFeedAsync() async throws -> LiveFeedResponse {
        try await requestPublic(endpoint: "/live/feed", method: "GET", body: nil as Data?).async()
    }

    func getLiveRoomAsync(roomId: Int) async throws -> LiveRoomResponse {
        try await requestPublic(endpoint: "/live/\(roomId)", method: "GET", body: nil as Data?).async()
    }

    func startLiveAsync(title: String, coverUrl: String? = nil) async throws -> LiveStartResponse {
        var payload: [String: Any] = ["title": title]
        if let coverUrl, !coverUrl.isEmpty {
            payload["cover_url"] = coverUrl
        }
        let data = try JSONSerialization.data(withJSONObject: payload)
        return try await requestPublic(endpoint: "/live/start", method: "POST", body: data).async()
    }

    func joinLiveAsync(roomId: Int) async throws -> LiveJoinResponse {
        try await requestPublic(endpoint: "/live/\(roomId)/join", method: "POST", body: nil as Data?).async()
    }

    func leaveLiveAsync(roomId: Int) async throws {
        _ = try await requestPublic(endpoint: "/live/\(roomId)/leave", method: "POST", body: nil as Data?).async() as DeleteResponse
    }

    func endLiveAsync(roomId: Int) async throws -> DeleteResponse {
        try await requestPublic(endpoint: "/live/\(roomId)/end", method: "POST", body: nil as Data?).async()
    }

    func getLiveCommentsAsync(roomId: Int, limit: Int = 50) async throws -> LiveCommentsResponse {
        try await requestPublic(endpoint: "/live/\(roomId)/comments?limit=\(limit)", method: "GET", body: nil as Data?).async()
    }

    func postLiveCommentAsync(roomId: Int, content: String) async throws -> LiveCommentResponse {
        let data = try JSONSerialization.data(withJSONObject: ["content": content])
        return try await requestPublic(endpoint: "/live/\(roomId)/comments", method: "POST", body: data).async()
    }

    func requestLiveMicAsync(roomId: Int) async throws {
        _ = try await requestPublic(endpoint: "/live/\(roomId)/mic/request", method: "POST", body: nil as Data?).async() as DeleteResponse
    }

    func acceptLiveMicAsync(roomId: Int, userId: Int) async throws -> LiveRoomResponse {
        let data = try JSONSerialization.data(withJSONObject: ["user_id": userId])
        return try await requestPublic(endpoint: "/live/\(roomId)/mic/accept", method: "POST", body: data).async()
    }

    func rejectLiveMicAsync(roomId: Int, userId: Int) async throws {
        let data = try JSONSerialization.data(withJSONObject: ["user_id": userId])
        _ = try await requestPublic(endpoint: "/live/\(roomId)/mic/reject", method: "POST", body: data).async() as DeleteResponse
    }

    func endLiveMicAsync(roomId: Int) async throws {
        _ = try await requestPublic(endpoint: "/live/\(roomId)/mic/end", method: "POST", body: nil as Data?).async() as DeleteResponse
    }
}
