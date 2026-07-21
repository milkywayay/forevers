import UIKit
import UserNotifications

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil) -> Bool {
        // 全局导航栏样式（参考 X：紧凑顶栏、细分割线、无大标题）
        let navBar = UINavigationBar.appearance()
        navBar.prefersLargeTitles = false
        navBar.isTranslucent = true
        navBar.standardAppearance.configureWithDefaultBackground()
        navBar.standardAppearance.shadowColor = UIColor.separator
        navBar.standardAppearance.shadowImage = UIImage()
        navBar.scrollEdgeAppearance = navBar.standardAppearance
        navBar.compactAppearance = navBar.standardAppearance
        navBar.titleTextAttributes = [.foregroundColor: UIColor.label, .font: UIFont.systemFont(ofSize: 17, weight: .semibold)]
        navBar.largeTitleTextAttributes = [.foregroundColor: UIColor.label]
        navBar.tintColor = UIColor(red: 0.03, green: 0.76, blue: 0.38, alpha: 1) // 默认强调色 #07C160
        // Tab 栏：X 风格细线顶边
        let tabBar = UITabBar.appearance()
        tabBar.isTranslucent = true
        tabBar.standardAppearance.configureWithDefaultBackground()
        tabBar.standardAppearance.shadowColor = UIColor.separator
        tabBar.standardAppearance.shadowImage = UIImage()
        tabBar.scrollEdgeAppearance = tabBar.standardAppearance
        
        // 使用 NotificationService 统一管理通知
        Task { @MainActor in
            // 注册通知分类和操作
            NotificationService.shared.registerNotificationCategories()
            
            // 请求通知权限
            let granted = await NotificationService.shared.requestAuthorization()
            if granted {
                DispatchQueue.main.async {
                    application.registerForRemoteNotifications()
                }
            }
        }
        _ = WeChatBridge.registerApp()
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        #if DEBUG
        print("🔔 [Push] didRegister token bytes=\(deviceToken.count)")
        #endif
        Task { @MainActor in
            PushTokenManager.shared.setDeviceToken(deviceToken)
        }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        #if DEBUG
        print("🔔 [Push] didFailToRegister: \(error.localizedDescription)")
        #endif
    }

    func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        if WeChatBridge.handleOpenURL(url) {
            return true
        }
        return false
    }
}

