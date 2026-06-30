import Foundation
import Combine

@MainActor
class FriendsViewModel: ObservableObject {
    @Published var friends: [Friendship] = []
    /// 对方发来的好友请求
    @Published var incomingRequests: [Friendship] = []
    /// 我发出的好友请求（待对方处理）
    @Published var outgoingRequests: [Friendship] = []
    /// 已删除的好友（可开关 AI 续聊）
    @Published var deletedFriends: [Friendship] = []
    @Published var searchResults: [User] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    /// 成功提示（如「已发送好友请求」「已添加为好友」），展示后约 2 秒自动清除
    @Published var successMessage: String?

    private let apiService = APIService.shared
    private var cancellables = Set<AnyCancellable>()

    func loadFriends() {
        isLoading = true
        errorMessage = nil

        apiService.getFriends()
            .receive(on: DispatchQueue.main)
            .sink(
                receiveCompletion: { [weak self] completion in
                    self?.isLoading = false
                    if case .failure(let error) = completion {
                        self?.errorMessage = L10n.err("加载好友失败：", "Failed to load friends: ", error: error)
                    }
                },
                receiveValue: { [weak self] response in
                    self?.friends = response.friends
                }
            )
            .store(in: &cancellables)
    }

    func loadDeletedFriends() {
        apiService.getDeletedFriends()
            .receive(on: DispatchQueue.main)
            .sink(
                receiveCompletion: { [weak self] completion in
                    if case .failure(let error) = completion {
                        // 404 表示服务端尚未提供该接口（未部署新版本），静默当作空列表
                        let is404 = (error as? APIError)?.statusCode == 404
                            || ((error as NSError).userInfo[NSLocalizedDescriptionKey] as? String ?? "").contains("404")
                        if is404 {
                            self?.deletedFriends = []
                        } else {
                            self?.errorMessage = L10n.err("加载已删除好友失败：", "Failed to load deleted friends: ", error: error)
                        }
                    }
                },
                receiveValue: { [weak self] response in
                    self?.deletedFriends = response.friends
                }
            )
            .store(in: &cancellables)
    }

    func loadRequests() {
        apiService.getFriendRequests()
            .receive(on: DispatchQueue.main)
            .sink(
                receiveCompletion: { [weak self] completion in
                    if case .failure(let error) = completion {
                        self?.errorMessage = L10n.err("加载好友请求失败：", "Failed to load friend requests: ", error: error)
                    }
                },
                receiveValue: { [weak self] response in
                    self?.incomingRequests = response.incomingList
                    self?.outgoingRequests = response.outgoingList
                    FriendRequestUnreadManager.shared.setIncomingCount(response.incomingList.count)
                }
            )
            .store(in: &cancellables)
    }

    /// 从推送/通知操作接受前先刷新列表，减少「有通知但列表为空」的误操作
    func acceptFriendRequestFromNotification(friendId: Int) {
        apiService.getFriendRequests()
            .receive(on: DispatchQueue.main)
            .sink(
                receiveCompletion: { [weak self] completion in
                    if case .failure = completion {
                        self?.acceptFriendRequest(friendId: friendId)
                    }
                },
                receiveValue: { [weak self] response in
                    guard let self else { return }
                    self.incomingRequests = response.incomingList
                    self.outgoingRequests = response.outgoingList
                    FriendRequestUnreadManager.shared.setIncomingCount(response.incomingList.count)
                    self.acceptFriendRequest(friendId: friendId)
                }
            )
            .store(in: &cancellables)
    }

    func searchUsers(query: String) {
        // 清理搜索关键词：去除首尾空格
        let cleanedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanedQuery.count >= 2 else {
            print("⚠️ [FriendsViewModel] 搜索关键词太短: \"\(cleanedQuery)\" (长度: \(cleanedQuery.count))")
            searchResults = []
            return
        }

        print("🔍 [FriendsViewModel] ===== 开始搜索用户 =====")
        print("   - 原始输入: \"\(query)\"")
        print("   - 清理后: \"\(cleanedQuery)\"")
        print("   - 长度: \(cleanedQuery.count)")
        
        apiService.searchUsers(query: cleanedQuery)
            .receive(on: DispatchQueue.main)
            .sink(
                receiveCompletion: { [weak self] completion in
                    if case .failure(let error) = completion {
                        print("❌ [FriendsViewModel] 搜索失败:")
                        print("   - 错误类型: \(type(of: error))")
                        print("   - 错误描述: \(error.localizedDescription)")
                        if let urlError = error as? URLError {
                            print("   - URL错误代码: \(urlError.code.rawValue)")
                        }
                        self?.errorMessage = L10n.err("搜索失败：", "Search failed: ", error: error)
                        self?.searchResults = []
                    } else {
                        print("✅ [FriendsViewModel] 搜索请求完成（成功）")
                    }
                },
                receiveValue: { [weak self] response in
                    print("✅ [FriendsViewModel] 收到API响应:")
                    print("   - 返回用户数: \(response.users.count)")
                    if response.users.isEmpty {
                        print("   ⚠️  搜索结果为空！")
                    } else {
                        print("   - 用户列表:")
                        response.users.enumerated().forEach { index, user in
                            print("     [\(index + 1)] ID: \(user.id), 昵称: \"\(user.nickname ?? "(无)")\", 头像: \(user.avatar_url ?? "(无)")")
                        }
                    }
                    print("   - 设置searchResults = \(response.users.count) 个用户")
                    self?.searchResults = response.users
                    print("   - searchResults已更新，当前数量: \(self?.searchResults.count ?? 0)")
                    print("🔍 [FriendsViewModel] ===== 搜索完成 =====")
                }
            )
            .store(in: &cancellables)
    }

