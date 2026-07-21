import Foundation
import Combine
import SwiftUI

class AuthViewModel: ObservableObject {
    @Published var isAuthenticated = false
    @Published var currentUser: User?
    @Published var isLoading = false
    @Published var errorMessage: String?
    
    private let apiService = APIService.shared
    private let accountManager = AccountManager.shared
    private var cancellables = Set<AnyCancellable>()
    
    init() {
        checkAuthStatus()
        observeWeChatAuth()
    }
    
    private static let currentUserCacheKey = "current_user"
    
    func checkAuthStatus() {
        ServerRegionRouter.ensureResolved()
        #if DEBUG
        print("🌐 [API] region=\(APIConfig.activeRegion.rawValue) base=\(APIConfig.currentBaseURL)")
        #endif
        if let token = UserDefaults.standard.string(forKey: "auth_token"), !token.isEmpty {
            apiService.setToken(token)
            if let cached: User = LocalDataCache.shared.load(User.self, forKey: Self.currentUserCacheKey) {
                currentUser = cached
                isAuthenticated = true
                CurrentUserManager.shared.setCurrentUserId(cached.id)
            }
            verifyToken()
        }
    }
    
    func verifyToken() {
        isLoading = true
        apiService.verifyToken()
            .flatMap { [apiService] response -> AnyPublisher<User, Error> in
                apiService.getUserProfile()
                    .map(\.user)
                    .catch { _ in Just(response.user).setFailureType(to: Error.self) }
                    .eraseToAnyPublisher()
            }
            .sink(
                receiveCompletion: { [weak self] completion in
                    self?.isLoading = false
                    if case .failure(let error) = completion {
                        self?.handleError(error)
                        self?.logout()
                    }
                },
                receiveValue: { [weak self] user in
                    LocalDataCache.shared.save(user, forKey: Self.currentUserCacheKey)
                    self?.currentUser = user
                    self?.isAuthenticated = true
                    self?.isLoading = false
                    
                    Task { @MainActor in
                        CurrentUserManager.shared.setCurrentUserId(user.id)
                    }
                    
                    if let token = UserDefaults.standard.string(forKey: "auth_token"), !token.isEmpty {
                        SocketService.shared.connect(token: token)
                    }
                    Task { @MainActor in
                        await PushTokenManager.shared.syncToServerIfPossible()
                    }
                }
            )
            .store(in: &cancellables)
    }
    
    func login(email: String, password: String) {
        isLoading = true
        errorMessage = nil
        
        apiService.login(email: email, password: password)
            .sink(
                receiveCompletion: { [weak self] completion in
                    self?.isLoading = false
                    if case .failure(let error) = completion {
                        self?.handleError(error)
                    }
                },
                receiveValue: { [weak self] response in
                    self?.completeLogin(response)
                }
            )
            .store(in: &cancellables)
    }

    func loginWithWeChat(code: String) {
        isLoading = true
        errorMessage = nil

        apiService.loginWithWeChat(code: code)
            .sink(
                receiveCompletion: { [weak self] completion in
                    self?.isLoading = false
                    if case .failure(let error) = completion {
                        self?.handleError(error)
                    }
                },
                receiveValue: { [weak self] response in
                    self?.completeLogin(response)
                }
            )
            .store(in: &cancellables)
    }

    func startWeChatLogin(privacyAgreed: Bool) {
        guard privacyAgreed else {
            errorMessage = L10n.raw("请先同意隐私政策", "Please agree to the privacy policy first.", lang: L10n.lang)
            return
        }
        guard WeChatBridge.isWeChatInstalled() else {
            errorMessage = L10n.raw("请先安装微信", "Please install WeChat first.", lang: L10n.lang)
            return
        }
        if !WeChatBridge.requestLogin() {
            errorMessage = L10n.raw(
                "无法调起微信，请确认已集成 WechatOpenSDK",
                "Cannot open WeChat. Please link WechatOpenSDK in Xcode.",
                lang: L10n.lang
            )
        } else {
            isLoading = true
            errorMessage = nil
        }
    }

