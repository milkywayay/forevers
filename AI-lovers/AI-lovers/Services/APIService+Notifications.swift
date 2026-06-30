import Foundation
import Combine

// MARK: - Notifications (站内通知) 异步方法扩展
extension APIService {
    func getNotificationsAsync(page: Int = 1, limit: Int = 20, unreadOnly: Bool = false) async throws -> NotificationsResponse {
        let u = unreadOnly ? "true" : "false"
        return try await requestPublic(endpoint: "/notifications?page=\(page)&limit=\(limit)&unreadOnly=\(u)").async()
    }

    func markNotificationReadAsync(id: Int) async throws -> DeleteResponse {
        return try await requestPublic(endpoint: "/notifications/\(id)/read", method: "POST", body: nil).async()
    }

    func markAllNotificationsReadAsync() async throws -> DeleteResponse {
        return try await requestPublic(endpoint: "/notifications/read-all", method: "POST", body: nil).async()
    }
}