    func sendFriendRequest(friendId: Int) {
        isLoading = true
        errorMessage = nil
        successMessage = nil

        apiService.sendFriendRequest(friendId: friendId)
            .receive(on: DispatchQueue.main)
            .sink(
                receiveCompletion: { [weak self] completion in
                    self?.isLoading = false
                    if case .failure(let error) = completion {
                        self?.errorMessage = L10n.err("发送好友请求失败：", "Failed to send friend request: ", error: error)
                    }
                },
                receiveValue: { [weak self] _ in
                    self?.successMessage = L10n.raw("已发送好友请求", "Friend request sent", lang: L10n.lang)
                    self?.clearSuccessMessageAfterDelay()
                    self?.loadRequests()
                }
            )
            .store(in: &cancellables)
    }

    func acceptFriendRequest(friendId: Int) {
        errorMessage = nil
        successMessage = nil
        apiService.acceptFriendRequest(friendId: friendId)
            .receive(on: DispatchQueue.main)
            .sink(
                receiveCompletion: { [weak self] completion in
                    if case .failure(let error) = completion {
                        self?.errorMessage = L10n.err("接受好友请求失败：", "Failed to accept friend request: ", error: error)
                        self?.loadRequests()
                    } else {
                        self?.loadFriends()
                        self?.loadRequests()
                    }
                },
                receiveValue: { [weak self] response in
                    if response.code == "ALREADY_FRIENDS" {
                        self?.successMessage = L10n.raw("你们已是好友", "You are already friends", lang: L10n.lang)
                    } else {
                        self?.successMessage = L10n.raw("已添加为好友", "Added as friend", lang: L10n.lang)
                    }
                    self?.clearSuccessMessageAfterDelay()
                    self?.loadFriends()
                    self?.loadRequests()
                }
            )
            .store(in: &cancellables)
    }

    /// 拒绝好友请求（调用专用 reject 接口，而非删除好友，避免请求方误入"已删除的好友"）
    func rejectFriendRequest(friendId: Int) {
        errorMessage = nil
        apiService.rejectFriendRequest(friendId: friendId)
            .receive(on: DispatchQueue.main)
            .sink(
                receiveCompletion: { [weak self] completion in
                    if case .failure(let error) = completion {
                        self?.errorMessage = L10n.err("拒绝好友请求失败：", "Failed to reject friend request: ", error: error)
                    } else {
                        self?.loadRequests()
                    }
                },
                receiveValue: { [weak self] _ in
                    self?.loadRequests()
                }
            )
            .store(in: &cancellables)
    }

    private func clearSuccessMessageAfterDelay() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            self?.successMessage = nil
        }
    }

    func deleteFriend(friendId: Int) {
        apiService.deleteFriend(friendId: friendId)
            .receive(on: DispatchQueue.main)
            .sink(
                receiveCompletion: { [weak self] completion in
                    guard let self else { return }
                    if case .failure(let error) = completion {
                        let code = (error as? APIError)?.code
                        let is404 = (error as? APIError)?.statusCode == 404
                        // 服务器上本就不是好友（幽灵数据）：直接本地移除并以服务器为准刷新，避免用户卡死
                        if code == "NOT_FRIEND" || is404 {
                            self.friends.removeAll { ($0.friend_user_id ?? $0.friend_id) == friendId }
                            self.loadFriends()
                            self.loadDeletedFriends()
                        } else {
                            self.errorMessage = L10n.err("删除好友失败：", "Failed to delete friend: ", error: error)
                            // 仍然刷新，保证列表与服务器一致
                            self.loadFriends()
                        }
                    } else {
                        self.loadFriends()
                        self.loadRequests()
                        self.loadDeletedFriends()
                    }
                },
                receiveValue: { _ in }
            )
            .store(in: &cancellables)
    }

    func setAICommentEnabled(friendId: Int, enabled: Bool) {
        apiService.setAICommentEnabled(friendId: friendId, enabled: enabled)
            .receive(on: DispatchQueue.main)
            .sink(
                receiveCompletion: { [weak self] completion in
                    if case .failure(let error) = completion {
                        self?.errorMessage = L10n.err("设置失败：", "Settings failed: ", error: error)
                    } else {
                        self?.loadDeletedFriends()
                    }
                },
                receiveValue: { [weak self] _ in
                    self?.successMessage = enabled
                        ? L10n.raw("已开启 AI 续聊", "AI continue chat enabled", lang: L10n.lang)
                        : L10n.raw("已关闭 AI 续聊", "AI continue chat disabled", lang: L10n.lang)
                    self?.clearSuccessMessageAfterDelay()
                }
            )
            .store(in: &cancellables)
    }
}
