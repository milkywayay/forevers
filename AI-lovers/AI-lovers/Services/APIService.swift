import Foundation
import Combine
import Security
import CFNetwork

class APIService: NSObject, URLSessionDelegate {
    static let shared = APIService()
    
    var session: URLSession!
    private var token: String?
    
    override init() {
        super.init()
        let config = URLSessionConfiguration.default
        
        // 默认超时：给上传/AI 留足时间（AI 生成可能 > 60s）
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 600
        
        // 不使用系统代理，直连 API 服务器，避免本地代理（如 127.0.0.1:7890）导致 TLS 握手被重置
        let proxyDict: [String: Any] = [
            kCFNetworkProxiesHTTPEnable as String: false,
            "kCFNetworkProxiesHTTPSEnable": false  // iOS 上常量不可用，用字符串 key
        ]
        config.connectionProxyDictionary = proxyDict
        
        // 创建URLSession时确保delegate正确设置
        self.session = URLSession(configuration: config, delegate: self, delegateQueue: OperationQueue.main)
        
        #if DEBUG
        print("🔧 APIService initialized")
        print("🔧 Session delegate set: \(session.delegate != nil)")
        print("🔧 Base URL: \(APIConfig.currentBaseURL)")
        print("🔧 Socket URL: \(APIConfig.currentSocketURL)")
        print("🔧 Server region: \(APIConfig.activeRegion.rawValue)")
        #endif
    }
    
    // MARK: - URLSessionDelegate (SSL证书验证)
    
    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge, completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        #if DEBUG
        print(String(repeating: "=", count: 50))
        print("🔒 SSL/TLS Challenge Received")
        print("🔒 Authentication method: \(challenge.protectionSpace.authenticationMethod)")
        print("🔒 Host: \(challenge.protectionSpace.host)")
        print("🔒 Port: \(challenge.protectionSpace.port)")
        print("🔒 Protocol: \(challenge.protectionSpace.protocol ?? "unknown")")
        print("🔒 Realm: \(challenge.protectionSpace.realm ?? "none")")
        print("🔒 Previous failure count: \(challenge.previousFailureCount)")
        #endif
        
        // 处理SSL证书验证
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust else {
            #if DEBUG
            print("⚠️ Not a server trust challenge, using default handling")
            #endif
            completionHandler(.performDefaultHandling, nil)
            return
        }
        
        guard let serverTrust = challenge.protectionSpace.serverTrust else {
            #if DEBUG
            print("❌ No server trust available")
            #endif
            completionHandler(.performDefaultHandling, nil)
            return
        }
        
        let host = challenge.protectionSpace.host
        
        // 正式版与调试版信任本应用后端主机（精确匹配 / 后缀边界，含硅谷 IP）
        if APIConfig.isTrustedAPIHost(host) {
            #if DEBUG
            print("✅ [SSL] Accepting certificate for: \(host)")
            #endif
            let credential = URLCredential(trust: serverTrust)
            completionHandler(.useCredential, credential)
            return
        }
        
        #if DEBUG
        print("🔒 Processing server trust for host: \(host)")
        
        // 获取证书信息
        var certCount: CFIndex = 0
        certCount = SecTrustGetCertificateCount(serverTrust)
        print("🔒 Certificate count: \(certCount)")
        
        if certCount > 0 {
            if let serverCert = SecTrustGetCertificateAtIndex(serverTrust, 0) {
                var certName: CFString?
                let status = SecCertificateCopyCommonName(serverCert, &certName)
                if status == errSecSuccess, let name = certName {
                    print("🔒 Certificate CN: \(name)")
                } else {
                    print("🔒 Could not get certificate CN, status: \(status)")
                }
                
                // 获取证书的Subject
                let certData = SecCertificateCopyData(serverCert)
                print("🔒 Certificate data length: \(CFDataGetLength(certData))")
            }
        }
        
        // 在评估之前先设置信任例外（关键步骤）
        // 这样可以避免系统级ATS验证失败
        if let exceptions = SecTrustCopyExceptions(serverTrust) {
            let setResult = SecTrustSetExceptions(serverTrust, exceptions)
            print("🔒 SecTrustSetExceptions result: \(setResult)")
        } else {
            print("⚠️ Could not copy trust exceptions")
        }
        
        // 检查信任评估结果
        var secresult = SecTrustResultType.invalid
        let secstatus = SecTrustEvaluate(serverTrust, &secresult)
        print("🔒 Trust evaluation status: \(secstatus)")
        print("🔒 Trust result: \(secresult.rawValue)")
        
        // 如果评估仍然失败，尝试使用自定义策略
        if secstatus != errSecSuccess || (secresult != .unspecified && secresult != .proceed && secresult != .recoverableTrustFailure) {
            print("⚠️ Trust evaluation failed, attempting custom policy")
            // 创建自定义策略，允许域名不匹配
            let policies = NSArray(object: SecPolicyCreateSSL(true, host as CFString))
            SecTrustSetPolicies(serverTrust, policies)
            
            // 重新评估
            var newResult = SecTrustResultType.invalid
            let newStatus = SecTrustEvaluate(serverTrust, &newResult)
            print("🔒 Re-evaluation with custom policy: status=\(newStatus), result=\(newResult.rawValue)")
        }
        #endif
        
        #if DEBUG
        print("⚠️ Using default handling for host: \(host)")
        print(String(repeating: "=", count: 50))
        #endif
        
