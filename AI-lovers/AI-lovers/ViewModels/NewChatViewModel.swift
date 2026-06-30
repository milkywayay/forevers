import Foundation
import Combine

@MainActor
class NewChatViewModel: ObservableObject {
    @Published var users: [User] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var creatingChatUserId: Int? = nil // 正在创建会话的用户ID
    @Published var sessionCreated = false // 会话创建成功标志
    
    private let apiService = APIService.shared
    
    func searchUsers(query: String) async {
        // 清理搜索关键词：去除首尾空格
        let cleanedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanedQuery.count >= 2 else {
            print("⚠️ [NewChatViewModel] 搜索关键词太短: \"\(cleanedQuery)\" (长度: \(cleanedQuery.count))")
            users = []
            return
        }
        
        isLoading = true
        errorMessage = nil
        
        print("🔍 [NewChatViewModel] ===== 开始搜索用户 =====")
        print("   - 原始输入: \"\(query)\"")
        print("   - 清理后: \"\(cleanedQuery)\"")
        print("   - 长度: \(cleanedQuery.count)")
        
        do {
            let response = try await apiService.searchUsersAsync(query: cleanedQuery)
            print("✅ [NewChatViewModel] 收到API响应:")
            print("   - 返回用户数: \(response.users.count)")
            if response.users.isEmpty {
                print("   ⚠️  搜索结果为空！")
            } else {
                print("   - 用户列表:")
                response.users.enumerated().forEach { index, user in
                    print("     [\(index + 1)] ID: \(user.id), 昵称: \"\(user.nickname ?? "(无)")\", 头像: \(user.avatar_url ?? "(无)")")
                }
            }
            print("   - 设置users = \(response.users.count) 个用户")
            users = response.users
            print("   - users已更新，当前数量: \(users.count)")
            print("🔍 [NewChatViewModel] ===== 搜索完成 =====")
        } catch {
            print("❌ [NewChatViewModel] 搜索失败:")
            print("   - 错误类型: \(type(of: error))")
            print("   - 错误描述: \(error.localizedDescription)")
            if let urlError = error as? URLError {
                print("   - URL错误代码: \(urlError.code.rawValue)")
            }
            errorMessage = L10n.err("搜索用户失败：", "User search failed: ", error: error)
            users = []
        }
        
        isLoading = false
    }
    
    func startChat(with userId: Int, type: ChatType) async {
        // 防止重复点击
        guard creatingChatUserId != userId else {
            return
        }
        
        creatingChatUserId = userId
        isLoading = true
        errorMessage = nil
        sessionCreated = false
        
        do {
            _ = try await apiService.createChatSessionAsync(
                chatType: type,
                targetUserId: type == .real ? userId : nil
            )
            // 成功后可关闭视图
            sessionCreated = true
        } catch {
            errorMessage = L10n.err("创建会话失败：", "Failed to create chat: ", error: error)
        }
        
        isLoading = false
        creatingChatUserId = nil
    }
}