    private func observeWeChatAuth() {
        NotificationCenter.default.publisher(for: .weChatAuthCodeReceived)
            .compactMap { $0.userInfo?["code"] as? String }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] code in
                self?.loginWithWeChat(code: code)
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: .weChatAuthFailed)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                self?.isLoading = false
                let message = notification.userInfo?["message"] as? String
                    ?? L10n.raw("微信授权失败", "WeChat authorization failed.", lang: L10n.lang)
                self?.errorMessage = message
            }
            .store(in: &cancellables)
    }

    private func completeLogin(_ response: AuthResponse) {
        LocalDataCache.shared.save(response.user, forKey: Self.currentUserCacheKey)
        saveAuth(response)
        currentUser = response.user
        isAuthenticated = true
        SocketService.shared.connect(token: response.token)
        Task { @MainActor in
            await PushTokenManager.shared.syncToServerIfPossible()
        }
        accountManager.saveAccount(
            email: response.user.email ?? "",
            nickname: response.user.nickname,
            avatar_url: response.user.avatar_url,
            token: response.token
        )
    }
    
    @Published var verificationCode: String = ""
    @Published var codeSent = false
    @Published var codeCountdown = 0
    @Published var sentCode: String? = nil // 开发环境显示验证码
    @Published var codeSentHint: String?
    
    func sendVerificationCode(email: String) {
        isLoading = true
        errorMessage = nil
        codeSentHint = nil
        
        apiService.sendVerificationCode(
            email: email,
            phone: nil,
            type: "email",
            lang: L10n.apiLanguageCode()
        )
            .sink(
                receiveCompletion: { [weak self] completion in
                    self?.isLoading = false
                    if case .failure(let error) = completion {
                        self?.handleError(error)
                    }
                },
                receiveValue: { [weak self] response in
                    self?.codeSent = true
                    self?.sentCode = response.code // 开发环境显示验证码
                    self?.codeSentHint = L10n.verificationCodeSentHint()
                    self?.startCountdown()
                    #if DEBUG
                    if let code = response.code {
                        print("✅ 验证码已发送（开发环境显示）: \(code)")
                    }
                    #endif
                }
            )
            .store(in: &cancellables)
    }
    
    private var countdownTimer: Timer?
    
    private func startCountdown() {
        codeCountdown = 60
        countdownTimer?.invalidate()
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            if self.codeCountdown > 0 {
                self.codeCountdown -= 1
            } else {
                self.countdownTimer?.invalidate()
                self.countdownTimer = nil
            }
        }
    }
    
    func register(email: String, password: String, nickname: String?, code: String) {
        isLoading = true
        errorMessage = nil
        
        #if DEBUG
        print("📝 Starting registration for: \(email)")
        #endif
        
        apiService.register(email: email, password: password, nickname: nickname, code: code, verifyType: "email")
            .sink(
                receiveCompletion: { [weak self] completion in
                    self?.isLoading = false
                    if case .failure(let error) = completion {
                        #if DEBUG
                        print("❌ Registration failed with error: \(error)")
                        print("❌ Error type: \(type(of: error))")
                        if let urlError = error as? URLError {
                            print("❌ URLError code: \(urlError.code.rawValue)")
                            print("❌ URLError description: \(urlError.localizedDescription)")
                        }
                        #endif
                        self?.handleError(error)
                    }
                },
                receiveValue: { [weak self] response in
                    #if DEBUG
                    print("✅ Registration successful")
                    #endif
                    self?.completeLogin(response)
                    // 重置验证码状态
                    self?.codeSent = false
                    self?.verificationCode = ""
                    self?.codeCountdown = 0
                }
            )
            .store(in: &cancellables)
    }
    
    func logout() {
        UserDefaults.standard.removeObject(forKey: "auth_token")
        LocalDataCache.shared.remove(forKey: Self.currentUserCacheKey)
        apiService.clearToken()
        SocketService.shared.disconnect()
        // 登出后按当前设备地域重新选服，便于海外/国内切换账号
        ServerRegionRouter.resetToDeviceRegion()
        // 清理与当前用户相关的内存状态，避免换号后数据/红点串号
        Task { @MainActor in
            CurrentUserManager.shared.currentUserId = nil
            FriendRequestUnreadManager.shared.reset()
        }
        isAuthenticated = false
        currentUser = nil
    }
    
    // MARK: - Account Deletion
    
    @Published var isDeletingAccount = false
    @Published var accountDeletionError: String?
    
    func deleteAccount() {
        isDeletingAccount = true
        accountDeletionError = nil
        
        Task { @MainActor in
            do {
                let response = try await apiService.deleteAccountAsync()
                print("✅ 账户删除成功: \(response.message)")
                
                // 删除成功后，清除所有本地数据并退出登录
                await MainActor.run {
                    // 清除所有本地存储
                    UserDefaults.standard.removeObject(forKey: "auth_token")
                    UserDefaults.standard.removeObject(forKey: "saved_accounts")
                    UserDefaults.standard.removeObject(forKey: "current_account_id")
                    
                    LocalDataCache.shared.remove(forKey: Self.currentUserCacheKey)
                    apiService.clearToken()
                    SocketService.shared.disconnect()
                    isAuthenticated = false
                    currentUser = nil
                    isDeletingAccount = false
                }
            } catch {
                await MainActor.run {
                    isDeletingAccount = false
                    accountDeletionError = error.localizedDescription
                    print("❌ 删除账户失败: \(error.localizedDescription)")
                }
            }
        }
    }
    
    // MARK: - Forgot Password
    
    @Published var resetPasswordCodeSent = false
    @Published var resetPasswordCodeCountdown = 0
    @Published var resetPasswordSentCode: String? = nil
    /// 重置密码成功标志（View 据此关闭页面，避免用固定延时盲目 dismiss）
    @Published var resetPasswordSuccess = false
    
    func sendResetPasswordCode(email: String) {
        isLoading = true
        errorMessage = nil
        codeSentHint = nil
        
        apiService.sendResetPasswordCode(email: email, lang: L10n.apiLanguageCode())
            .sink(
                receiveCompletion: { [weak self] completion in
                    self?.isLoading = false
                    if case .failure(let error) = completion {
                        self?.handleError(error)
                    }
                },
                receiveValue: { [weak self] response in
                    self?.resetPasswordCodeSent = true
                    self?.resetPasswordSentCode = response.code
                    self?.codeSentHint = L10n.verificationCodeSentHint()
                    self?.startResetPasswordCountdown()
                    #if DEBUG
                    if let code = response.code {
                        print("✅ 重置密码验证码已发送（开发环境显示）: \(code)")
                    }
                    #endif
                }
            )
            .store(in: &cancellables)
    }
    
    private var resetPasswordCountdownTimer: Timer?
    
    private func startResetPasswordCountdown() {
        resetPasswordCodeCountdown = 60
        resetPasswordCountdownTimer?.invalidate()
        resetPasswordCountdownTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            if self.resetPasswordCodeCountdown > 0 {
                self.resetPasswordCodeCountdown -= 1
            } else {
                self.resetPasswordCountdownTimer?.invalidate()
                self.resetPasswordCountdownTimer = nil
            }
        }
    }
    
    func resetPassword(email: String, code: String, newPassword: String) {
        isLoading = true
        errorMessage = nil
        
        apiService.resetPassword(email: email, code: code, newPassword: newPassword)
            .sink(
                receiveCompletion: { [weak self] completion in
                    self?.isLoading = false
                    if case .failure(let error) = completion {
                        self?.handleError(error)
                    }
                },
                receiveValue: { [weak self] response in
                    self?.errorMessage = nil
                    // 重置状态
                    self?.resetPasswordCodeSent = false
                    self?.resetPasswordCodeCountdown = 0
                    self?.resetPasswordSentCode = nil
                    self?.resetPasswordSuccess = true
                }
            )
            .store(in: &cancellables)
    }
    
    private func saveAuth(_ response: AuthResponse) {
        UserDefaults.standard.set(response.token, forKey: "auth_token")
        apiService.setToken(response.token)
    }
    
    private func handleError(_ error: Error) {
        #if DEBUG
        print("Auth Error: \(error)")
        #endif

        if let apiError = error as? APIError {
            errorMessage = apiError.localizedMessage
            return
        }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet:
                errorMessage = L10n.raw("网络连接失败，请检查网络", "No internet connection. Please check your network.", lang: L10n.lang)
            case .timedOut:
                errorMessage = L10n.raw("请求超时，请稍后重试", "Request timed out. Please try again.", lang: L10n.lang)
            case .secureConnectionFailed:
                errorMessage = L10n.raw("安全连接失败，请检查网络设置", "Secure connection failed. Please check network settings.", lang: L10n.lang)
            case .serverCertificateUntrusted:
                errorMessage = L10n.raw("服务器证书验证失败", "Server certificate verification failed.", lang: L10n.lang)
            case .serverCertificateHasBadDate:
                errorMessage = L10n.raw("服务器证书已过期", "Server certificate has expired.", lang: L10n.lang)
            default:
                errorMessage = L10n.err("发生错误：", "Error: ", error: urlError)
            }
            return
        }
        if error is DecodingError {
            errorMessage = L10n.raw("数据解析失败，请检查网络连接", "Failed to parse response. Please check your network.", lang: L10n.lang)
            return
        }
        errorMessage = L10n.err("操作失败：", "Operation failed: ", error: error)
    }
}