        // 其他情况使用默认验证
        completionHandler(.performDefaultHandling, nil)
    }
    
    func setToken(_ token: String) {
        self.token = token
    }
    
    func clearToken() {
        self.token = nil
    }
    
    // 公共请求方法，供扩展使用
    func requestPublic<T: Decodable>(
        endpoint: String,
        method: String = "GET",
        body: Data? = nil
    ) -> AnyPublisher<T, Error> {
        return request(endpoint: endpoint, method: method, body: body)
    }
    
    private func request<T: Decodable>(
        endpoint: String,
        method: String = "GET",
        body: Data? = nil
    ) -> AnyPublisher<T, Error> {
        guard let url = URL(string: "\(APIConfig.currentBaseURL)\(endpoint)") else {
            #if DEBUG
            print("❌ Invalid URL: \(APIConfig.currentBaseURL)\(endpoint)")
            #endif
            return Fail(error: URLError(.badURL))
                .eraseToAnyPublisher()
        }
        
        #if DEBUG
        print("🌐 Making \(method) request to: \(url.absoluteString)")
        print("🌐 Session delegate: \(session.delegate != nil ? "✅ Set" : "❌ Not set")")
        #endif
        
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        // 按接口类型设置更合适的超时（覆盖 session 默认超时）
        if endpoint.contains("/ai/generate-reply") {
            // AI 生成：允许更长时间（避免 iOS 侧 timedOut）
            request.timeoutInterval = 180
        } else if endpoint.contains("/upload/") {
            // 上传：网络慢/文件大时放宽
            request.timeoutInterval = 300
        } else {
            request.timeoutInterval = 60
        }
        
        if let token = token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        
        if let body = body {
            request.httpBody = body
            #if DEBUG
            if let bodyString = String(data: body, encoding: .utf8) {
                print("🌐 Request body: \(bodyString)")
            }
            #endif
        }
        
        return session.dataTaskPublisher(for: request)
            .handleEvents(
                receiveSubscription: { _ in
                    #if DEBUG
                    print("🌐 Request started")
                    #endif
                },
                receiveOutput: { output in
                    #if DEBUG
                    print("🌐 Received response")
                    if let httpResponse = output.response as? HTTPURLResponse {
                        print("🌐 Status code: \(httpResponse.statusCode)")
                        print("🌐 Headers: \(httpResponse.allHeaderFields)")
                    }
                    // 对于搜索请求，打印原始响应数据
                    if endpoint.contains("/user/search") {
                        if let dataString = String(data: output.data, encoding: .utf8) {
                            print("🔍 [APIService] 搜索API原始响应数据:")
                            print("   \(dataString)")
                        }
                    }
                    #endif
                },
                receiveCompletion: { completion in
                    #if DEBUG
                    switch completion {
                    case .finished:
                        print("🌐 Request completed successfully")
                    case .failure(let error):
                        print("❌ Request failed with error: \(error)")
                        print("❌ Error type: \(type(of: error))")
                        if let urlError = error as? URLError {
                            print("❌ URLError code: \(urlError.code.rawValue)")
                            print("❌ URLError description: \(urlError.localizedDescription)")
                            if let underlyingError = (urlError as NSError).userInfo[NSUnderlyingErrorKey] {
                                print("❌ Underlying error: \(underlyingError)")
                            }
                        }
                        if let nsError = error as NSError? {
                            print("❌ NSError domain: \(nsError.domain)")
                            print("❌ NSError code: \(nsError.code)")
                            print("❌ NSError userInfo: \(nsError.userInfo)")
                        }
                    }
                    #endif
                }
            )
            .tryMap { output -> Data in
                guard let httpResponse = output.response as? HTTPURLResponse else {
                    #if DEBUG
                    print("❌ Invalid HTTP response")
                    #endif
                    throw URLError(.badServerResponse)
                }
                
                // 打印响应数据用于调试
                #if DEBUG
                if let dataString = String(data: output.data, encoding: .utf8) {
                    // 对于搜索请求，详细打印响应
                    if endpoint.contains("/user/search") {
                        print("🔍 [APIService] 搜索API响应详情:")
                        print("   - HTTP状态码: \(httpResponse.statusCode)")
                        print("   - 响应数据: \(dataString)")
                    } else {
                        print("📦 API Response (\(httpResponse.statusCode)): \(dataString)")
                    }
                }
                #endif
                
                // 检查HTTP状态码
                guard (200...299).contains(httpResponse.statusCode) else {
                    // 尝试解析错误消息
                    let isEn = AppLanguage.en == L10n.effectiveLanguage(from: AppLanguageSettings.currentLanguage)
                    if let errorDict = try? JSONSerialization.jsonObject(with: output.data) as? [String: Any] {
                        let errorMessage = errorDict["error"] as? String ?? (isEn ? "Unknown error" : "未知错误")
                        let errorCode = errorDict["code"] as? String
                        
                        #if DEBUG
                        print("📦 API错误: \(errorMessage), 代码: \(errorCode ?? "无"), 状态码: \(httpResponse.statusCode)")
                        #endif
                        
                        throw APIError(statusCode: httpResponse.statusCode, message: errorMessage, code: errorCode)
                    }
                    
                    throw APIError(statusCode: httpResponse.statusCode, message: isEn ? "Request failed (\(httpResponse.statusCode))" : "请求失败，状态码: \(httpResponse.statusCode)")
                }
                
                return output.data
            }
            .decode(type: T.self, decoder: JSONDecoder())
            .handleEvents(
                receiveOutput: { (decoded: T) in
                    #if DEBUG
                    // 对于搜索响应，打印解析后的数据
                    if endpoint.contains("/user/search") {
                        // 使用反射或类型检查
                        if let usersResponse = decoded as? UsersResponse {
                            print("🔍 [APIService] 搜索响应解析成功:")
                            print("   - 解析后用户数: \(usersResponse.users.count)")
                            if usersResponse.users.isEmpty {
                                print("   ⚠️  解析后的用户列表为空！")
                            } else {
                                usersResponse.users.enumerated().forEach { index, user in
                                    print("     [\(index + 1)] ID: \(user.id), 昵称: \"\(user.nickname ?? "(无)")\", 头像: \(user.avatar_url ?? "(无)")")
                                }
                            }
                        } else {
                            print("⚠️ [APIService] 搜索响应类型不匹配，实际类型: \(type(of: decoded))")
                        }
                    }
                    #endif
                },
                receiveCompletion: { completion in
                    #if DEBUG
                    if case .failure(let error) = completion {
                        if endpoint.contains("/user/search") {
                            print("❌ [APIService] 搜索响应解析失败:")
                            print("   - 错误: \(error.localizedDescription)")
                            print("   - 错误类型: \(type(of: error))")
                            if let decodingError = error as? DecodingError {
                                print("   - 解码错误详情: \(decodingError)")
                                switch decodingError {
                                case .dataCorrupted(let context):
                                    print("     - 数据损坏: \(context.debugDescription)")
                                case .keyNotFound(let key, let context):
                                    print("     - 缺少键: \(key.stringValue), 路径: \(context.codingPath)")
                                case .typeMismatch(let type, let context):
                                    print("     - 类型不匹配: \(type), 路径: \(context.codingPath)")
                                case .valueNotFound(let type, let context):
                                    print("     - 值未找到: \(type), 路径: \(context.codingPath)")
                                @unknown default:
                                    print("     - 未知解码错误")
                                }
                            }
                        }
                    }
                    #endif
                }
            )
            .receive(on: DispatchQueue.main)
            .eraseToAnyPublisher()
    }
    
    // MARK: - Auth
    
    func sendVerificationCode(email: String?, phone: String?, type: String = "email", lang: String? = nil) -> AnyPublisher<SendCodeResponse, Error> {
        var bodyDict: [String: Any] = ["type": type]
        if let email = email {
            bodyDict["email"] = email
        }
        if let phone = phone {
            bodyDict["phone"] = phone
        }
        if let lang = lang {
            bodyDict["lang"] = lang
        }
        let body = try? JSONSerialization.data(withJSONObject: bodyDict)
        return request(endpoint: "/auth/send-code", method: "POST", body: body)
    }
    
    func register(email: String, password: String, nickname: String?, code: String, verifyType: String = "email") -> AnyPublisher<AuthResponse, Error> {
        var bodyDict: [String: Any] = [
            "email": email,
            "password": password,
            "code": code,
            "verifyType": verifyType
        ]
        if let nickname = nickname {
            bodyDict["nickname"] = nickname
        }
        let body = try? JSONSerialization.data(withJSONObject: bodyDict)
        return request(endpoint: "/auth/register", method: "POST", body: body)
    }
    
    func login(email: String, password: String) -> AnyPublisher<AuthResponse, Error> {
        let bodyDict: [String: Any] = [
            "email": email,
            "password": password
        ]
        let body = try? JSONSerialization.data(withJSONObject: bodyDict)
        return request(endpoint: "/auth/login", method: "POST", body: body)
    }

    func loginWithWeChat(code: String) -> AnyPublisher<AuthResponse, Error> {
        let bodyDict: [String: Any] = ["code": code]
        let body = try? JSONSerialization.data(withJSONObject: bodyDict)
        return request(endpoint: "/auth/wechat", method: "POST", body: body)
    }
    
    func verifyToken() -> AnyPublisher<UserProfile, Error> {
        return request(endpoint: "/auth/verify")
    }
    
    // MARK: - Forgot Password
    
    func sendResetPasswordCode(email: String, lang: String? = nil) -> AnyPublisher<VerificationCodeResponse, Error> {
        var bodyDict: [String: Any] = ["email": email]
        if let lang = lang {
            bodyDict["lang"] = lang
        }
        let body = try? JSONSerialization.data(withJSONObject: bodyDict)
        return request(endpoint: "/auth/forgot-password/send-code", method: "POST", body: body)
    }
    
    func resetPassword(email: String, code: String, newPassword: String) -> AnyPublisher<DeleteResponse, Error> {
        let bodyDict: [String: Any] = [
            "email": email,
            "code": code,
            "newPassword": newPassword
        ]
        let body = try? JSONSerialization.data(withJSONObject: bodyDict)
        return request(endpoint: "/auth/forgot-password/reset", method: "POST", body: body)
    }
    
    // MARK: - User
    
    func getUserProfile() -> AnyPublisher<UserProfile, Error> {
        return request(endpoint: "/user/profile")
    }
    
    func updateProfile(
        nickname: String?,
        avatar_url: String?,
        theme_color: String?,
        chat_background: String?,
        chat_background_opacity: Double? = nil,
        clearChatBackground: Bool = false
    ) -> AnyPublisher<UserProfile, Error> {
        var body: [String: Any] = [:]
        if let nickname = nickname { body["nickname"] = nickname }
        if let avatar_url = avatar_url { body["avatar_url"] = avatar_url }
        if let theme_color = theme_color { body["theme_color"] = theme_color }
        if clearChatBackground {
            body["chat_background"] = NSNull()
        } else if let chat_background = chat_background {
            body["chat_background"] = chat_background
        }
        if let chat_background_opacity = chat_background_opacity { body["chat_background_opacity"] = chat_background_opacity }
        
        print("📸 [API] 开始更新用户资料")
        print("📸 [API] 请求体:", body)
        
        let data = try? JSONSerialization.data(withJSONObject: body)
        return request(endpoint: "/user/profile", method: "PUT", body: data)
            .handleEvents(
                receiveOutput: { response in
                    print("📸 [API] ✅ 资料更新成功")
                    print("📸 [API] 返回的用户信息:")
                    print("📸 [API]   - ID: \(response.user.id)")
                    print("📸 [API]   - 昵称: \(response.user.nickname ?? "nil")")
                    print("📸 [API]   - 头像URL: \(response.user.avatar_url ?? "nil")")
                    print("📸 [API]   - 主题颜色: \(response.user.theme_color ?? "nil")")
                    print("📸 [API]   - 聊天背景: \(response.user.chat_background ?? "nil")")
                },
                receiveCompletion: { completion in
                    if case .failure(let error) = completion {
                        print("📸 [API] ❌ 资料更新失败: \(error.localizedDescription)")
                    }
                }
            )
            .eraseToAnyPublisher()
    }
    
    func updateProfileAsync(
        nickname: String?,
        avatar_url: String?,
        theme_color: String?,
        chat_background: String?,
        chat_background_opacity: Double? = nil,
        clearChatBackground: Bool = false
    ) async throws -> UserProfile {
        try await updateProfile(
            nickname: nickname,
            avatar_url: avatar_url,
            theme_color: theme_color,
            chat_background: chat_background,
            chat_background_opacity: chat_background_opacity,
            clearChatBackground: clearChatBackground
        ).async()
    }
    
    func getUserById(userId: Int) -> AnyPublisher<UserProfile, Error> {
        return request(endpoint: "/user/\(userId)")
    }
    
    func getUserByIdAsync(userId: Int) async throws -> UserProfile {
        try await getUserById(userId: userId).async()
    }
    
    func searchUsers(query: String) -> AnyPublisher<UsersResponse, Error> {
        // 清理搜索关键词：去除首尾空格
        let cleanedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedQuery.isEmpty else {
            print("❌ [APIService] 搜索关键词为空")
            return Fail(error: NSError(domain: "APIService", code: 400, userInfo: [NSLocalizedDescriptionKey: "搜索关键词不能为空"]))
                .eraseToAnyPublisher()
        }
        let encodedQuery = cleanedQuery.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? cleanedQuery
        let endpoint = "/user/search?q=\(encodedQuery)"
        print("🔍 [APIService] 搜索用户请求:")
        print("   - 原始查询: \"\(query)\"")
        print("   - 清理后查询: \"\(cleanedQuery)\"")
        print("   - 编码后查询: \"\(encodedQuery)\"")
        print("   - 完整URL: \(APIConfig.currentBaseURL)\(endpoint)")
        
        return request(endpoint: endpoint)
            .handleEvents(
                receiveOutput: { response in
                    print("✅ [APIService] 搜索API响应成功:")
                    print("   - 找到用户数: \(response.users.count)")
                    response.users.forEach { user in
                        print("   - 用户ID: \(user.id), 昵称: \"\(user.nickname ?? "(无)")\", 头像: \(user.avatar_url ?? "(无)")")
                    }
                },
                receiveCompletion: { completion in
                    if case .failure(let error) = completion {
                        print("❌ [APIService] 搜索API请求失败:")
                        print("   - 错误: \(error.localizedDescription)")
                        if let urlError = error as? URLError {
                            print("   - URL错误代码: \(urlError.code.rawValue)")
                            print("   - URL错误描述: \(urlError.localizedDescription)")
                        }
                    }
                }
            )
            .eraseToAnyPublisher()
    }
    
    // MARK: - Account Deletion
    
    func deleteAccount() -> AnyPublisher<DeleteResponse, Error> {
        return request(endpoint: "/user/account", method: "DELETE")
    }
    
    func deleteAccountAsync() async throws -> DeleteResponse {
        try await deleteAccount().async()
    }
    
    // MARK: - Chat
    
    func getChatSessions() -> AnyPublisher<ChatSessionsResponse, Error> {
        return request(endpoint: "/chat/sessions")
    }
    
    func getChatSessionsAsync() async throws -> ChatSessionsResponse {
        try await getChatSessions().async()
    }
    
    func createChatSession(
        chatType: ChatType,
        targetUserId: Int? = nil,
        virtualCharacterId: Int? = nil,
        title: String? = nil
    ) -> AnyPublisher<ChatSessionResponse, Error> {
        var body: [String: Any] = ["chat_type": chatType.rawValue]
        if let targetUserId = targetUserId { body["target_user_id"] = targetUserId }
        if let virtualCharacterId = virtualCharacterId { body["virtual_character_id"] = virtualCharacterId }
        if let title = title { body["title"] = title }
        let data = try? JSONSerialization.data(withJSONObject: body)
        return request(endpoint: "/chat/sessions", method: "POST", body: data)
    }
    
    func getMessages(sessionId: Int, page: Int = 1, limit: Int = 50) -> AnyPublisher<MessagesResponse, Error> {
        return request(endpoint: "/chat/sessions/\(sessionId)/messages?page=\(page)&limit=\(limit)")
    }
    
    func updateSessionTitle(sessionId: Int, title: String?) -> AnyPublisher<ChatSessionResponse, Error> {
        var body: [String: Any] = [:]
        if let title = title, !title.isEmpty { body["title"] = title }
        let data = try? JSONSerialization.data(withJSONObject: body)
        return request(endpoint: "/chat/sessions/\(sessionId)", method: "PUT", body: data)
    }
    
    func updateSessionTitleAsync(sessionId: Int, title: String?) async throws -> ChatSessionResponse {
        try await updateSessionTitle(sessionId: sessionId, title: title).async()
    }

    /// 更新会话偏好（备注 / 置顶 / 免打扰）
    func updateSessionPreferencesAsync(
        sessionId: Int,
        title: String? = nil,
        isPinned: Bool? = nil,
        isMuted: Bool? = nil
    ) async throws -> ChatSessionResponse {
        var body: [String: Any] = [:]
        if let title { body["title"] = title }
        if let isPinned { body["is_pinned"] = isPinned }
        if let isMuted { body["is_muted"] = isMuted }
        let data = try? JSONSerialization.data(withJSONObject: body)
        return try await request(endpoint: "/chat/sessions/\(sessionId)", method: "PUT", body: data).async()
    }

    func markSessionReadAsync(sessionId: Int, lastReadMessageId: Int) async throws -> MarkReadResponse {
        let body: [String: Any] = ["last_read_message_id": lastReadMessageId]
        let data = try? JSONSerialization.data(withJSONObject: body)
        return try await request(
            endpoint: "/chat/sessions/\(sessionId)/mark-read",
            method: "POST",
            body: data
        ).async()
    }

    func searchMessagesAsync(query: String, sessionId: Int) async throws -> MessageSearchResponse {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        return try await request(
            endpoint: "/chat/sessions/\(sessionId)/messages/search?q=\(encoded)"
        ).async()
    }

    func updateGroupAsync(
        groupId: Int,
        name: String? = nil,
        avatarUrl: String? = nil,
        announcement: String? = nil
    ) async throws -> GroupInfoResponse {
        var body: [String: Any] = [:]
        if let name { body["name"] = name }
        if let avatarUrl { body["avatar_url"] = avatarUrl }
        if let announcement { body["announcement"] = announcement }
        let data = try? JSONSerialization.data(withJSONObject: body)
        return try await request(endpoint: "/chat/groups/\(groupId)", method: "PUT", body: data).async()
    }

    func muteGroupMemberAsync(groupId: Int, userId: Int, muted: Bool) async throws -> DeleteResponse {
        let body: [String: Any] = ["muted": muted]
        let data = try? JSONSerialization.data(withJSONObject: body)
        return try await request(
            endpoint: "/chat/groups/\(groupId)/members/\(userId)/mute",
            method: "POST",
            body: data
        ).async()
    }

    func reportAsync(targetType: String, targetId: Int, reason: String) async throws -> ReportResponse {
        let body: [String: Any] = [
            "target_type": targetType,
            "target_id": targetId,
            "reason": reason
        ]
        let data = try? JSONSerialization.data(withJSONObject: body)
        return try await request(endpoint: "/reports", method: "POST", body: data).async()
    }

    func getOnlineStatusAsync(userIds: [Int]) async throws -> OnlineStatusResponse {
        let ids = userIds.map(String.init).joined(separator: ",")
        return try await request(endpoint: "/users/online-status?ids=\(ids)").async()
    }
    
    func deleteSession(sessionId: Int) -> AnyPublisher<DeleteResponse, Error> {
        return request(endpoint: "/chat/sessions/\(sessionId)", method: "DELETE")
    }
    
    func createChatSessionAsync(
        chatType: ChatType,
        targetUserId: Int? = nil,
        virtualCharacterId: Int? = nil,
        title: String? = nil
    ) async throws -> ChatSessionResponse {
        try await createChatSession(
            chatType: chatType,
            targetUserId: targetUserId,
            virtualCharacterId: virtualCharacterId,
            title: title
        ).async()
    }
    
    func getMessagesAsync(sessionId: Int, page: Int = 1, limit: Int = 50) async throws -> MessagesResponse {
        try await getMessages(sessionId: sessionId, page: page, limit: limit).async()
    }
    
    func deleteSessionAsync(sessionId: Int) async throws -> DeleteResponse {
        try await deleteSession(sessionId: sessionId).async()
    }
    
    // 获取单个会话信息
    func getChatSession(sessionId: Int) -> AnyPublisher<ChatSessionResponse, Error> {
        return request(endpoint: "/chat/sessions/\(sessionId)")
    }
    
    func getChatSessionAsync(sessionId: Int) async throws -> ChatSessionResponse {
        try await getChatSession(sessionId: sessionId).async()
    }
    
    // MARK: - 群组
    func createGroup(name: String, memberIds: [Int]) -> AnyPublisher<CreateGroupResponse, Error> {
        var body: [String: Any] = ["name": name]
        body["member_ids"] = memberIds
        let data = try? JSONSerialization.data(withJSONObject: body)
        return request(endpoint: "/chat/groups", method: "POST", body: data)
    }
    
    func createGroupAsync(name: String, memberIds: [Int]) async throws -> CreateGroupResponse {
        try await createGroup(name: name, memberIds: memberIds).async()
    }
    
    func getGroup(groupId: Int) -> AnyPublisher<GroupInfoResponse, Error> {
        request(endpoint: "/chat/groups/\(groupId)")
    }
    
    func getGroupAsync(groupId: Int) async throws -> GroupInfoResponse {
        try await getGroup(groupId: groupId).async()
    }
    
    func leaveGroup(groupId: Int, userId: Int) -> AnyPublisher<DeleteResponse, Error> {
        request(endpoint: "/chat/groups/\(groupId)/members/\(userId)", method: "DELETE")
    }
    
    func leaveGroupAsync(groupId: Int, userId: Int) async throws -> DeleteResponse {
        try await leaveGroup(groupId: groupId, userId: userId).async()
    }

    func inviteGroupMembers(groupId: Int, memberIds: [Int]) -> AnyPublisher<InviteGroupMembersResponse, Error> {
        let body: [String: Any] = ["member_ids": memberIds]
        let data = try? JSONSerialization.data(withJSONObject: body)
        return request(endpoint: "/chat/groups/\(groupId)/members", method: "POST", body: data)
    }

    func inviteGroupMembersAsync(groupId: Int, memberIds: [Int]) async throws -> InviteGroupMembersResponse {
        try await inviteGroupMembers(groupId: groupId, memberIds: memberIds).async()
    }
    
    // MARK: - AI
    
    func getVirtualCharacters() -> AnyPublisher<VirtualCharactersResponse, Error> {
        return request(endpoint: "/ai/virtual-characters")
    }

    func getVirtualCharacter(characterId: Int) -> AnyPublisher<VirtualCharacterResponse, Error> {
        return request(endpoint: "/ai/virtual-characters/\(characterId)")
    }
    
    func createVirtualCharacter(
        name: String,
        avatar_url: String? = nil,
        personality: String? = nil,
        background_story: String? = nil,
        avatar_style: String? = nil
    ) -> AnyPublisher<VirtualCharacterResponse, Error> {
        var body: [String: Any] = ["name": name]
        if let avatar_url = avatar_url { body["avatar_url"] = avatar_url }
        if let personality = personality { body["personality"] = personality }
        if let background_story = background_story { body["background_story"] = background_story }
        if let avatar_style = avatar_style { body["avatar_style"] = avatar_style }
        let data = try? JSONSerialization.data(withJSONObject: body)
        return request(endpoint: "/ai/virtual-characters", method: "POST", body: data)
    }

    func deleteVirtualCharacter(characterId: Int) -> AnyPublisher<DeleteResponse, Error> {
        return request(endpoint: "/ai/virtual-characters/\(characterId)", method: "DELETE")
    }

    func updateVirtualCharacter(
        characterId: Int,
        name: String? = nil,
        avatar_url: String? = nil,
        personality: String? = nil,
        background_story: String? = nil
    ) -> AnyPublisher<VirtualCharacterResponse, Error> {
        var body: [String: Any] = [:]
        if let name { body["name"] = name }
        if let avatar_url { body["avatar_url"] = avatar_url }
        if let personality { body["personality"] = personality }
        if let background_story { body["background_story"] = background_story }
        let data = try? JSONSerialization.data(withJSONObject: body)
        return request(endpoint: "/ai/virtual-characters/\(characterId)", method: "PUT", body: data)
    }

    func getCharacterMemories(characterId: Int) -> AnyPublisher<CharacterMemoriesResponse, Error> {
        return request(endpoint: "/ai/virtual-characters/\(characterId)/memories")
    }

    func deleteCharacterMemory(characterId: Int, memoryId: Int) -> AnyPublisher<SimpleSuccessResponse, Error> {
        return request(
            endpoint: "/ai/virtual-characters/\(characterId)/memories/\(memoryId)",
            method: "DELETE"
        )
    }

    func getProactiveSettings(characterId: Int) -> AnyPublisher<ProactiveSettingsResponse, Error> {
        return request(endpoint: "/ai/virtual-characters/\(characterId)/proactive")
    }

    func updateProactiveSettings(
        characterId: Int,
        enabled: Bool? = nil,
        morningEnabled: Bool? = nil,
        eveningEnabled: Bool? = nil
    ) -> AnyPublisher<ProactiveSettingsResponse, Error> {
        var body: [String: Any] = [:]
        if let enabled { body["enabled"] = enabled }
        if let morningEnabled { body["morning_enabled"] = morningEnabled }
        if let eveningEnabled { body["evening_enabled"] = eveningEnabled }
        let data = try? JSONSerialization.data(withJSONObject: body)
        return request(endpoint: "/ai/virtual-characters/\(characterId)/proactive", method: "PUT", body: data)
    }

    func getCharacterAffinity(characterId: Int) -> AnyPublisher<AffinityInfo, Error> {
        return request(endpoint: "/ai/virtual-characters/\(characterId)/affinity")
    }
    
    func generateAIReply(sessionId: Int, message: String, replyToMessageId: Int? = nil, lang: String? = nil) -> AnyPublisher<MessageResponse, Error> {
        var bodyDict: [String: Any] = [
            "session_id": sessionId,
            "message": message
        ]
        if let replyToMessageId = replyToMessageId {
            bodyDict["reply_to_message_id"] = replyToMessageId
        }
        if let lang = lang {
            bodyDict["lang"] = lang
        }
        let body = try? JSONSerialization.data(withJSONObject: bodyDict)
        return request(endpoint: "/ai/generate-reply", method: "POST", body: body)
    }
    
    // MARK: - Upload
    
    func uploadAvatar(imageData: Data) -> AnyPublisher<UploadResponse, Error> {
        print("📸 [API] 开始上传头像，数据大小: \(imageData.count) bytes")
        return uploadFile(endpoint: "/upload/avatar", fieldName: "avatar", data: imageData, mimeType: "image/jpeg", filename: "avatar.jpg")
            .handleEvents(
                receiveOutput: { response in
                    print("📸 [API] ✅ 头像上传成功，返回URL: \(response.url)")
                },
                receiveCompletion: { completion in
                    if case .failure(let error) = completion {
                        print("📸 [API] ❌ 头像上传失败: \(error.localizedDescription)")
                    }
                }
            )
            .eraseToAnyPublisher()
    }
    
    func uploadImage(imageData: Data) -> AnyPublisher<UploadResponse, Error> {
        uploadImage(imageData: imageData, mimeType: "image/jpeg", filename: "image.jpg")
    }

    func uploadImage(imageData: Data, mimeType: String, filename: String) -> AnyPublisher<UploadResponse, Error> {
        return uploadFile(endpoint: "/upload/image", fieldName: "image", data: imageData, mimeType: mimeType, filename: filename)
    }
    
    func uploadVideo(videoData: Data) -> AnyPublisher<UploadResponse, Error> {
        // 默认按 mp4 上传（建议使用 uploadVideoAsync(fileURL:) 以携带正确扩展名/mime）
        return uploadFile(endpoint: "/upload/video", fieldName: "video", data: videoData, mimeType: "video/mp4", filename: "video.mp4")
    }

    func uploadAudio(audioData: Data) -> AnyPublisher<UploadResponse, Error> {
        return uploadFile(endpoint: "/upload/audio", fieldName: "audio", data: audioData, mimeType: "audio/m4a", filename: "voice.m4a")
    }
    
    private func uploadFile(endpoint: String, fieldName: String, data: Data, mimeType: String, filename: String) -> AnyPublisher<UploadResponse, Error> {
        guard let url = URL(string: "\(APIConfig.currentBaseURL)\(endpoint)") else {
            return Fail(error: URLError(.badURL))
                .eraseToAnyPublisher()
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 300
        
        // 创建multipart/form-data请求
        let boundary = UUID().uuidString
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        
        if let token = token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        
        var body = Data()
        body.append(Data("--\(boundary)\r\n".utf8))
        body.append(Data("Content-Disposition: form-data; name=\"\(fieldName)\"; filename=\"\(filename)\"\r\n".utf8))
        body.append(Data("Content-Type: \(mimeType)\r\n\r\n".utf8))
        body.append(data)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        
        request.httpBody = body
        
        return session.dataTaskPublisher(for: request)
            .tryMap { output -> Data in
                guard let httpResponse = output.response as? HTTPURLResponse else {
                    throw URLError(.badServerResponse)
                }
                
                guard (200...299).contains(httpResponse.statusCode) else {
                    let dataString = String(data: output.data, encoding: .utf8) ?? "无法解析响应"
                    print("❌ [API] HTTP错误 \(httpResponse.statusCode): \(dataString)")
                    
                    if let errorDict = try? JSONSerialization.jsonObject(with: output.data) as? [String: Any],
                       let errorMessage = errorDict["error"] as? String {
                        print("❌ [API] 错误消息: \(errorMessage)")
                        throw NSError(domain: "APIError", code: httpResponse.statusCode, userInfo: [
                            NSLocalizedDescriptionKey: errorMessage,
                            "response": dataString
                        ])
                    }
                    
                    // 如果没有错误消息，返回状态码和响应内容
                    throw NSError(domain: "APIError", code: httpResponse.statusCode, userInfo: [
                        NSLocalizedDescriptionKey: "服务器返回错误 \(httpResponse.statusCode)",
                        "response": dataString
                    ])
                }
                
                return output.data
            }
            .decode(type: UploadResponse.self, decoder: JSONDecoder())
            .receive(on: DispatchQueue.main)
            .eraseToAnyPublisher()
    }
    
    // MARK: - Moments (朋友圈)
    
    func getMoments(page: Int = 1, limit: Int = 20) -> AnyPublisher<MomentsResponse, Error> {
        return request(endpoint: "/moments?page=\(page)&limit=\(limit)")
    }
    
    func createMoment(content: String?, images: [String]?, videoUrl: String?, location: String?) -> AnyPublisher<MomentResponse, Error> {
        var body: [String: Any] = [:]
        if let content = content { body["content"] = content }
        if let images = images { body["images"] = images }
        if let videoUrl = videoUrl { body["video_url"] = videoUrl }
        if let location = location { body["location"] = location }
        let data = try? JSONSerialization.data(withJSONObject: body)
        return request(endpoint: "/moments", method: "POST", body: data)
    }
    
    func likeMoment(momentId: Int) -> AnyPublisher<LikeResponse, Error> {
        return request(endpoint: "/moments/\(momentId)/like", method: "POST", body: nil)
    }
    
    func commentMoment(momentId: Int, content: String, replyToCommentId: Int? = nil) -> AnyPublisher<CommentResponse, Error> {
        var body: [String: Any] = ["content": content]
        if let replyToCommentId = replyToCommentId {
            body["reply_to_comment_id"] = replyToCommentId
        }
        let data = try? JSONSerialization.data(withJSONObject: body)
        return request(endpoint: "/moments/\(momentId)/comments", method: "POST", body: data)
    }
    
    func getMomentComments(momentId: Int) -> AnyPublisher<MomentCommentsResponse, Error> {
        return request(endpoint: "/moments/\(momentId)/comments")
    }
    
    func deleteMoment(momentId: Int) -> AnyPublisher<DeleteResponse, Error> {
        return request(endpoint: "/moments/\(momentId)", method: "DELETE")
    }
    
    // MARK: - Friendship
    
    func getFriends() -> AnyPublisher<FriendshipsResponse, Error> {
        return request(endpoint: "/friendship/list")
    }

    func getDeletedFriends() -> AnyPublisher<FriendshipsResponse, Error> {
        return request(endpoint: "/friendship/deleted")
    }

    func getFriendRequests() -> AnyPublisher<FriendRequestsResponse, Error> {
        return request(endpoint: "/friendship/requests")
    }

    func getFriendRequestsCount() -> AnyPublisher<FriendRequestsCountResponse, Error> {
        return request(endpoint: "/friendship/requests/count")
    }
    
    func sendFriendRequest(friendId: Int) -> AnyPublisher<DeleteResponse, Error> {
        let body = try? JSONSerialization.data(withJSONObject: ["friend_id": friendId])
        return request(endpoint: "/friendship/request", method: "POST", body: body)
    }
    
    func acceptFriendRequest(friendId: Int) -> AnyPublisher<DeleteResponse, Error> {
        return request(endpoint: "/friendship/accept/\(friendId)", method: "POST", body: nil)
    }

    /// 拒绝好友请求（仅删除对方发来的 pending 请求，不会污染好友关系）
    func rejectFriendRequest(friendId: Int) -> AnyPublisher<DeleteResponse, Error> {
        return request(endpoint: "/friendship/reject/\(friendId)", method: "POST", body: nil)
    }

    func deleteFriend(friendId: Int) -> AnyPublisher<DeleteResponse, Error> {
        return request(endpoint: "/friendship/\(friendId)", method: "DELETE")
    }

    /// 拉黑用户
    func blockFriend(friendId: Int) -> AnyPublisher<DeleteResponse, Error> {
        return request(endpoint: "/friendship/block/\(friendId)", method: "POST", body: nil)
    }

    /// 解除拉黑
    func unblockFriend(friendId: Int) -> AnyPublisher<DeleteResponse, Error> {
        return request(endpoint: "/friendship/unblock/\(friendId)", method: "POST", body: nil)
    }
    
    func setAICommentEnabled(friendId: Int, enabled: Bool) -> AnyPublisher<DeleteResponse, Error> {
        let body = try? JSONSerialization.data(withJSONObject: ["enabled": enabled])
        return request(endpoint: "/friendship/\(friendId)/ai-comment", method: "PUT", body: body)
    }
    
    // MARK: - Chat Enhancements
    
    func recallMessage(sessionId: Int, messageId: Int) -> AnyPublisher<DeleteResponse, Error> {
        return request(endpoint: "/chat/sessions/\(sessionId)/messages/\(messageId)/recall", method: "POST", body: nil)
    }
    
    func sendMessage(sessionId: Int, content: String, messageType: String = "text", fileUrl: String? = nil, receiverId: Int? = nil, replyToMessageId: Int? = nil, duration: Int? = nil) -> AnyPublisher<MessageResponse, Error> {
        var body: [String: Any] = [
            "content": content,
            "message_type": messageType
        ]
        if let fileUrl = fileUrl { body["file_url"] = fileUrl }
        if let receiverId = receiverId { body["receiver_id"] = receiverId }
        if let replyToMessageId = replyToMessageId { body["reply_to_message_id"] = replyToMessageId }
        if let duration = duration { body["duration"] = duration }
        let data = try? JSONSerialization.data(withJSONObject: body)
        return request(endpoint: "/chat/sessions/\(sessionId)/messages", method: "POST", body: data)
    }
    
    func sendMessageAsync(sessionId: Int, content: String, messageType: String = "text", fileUrl: String? = nil, receiverId: Int? = nil, replyToMessageId: Int? = nil, duration: Int? = nil) async throws -> MessageResponse {
        try await sendMessage(sessionId: sessionId, content: content, messageType: messageType, fileUrl: fileUrl, receiverId: receiverId, replyToMessageId: replyToMessageId, duration: duration).async()
    }
    
    // Async/await 版本
    func getVirtualCharactersAsync() async throws -> VirtualCharactersResponse {
        try await getVirtualCharacters().async()
    }

    func getVirtualCharacterAsync(characterId: Int) async throws -> VirtualCharacterResponse {
        try await getVirtualCharacter(characterId: characterId).async()
    }
    
    func createVirtualCharacterAsync(
        name: String,
        avatar_url: String? = nil,
        personality: String? = nil,
        background_story: String? = nil,
        avatar_style: String? = nil
    ) async throws -> VirtualCharacterResponse {
        try await createVirtualCharacter(
            name: name,
            avatar_url: avatar_url,
            personality: personality,
            background_story: background_story,
            avatar_style: avatar_style
        ).async()
    }

    func deleteVirtualCharacterAsync(characterId: Int) async throws -> DeleteResponse {
        try await deleteVirtualCharacter(characterId: characterId).async()
    }

    func updateVirtualCharacterAsync(
        characterId: Int,
        name: String? = nil,
        avatar_url: String? = nil,
        personality: String? = nil,
        background_story: String? = nil
    ) async throws -> VirtualCharacterResponse {
        try await updateVirtualCharacter(
            characterId: characterId,
            name: name,
            avatar_url: avatar_url,
            personality: personality,
            background_story: background_story
        ).async()
    }

    func getCharacterMemoriesAsync(characterId: Int) async throws -> CharacterMemoriesResponse {
        try await getCharacterMemories(characterId: characterId).async()
    }

    func deleteCharacterMemoryAsync(characterId: Int, memoryId: Int) async throws -> SimpleSuccessResponse {
        try await deleteCharacterMemory(characterId: characterId, memoryId: memoryId).async()
    }

    func getProactiveSettingsAsync(characterId: Int) async throws -> ProactiveSettingsResponse {
        try await getProactiveSettings(characterId: characterId).async()
    }

    func updateProactiveSettingsAsync(
        characterId: Int,
        enabled: Bool? = nil,
        morningEnabled: Bool? = nil,
        eveningEnabled: Bool? = nil
    ) async throws -> ProactiveSettingsResponse {
        try await updateProactiveSettings(
            characterId: characterId,
            enabled: enabled,
            morningEnabled: morningEnabled,
            eveningEnabled: eveningEnabled
        ).async()
    }

    func getCharacterAffinityAsync(characterId: Int) async throws -> AffinityInfo {
        try await getCharacterAffinity(characterId: characterId).async()
    }
    
    func generateAIReplyAsync(sessionId: Int, message: String, replyToMessageId: Int? = nil, lang: String? = nil) async throws -> MessageResponse {
        try await generateAIReply(sessionId: sessionId, message: message, replyToMessageId: replyToMessageId, lang: lang).async()
    }
    
    func searchUsersAsync(query: String) async throws -> UsersResponse {
        try await searchUsers(query: query).async()
    }

    func getFriendRequestsCountAsync() async throws -> FriendRequestsCountResponse {
        try await getFriendRequestsCount().async()
    }
    
    func uploadAvatarAsync(imageData: Data) async throws -> UploadResponse {
        try await uploadAvatar(imageData: imageData).async()
    }
    
    func uploadImageAsync(imageData: Data) async throws -> UploadResponse {
        try await uploadImage(imageData: imageData).async()
    }

    func uploadImageAsync(imageData: Data, mimeType: String, filename: String) async throws -> UploadResponse {
        try await uploadImage(imageData: imageData, mimeType: mimeType, filename: filename).async()
    }
    
    func uploadVideoAsync(videoData: Data) async throws -> UploadResponse {
        try await uploadVideo(videoData: videoData).async()
    }

    /// 推荐：上传本地视频文件（携带正确扩展名与 MIME，服务端会据此生成带后缀的文件名，便于播放/缓存）
    func uploadVideoAsync(fileURL: URL) async throws -> UploadResponse {
        let data = try Data(contentsOf: fileURL)
        let ext = fileURL.pathExtension.lowercased()
        let (mime, safeExt): (String, String) = {
            switch ext {
            case "mov":
                return ("video/quicktime", "mov")
            case "avi":
                return ("video/x-msvideo", "avi")
            case "mp4", "m4v":
                return ("video/mp4", ext.isEmpty ? "mp4" : ext)
            default:
                return ("video/mp4", ext.isEmpty ? "mp4" : ext)
            }
        }()
        return try await uploadFile(endpoint: "/upload/video", fieldName: "video", data: data, mimeType: mime, filename: "video.\(safeExt)").async()
    }

    func uploadAudioAsync(fileURL: URL) async throws -> UploadResponse {
        let data = try Data(contentsOf: fileURL)
        return try await uploadFile(endpoint: "/upload/audio", fieldName: "audio", data: data, mimeType: "audio/m4a", filename: "voice.m4a").async()
    }
}

