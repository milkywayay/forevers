import Foundation
import Combine
import UIKit

@MainActor
final class PushTokenManager {
    static let shared = PushTokenManager()

    private let key = "apns_device_token"
    private var isSyncing = false

    var tokenString: String? {
        UserDefaults.standard.string(forKey: key)
    }

    func setDeviceToken(_ tokenData: Data) {
        let token = tokenData.map { String(format: "%02x", $0) }.joined()
        UserDefaults.standard.set(token, forKey: key)
        Task { await syncToServerIfPossible() }
    }

    func syncToServerIfPossible() async {
        guard !isSyncing else { return }
        guard let token = tokenString, !token.isEmpty else {
            await ensureRemoteNotificationsRegistered()
            return
        }
        guard let auth = UserDefaults.standard.string(forKey: "auth_token"), !auth.isEmpty else { return }

        isSyncing = true
        defer { isSyncing = false }

        APIService.shared.setToken(auth)

        do {
            _ = try await APIService.shared.updateAPNSDeviceTokenAsync(token: token)
            #if DEBUG
            print("🔔 [Push] deviceToken 已同步到服务器")
            #endif
        } catch {
            #if DEBUG
            print("🔔 [Push] 同步 deviceToken 失败: \(error.localizedDescription)")
            #endif
        }
        await ensureRemoteNotificationsRegistered()
    }

    /// 已授权通知时重新向系统注册，确保能收到锁屏 APNs
    func ensureRemoteNotificationsRegistered() async {
        let status = await NotificationService.shared.checkAuthorizationStatus()
        guard status == .authorized else { return }
        UIApplication.shared.registerForRemoteNotifications()
    }
}

