import Foundation
import Combine

@MainActor
class ChatListViewModel: ObservableObject {
    @Published var sessions: [ChatSession] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    /// 置顶会话 ID 列表（按置顶顺序）
    @Published var pinnedSessionIds: [Int] = []
    /// 免打扰会话 ID 集合
    @Published var mutedSessionIds: Set<Int> = []
    
    private let apiService = APIService.shared
    private let pinnedKey = "chat_pinned_session_ids"
    private let mutedKey = "chat_muted_session_ids"
    
    private var unreadCountCache: [Int: Int] = [:]
    private var lastMessageCache: [Int: (message: String, time: String)] = [:]
    
    init() {
        loadPinnedAndMuted()
    }
    
    private func loadPinnedAndMuted() {
        if let arr = UserDefaults.standard.array(forKey: pinnedKey) as? [Int] {
            pinnedSessionIds = arr
        }
        if let arr = UserDefaults.standard.array(forKey: mutedKey) as? [Int] {
            mutedSessionIds = Set(arr)
        }
    }
    
    func togglePin(sessionId: Int) {
        if let idx = pinnedSessionIds.firstIndex(of: sessionId) {
            pinnedSessionIds.remove(at: idx)
        } else {
            pinnedSessionIds.append(sessionId)
        }
        UserDefaults.standard.set(pinnedSessionIds, forKey: pinnedKey)
    }
    
    func toggleMute(sessionId: Int) {
        if mutedSessionIds.contains(sessionId) {
            mutedSessionIds.remove(sessionId)
        } else {
            mutedSessionIds.insert(sessionId)
        }
        UserDefaults.standard.set(Array(mutedSessionIds), forKey: mutedKey)
    }
    
    func isPinned(_ sessionId: Int) -> Bool {
        pinnedSessionIds.contains(sessionId)
    }
    
    func isMuted(_ sessionId: Int) -> Bool {
        mutedSessionIds.contains(sessionId)
    }
    
    private static let sessionsCacheKey = "chat_sessions"
    
    func loadSessions() async {
        // 先读本地缓存，立即展示
        if let cached = LocalDataCache.shared.load(ChatSessionsResponse.self, forKey: Self.sessionsCacheKey) {
            let filtered = cached.sessions.filter { $0.chat_type == "real" || $0.chat_type == "group" }
            sessions = mergeWithLocalUpdates(filtered)
            objectWillChange.send()
        }
        
        isLoading = true
        errorMessage = nil
        
        do {
            let response = try await apiService.getChatSessionsAsync()
            
            // 首页「聊天」Tab：仅展示真实单聊 + 群聊（不展示 AI/虚拟角色会话）
            let newSessions = response.sessions.filter { $0.chat_type == "real" || $0.chat_type == "group" }
            
            // 合并未读计数和最后一条消息：本地已读/实时更新优先
            let mergedSessions = mergeWithLocalUpdates(newSessions)
            sessions = mergedSessions
            LocalDataCache.shared.save(ChatSessionsResponse(sessions: mergedSessions), forKey: Self.sessionsCacheKey)
            
            objectWillChange.send()
        } catch {
            errorMessage = L10n.err("加载会话列表失败：", "Failed to load chats: ", error: error)
        }
        
        isLoading = false
    }
    
    private func mergeWithLocalUpdates(_ newSessions: [ChatSession]) -> [ChatSession] {
        var mergedSessions: [ChatSession] = []
        for session in newSessions {
                let serverUnread = session.unread_count ?? 0
                // 本地缓存优先：已读清零或 Socket 实时增量不应被陈旧服务器/磁盘数据覆盖
                let finalUnread: Int
                if let cachedUnread = unreadCountCache[session.id] {
                    finalUnread = cachedUnread
                } else {
                    finalUnread = serverUnread
                    unreadCountCache[session.id] = serverUnread
                }
                
                // 检查是否有本地缓存的最后一条消息（可能比服务器数据更新）
                var finalLastMessage = session.last_message
                var finalLastMessageAt = session.last_message_at
                
                if let cachedMessage = lastMessageCache[session.id] {
                    // 比较时间，使用更新的消息
                    if let serverTime = session.last_message_at,
                       cachedMessage.time > serverTime {
                        finalLastMessage = cachedMessage.message
                        finalLastMessageAt = cachedMessage.time
                    }
                }
                
                // 如果本地有更新的未读数或最后一条消息，创建新会话对象
                if finalUnread != serverUnread || finalLastMessage != session.last_message {
                    let updated = ChatSession(
                        id: session.id,
                        user_id: session.user_id,
                        chat_type: session.chat_type,
                        target_user_id: session.target_user_id,
                        virtual_character_id: session.virtual_character_id,
                        group_id: session.group_id,
                        title: session.title,
                        last_message_at: finalLastMessageAt,
                        created_at: session.created_at,
                        updated_at: session.updated_at,
                        target_nickname: session.target_nickname,
                        target_avatar: session.target_avatar,
                        target_email: session.target_email,
                        virtual_character_name: session.virtual_character_name,
                        virtual_character_avatar: session.virtual_character_avatar,
                        group_name: session.group_name,
                        group_avatar: session.group_avatar,
                        last_message: finalLastMessage,
                        unread_count: finalUnread
                    )
                    mergedSessions.append(updated)
                } else {
                    mergedSessions.append(session)
                }
                
                // 更新缓存
                unreadCountCache[session.id] = finalUnread
            }
            return mergedSessions
    }
    