// MARK: - Response Types

struct UsersResponse: Codable {
    let users: [User]
}

struct ChatSessionResponse: Codable {
    let session: ChatSession
}

struct CreateGroupResponse: Codable {
    let session: ChatSession
    let group_id: Int
}

struct GroupInfoResponse: Codable {
    let group: GroupInfo
    let members: [GroupMemberInfo]
}

struct GroupInfo: Codable {
    let id: Int
    let name: String
    let avatar_url: String?
    let announcement: String?
    let created_at: String?

    enum CodingKeys: String, CodingKey {
        case id, name, avatar_url, announcement, created_at
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        avatar_url = try c.decodeIfPresent(String.self, forKey: .avatar_url)
        announcement = try c.decodeIfPresent(String.self, forKey: .announcement)
        created_at = try c.decodeIfPresent(String.self, forKey: .created_at)
    }
}

struct GroupMemberInfo: Codable {
    let user_id: Int
    let role: String
    let nickname: String?
    let avatar_url: String?
    let is_muted: Bool?

    enum CodingKeys: String, CodingKey {
        case user_id, role, nickname, avatar_url, is_muted
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        user_id = try c.decode(Int.self, forKey: .user_id)
        role = try c.decode(String.self, forKey: .role)
        nickname = try c.decodeIfPresent(String.self, forKey: .nickname)
        avatar_url = try c.decodeIfPresent(String.self, forKey: .avatar_url)
        is_muted = try c.decodeBoolOrIntIfPresent(forKey: .is_muted)
    }
}

