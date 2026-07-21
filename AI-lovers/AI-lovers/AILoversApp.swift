import SwiftUI

@main
struct AILoversApp: App {
    init() {
        ServerRegionRouter.ensureResolved()
        NavigationControllerTabBarHider.installIfNeeded()
    }
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var authViewModel = AuthViewModel()
    @StateObject private var languageSettings = AppLanguageSettings()
    @Environment(\.scenePhase) private var scenePhase
    @State private var showMemAuthSheet = false
    @State private var showRuanzhuAuthSheet = false

    var body: some Scene {
        WindowGroup {
            Group {
                if authViewModel.isAuthenticated {
                    MainTabView()
                        .environmentObject(authViewModel)
                        .onAppear {
                            Task {
                                await PushTokenManager.shared.syncToServerIfPossible()
                                let notificationsVM = NotificationsViewModel()
                                await notificationsVM.refreshUnreadCount()
                            }
                        }
                } else {
                    LoginView()
                        .environmentObject(authViewModel)
                }
            }
            .environmentObject(languageSettings)
            .environment(\.locale, languageSettings.current.locale ?? Locale.current)
            .id(languageSettings.current.rawValue)
            .sheet(isPresented: $showMemAuthSheet) {
                FushengAuthView(callbackScheme: "mem", appDisplayName: L10n.raw("浮生寰员", "Fusheng Member", lang: languageSettings.current))
                    .environmentObject(languageSettings)
            }
            .sheet(isPresented: $showRuanzhuAuthSheet) {
                FushengAuthView(callbackScheme: "ruanzhu", appDisplayName: L10n.raw("浮生寰代", "Fusheng Assistant", lang: languageSettings.current))
                    .environmentObject(languageSettings)
            }
            .onOpenURL { url in
                if WeChatBridge.handleOpenURL(url) {
                    return
                }
                if url.scheme == "forevers", url.host == "safepay" || url.host == "pay" {
                    NotificationCenter.default.post(name: NSNotification.Name("PaymentReturn"), object: nil, userInfo: ["url": url.absoluteString])
                    return
                }
                if let userId = UserQRCode.parseUserId(from: url.absoluteString) {
                    NotificationCenter.default.post(
                        name: NSNotification.Name("OpenUserFromQRCode"),
                        object: nil,
                        userInfo: ["userId": userId]
                    )
                    return
                }
                if url.scheme == "forevers", url.host == "auth" {
                    if url.query?.contains("callback=mem") == true {
                        showMemAuthSheet = true
                    } else if url.query?.contains("callback=ruanzhu") == true {
                        showRuanzhuAuthSheet = true
                    }
                }
            }
        }
        .onChange(of: scenePhase) { newPhase in
            if newPhase == .active && authViewModel.isAuthenticated {
                Task { await PushTokenManager.shared.syncToServerIfPossible() }
                // 从后台回到前台时通知刷新会话/消息，避免真机在后台期间漏收 Socket 导致列表不更新
                NotificationCenter.default.post(name: NSNotification.Name("AppDidBecomeActive"), object: nil)
            }
        }
    }
}