    /// 更新会话的最后一条消息（用于实时更新，无需重新加载整个列表）
    /// - Parameters:
    ///   - sessionId: 会话ID
    ///   - lastMessage: 最后一条消息内容
    ///   - lastMessageAt: 最后一条消息时间
    ///   - incrementUnread: 是否增加未读数量（true: +1，false: 保持不变）
    ///   - resetUnread: 是否重置未读数量为0（优先级高于 incrementUnread）
    /// - Returns: 是否找到并更新了会话
    @discardableResult
    func updateSessionLastMessage(sessionId: Int, lastMessage: String, lastMessageAt: String, incrementUnread: Bool = false, resetUnread: Bool = false) -> Bool {
        // 无论会话是否存在，都更新本地缓存
        // 这样即使刷新列表，也能保留最新数据
        lastMessageCache[sessionId] = (message: lastMessage, time: lastMessageAt)
        
        guard let index = sessions.firstIndex(where: { $0.id == sessionId }) else {
            // 如果会话不存在，可能是：
            // 1. 发送方的会话ID（不是接收方的）- 应该忽略
            // 2. 新会话，还没在列表中 - 需要刷新列表
            print("⚠️ [会话更新] 会话不存在: sessionId=\(sessionId)，将尝试刷新列表")
            
            // 如果需要增加未读，说明是收到的新消息，可能是新会话
            if incrementUnread {
                // 更新未读缓存
                let currentUnread = unreadCountCache[sessionId] ?? 0
                unreadCountCache[sessionId] = currentUnread + 1
                print("🔢 [未读数缓存] sessionId=\(sessionId), \(currentUnread) -> \(currentUnread + 1)")
            }
            
            return false
        }
        
        let existingSession = sessions[index]
        
        // 计算新的未读数量（使用缓存来避免竞态条件）
        let currentUnread = unreadCountCache[sessionId] ?? existingSession.unread_count ?? 0
        let newUnreadCount: Int
        
        if resetUnread {
            newUnreadCount = 0
        } else if incrementUnread {
            newUnreadCount = currentUnread + 1
        } else {
            newUnreadCount = currentUnread
        }
        
        // 更新缓存
        unreadCountCache[sessionId] = newUnreadCount
        
        // 关键日志：未读数变化
        print("🔢 [未读数] sessionId=\(sessionId), \(currentUnread) -> \(newUnreadCount), 消息=\(lastMessage.prefix(20))")
        
        // 创建更新后的会话
        let updated = ChatSession(
            id: existingSession.id,
            user_id: existingSession.user_id,
            chat_type: existingSession.chat_type,
            target_user_id: existingSession.target_user_id,
            virtual_character_id: existingSession.virtual_character_id,
            group_id: existingSession.group_id,
            title: existingSession.title,
            last_message_at: lastMessageAt,
            created_at: existingSession.created_at,
            updated_at: existingSession.updated_at,
            target_nickname: existingSession.target_nickname,
            target_avatar: existingSession.target_avatar,
            target_email: existingSession.target_email,
            virtual_character_name: existingSession.virtual_character_name,
            virtual_character_avatar: existingSession.virtual_character_avatar,
            group_name: existingSession.group_name,
            group_avatar: existingSession.group_avatar,
            last_message: lastMessage,
            unread_count: newUnreadCount
        )
        
        // 整表替换以触发 @Published，确保 SwiftUI 刷新列表（remove/insert 不触发 setter）
        var newSessions = sessions
        newSessions.remove(at: index)
        newSessions.insert(updated, at: 0)
        objectWillChange.send()
        sessions = newSessions
        
        print("✅ [会话更新] sessionId=\(sessionId), 未读=\(newUnreadCount), 消息=\(lastMessage.prefix(20))")
        
        return true
    }
    
    /// 清除指定会话的未读数量
    func clearUnreadCount(sessionId: Int) {
        let oldCount = unreadCountCache[sessionId] ?? 0
        unreadCountCache[sessionId] = 0
        
        guard let index = sessions.firstIndex(where: { $0.id == sessionId }) else { return }
        
        let existingSession = sessions[index]
        let updated = ChatSession(
            id: existingSession.id,
            user_id: existingSession.user_id,
            chat_type: existingSession.chat_type,
            target_user_id: existingSession.target_user_id,
            virtual_character_id: existingSession.virtual_character_id,
            group_id: existingSession.group_id,
            title: existingSession.title,
            last_message_at: existingSession.last_message_at,
            created_at: existingSession.created_at,
            updated_at: existingSession.updated_at,
            target_nickname: existingSession.target_nickname,
            target_avatar: existingSession.target_avatar,
            target_email: existingSession.target_email,
            virtual_character_name: existingSession.virtual_character_name,
            virtual_character_avatar: existingSession.virtual_character_avatar,
            group_name: existingSession.group_name,
            group_avatar: existingSession.group_avatar,
            last_message: existingSession.last_message,
            unread_count: 0
        )
        
        var newSessions = sessions
        newSessions[index] = updated
        objectWillChange.send()
        sessions = newSessions
        
        // 关键日志：清除未读数
        if oldCount > 0 {
            print("🔢 [未读数清除] sessionId=\(sessionId), \(oldCount) -> 0")
        }
        persistSessionsToDisk()
    }
    
    private func persistSessionsToDisk() {
        LocalDataCache.shared.save(ChatSessionsResponse(sessions: sessions), forKey: Self.sessionsCacheKey)
    }
    
    func deleteSession(_ sessionId: Int) async {
        do {
            _ = try await apiService.deleteSessionAsync(sessionId: sessionId)
            unreadCountCache.removeValue(forKey: sessionId)
            pinnedSessionIds.removeAll { $0 == sessionId }
            mutedSessionIds.remove(sessionId)
            UserDefaults.standard.set(pinnedSessionIds, forKey: pinnedKey)
            UserDefaults.standard.set(Array(mutedSessionIds), forKey: mutedKey)
            await loadSessions()
        } catch {
            errorMessage = L10n.err("删除会话失败：", "Failed to delete chat: ", error: error)
        }
    }
}