struct InviteGroupMembersResponse: Codable {
    let message: String
    let added: [InvitedGroupMember]?
}

struct InvitedGroupMember: Codable {
    let user_id: Int
    let session_id: Int?
}

struct VirtualCharacterResponse: Codable {
    let character: VirtualCharacter
}

struct MessageResponse: Codable {
    let message: Message
    let receiver_session_id: Int?
}

struct DeleteResponse: Codable {
    let message: String
    let code: String?
}

struct SendCodeResponse: Codable {
    let message: String
    let type: String
    let code: String? // 开发环境返回，生产环境为nil
}

struct VerificationCodeResponse: Codable {
    let message: String
    let code: String? // 开发环境返回，生产环境为nil
}

struct UploadResponse: Codable {
    let message: String
    let url: String
    let filename: String
    let size: Int?
    let mimetype: String?
}

struct MomentResponse: Codable {
    let moment: Moment
}

struct LikeResponse: Codable {
    let message: String
    let liked: Bool
}

struct CommentResponse: Codable {
    let comment: MomentComment
}

struct MomentLikesResponse: Codable {
    let likes: [MomentLike]
}

struct MomentLike: Codable, Identifiable {
    let id: Int
    let moment_id: Int
    let user_id: Int
    let is_ai: Bool?
    let ai_friend_id: Int?
    let created_at: String
    
