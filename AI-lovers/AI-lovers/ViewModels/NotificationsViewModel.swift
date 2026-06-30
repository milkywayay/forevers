import Foundation
import Combine

@MainActor
final class NotificationsViewModel: ObservableObject {
    @Published var notifications: [AppNotification] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var unreadCount: Int = 0

    @Published var currentPage: Int = 1
    @Published var totalPages: Int = 1
    @Published var hasMorePages: Bool = true

    private let apiService = APIService.shared

    func refreshUnreadCount() async {
        do {
            let resp = try await apiService.getNotificationsAsync(page: 1, limit: 1)
            unreadCount = resp.unread_count
            // 更新角标
            NotificationService.shared.updateBadge(count: unreadCount)
        } catch {
            // 静默失败
        }
    }

    func load(page: Int = 1) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let resp = try await apiService.getNotificationsAsync(page: page, limit: 20)
            if page == 1 {
                notifications = resp.notifications
            } else {
                notifications.append(contentsOf: resp.notifications)
            }
            unreadCount = resp.unread_count
            // 更新角标
            NotificationService.shared.updateBadge(count: unreadCount)
            currentPage = resp.pagination.page
            totalPages = resp.pagination.totalPages
            hasMorePages = currentPage < totalPages
        } catch {
            errorMessage = L10n.err("加载通知失败：", "Failed to load notifications: ", error: error)
        }
    }

    func loadMoreIfNeeded(currentId: Int?) async {
        guard let currentId,
              hasMorePages,
              !isLoading,
              notifications.last?.id == currentId else { return }
        await load(page: currentPage + 1)
    }

    func markRead(id: Int) async {
        do {
            _ = try await apiService.markNotificationReadAsync(id: id)
            await refreshUnreadCount()
        } catch {
            // 静默
        }
    }

    func markAllRead() async {
        do {
            _ = try await apiService.markAllNotificationsReadAsync()
            await load(page: 1)
        } catch {
            // 静默
        }
    }

    /// 本地移除通知（后端暂无 DELETE 接口）
    func removeLocally(id: Int) {
        notifications.removeAll { $0.id == id }
        if unreadCount > 0 { unreadCount -= 1 }
        NotificationService.shared.updateBadge(count: unreadCount)
    }
}

