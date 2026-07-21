import Foundation
import Combine
import UIKit

@MainActor
final class PushTokenManager {
    static let shared = PushTokenManager()

    private let key = "apns_device_token"
    private let syncedKey = "apns_device_token_synced_fingerprint"
    private var isSyncing = false

    var tokenString: String? {
        UserDefaults.standard.string(forKey: key)
    }

    /// Xcode Debug → sandbox；Release/TestFlight/App Store → production
    var apnsEnv: String {
        #if DEBUG
        return "sandbox"
        #else
        return "production"
        #endif
    }

    var bundleId: String {
        Bundle.main.bundleIdentifier ?? ""
    }

    private var fingerprint: String {
        "\(tokenString ?? "")|\(apnsEnv)|\(bundleId)"
    }

    func setDeviceToken(_ tokenData: Data) {
        let token = tokenData.map { String(format: "%02x", $0) }.joined()
        UserDefaults.standard.set(token, forKey: key)
        UserDefaults.standard.removeObject(forKey: syncedKey)
        Task { await syncToServerIfPossible(force: true) }
    }

    func syncToServerIfPossible(force: Bool = false) async {
        guard !isSyncing else { return }
        guard let token = tokenString, !token.isEmpty else {
            await ensureRemoteNotificationsRegistered()
            return
        }
        guard let auth = UserDefaults.standard.string(forKey: "auth_token"), !auth.isEmpty else { return }

        if !force, UserDefaults.standard.string(forKey: syncedKey) == fingerprint {
            await ensureRemoteNotificationsRegistered()
            return
        }

        isSyncing = true
        defer { isSyncing = false }

        APIService.shared.setToken(auth)

        do {
            _ = try await APIService.shared.updateAPNSDeviceTokenAsync(
                token: token,
                env: apnsEnv,
                bundleId: bundleId
            )
            UserDefaults.standard.set(fingerprint, forKey: syncedKey)
            #if DEBUG
            print("🔔 [Push] deviceToken 已同步 env=\(apnsEnv) bundle=\(bundleId) len=\(token.count)")
            #endif
        } catch {
            #if DEBUG
            print("🔔 [Push] 同步 deviceToken 失败: \(error.localizedDescription)")
            #endif
        }
        await ensureRemoteNotificationsRegistered()
    }

    func ensureRemoteNotificationsRegistered() async {
        let status = await NotificationService.shared.checkAuthorizationStatus()
        guard status == .authorized else { return }
        UIApplication.shared.registerForRemoteNotifications()
    }
}