    // 关联数据
    let nickname: String?
    let avatar_url: String?
    let is_friend: Bool?
    
    var timestamp: Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: created_at) ?? ISO8601DateFormatter().date(from: created_at)
    }
}

extension MomentLike {
    enum CodingKeys: String, CodingKey {
        case id, moment_id, user_id, is_ai, ai_friend_id, created_at
        case nickname, avatar_url, is_friend
    }
    
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        moment_id = try c.decode(Int.self, forKey: .moment_id)
        user_id = try c.decode(Int.self, forKey: .user_id)
        is_ai = try c.decodeBoolOrIntIfPresent(forKey: .is_ai)
        ai_friend_id = try c.decodeIfPresent(Int.self, forKey: .ai_friend_id)
        created_at = try c.decode(String.self, forKey: .created_at)
        
        nickname = try c.decodeIfPresent(String.self, forKey: .nickname)
        avatar_url = try c.decodeIfPresent(String.self, forKey: .avatar_url)
        is_friend = try c.decodeBoolOrIntIfPresent(forKey: .is_friend)
    }
    
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(moment_id, forKey: .moment_id)
        try c.encode(user_id, forKey: .user_id)
        try c.encodeIfPresent(is_ai, forKey: .is_ai)
        try c.encodeIfPresent(ai_friend_id, forKey: .ai_friend_id)
        try c.encode(created_at, forKey: .created_at)
        
        try c.encodeIfPresent(nickname, forKey: .nickname)
        try c.encodeIfPresent(avatar_url, forKey: .avatar_url)
        try c.encodeIfPresent(is_friend, forKey: .is_friend)
    }
}

// Extension to convert Combine Publisher to async/await
// 注意：async()扩展已定义在 PublisherExtensions.swift 中，避免重复声明
