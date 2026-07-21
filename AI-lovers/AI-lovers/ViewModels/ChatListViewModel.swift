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
    private let mutedKey = MuteStore.mutedKey
    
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

    private func persistPinnedAndMuted() {
        UserDefaults.standard.set(pinnedSessionIds, forKey: pinnedKey)
        UserDefaults.standard.set(Array(mutedSessionIds), forKey: mutedKey)
        for id in mutedSessionIds {
            MuteStore.setMuted(id, muted: true, aiChat: false)
        }
    }

    /// 从服务端会话标志同步置顶/免打扰（优先服务端，并写回本地缓存）
    private func syncPreferencesFromServer(_ sessions: [ChatSession]) {
        var pinned = pinnedSessionIds
        var muted = mutedSessionIds
        for s in sessions {
            if let serverPinned = s.is_pinned {
                if serverPinned {
                    if !pinned.contains(s.id) { pinned.append(s.id) }
                } else {
                    pinned.removeAll { $0 == s.id }
                }
            }
            if let serverMuted = s.is_muted {
                MuteStore.setMuted(s.id, muted: serverMuted, aiChat: false)
                if serverMuted {
                    muted.insert(s.id)
                } else {
                    muted.remove(s.id)
                }
            }
        }
        pinnedSessionIds = pinned
        mutedSessionIds = muted
        persistPinnedAndMuted()
    }
    
    func togglePin(sessionId: Int) {
        let willPin = !pinnedSessionIds.contains(sessionId)
        if willPin {
            pinnedSessionIds.append(sessionId)
        } else {
            pinnedSessionIds.removeAll { $0 == sessionId }
        }
        persistPinnedAndMuted()
        Task {
            do {
                _ = try await apiService.updateSessionPreferencesAsync(sessionId: sessionId, isPinned: willPin)
            } catch {
                // 回滚本地
                if willPin {
                    pinnedSessionIds.removeAll { $0 == sessionId }
                } else {
                    pinnedSessionIds.append(sessionId)
                }
                persistPinnedAndMuted()
                errorMessage = L10n.err("更新置顶失败：", "Failed to update pin: ", error: error)
            }
        }
    }
    
    func toggleMute(sessionId: Int) {
        let willMute = !mutedSessionIds.contains(sessionId)
        if willMute {
            mutedSessionIds.insert(sessionId)
        } else {
            mutedSessionIds.remove(sessionId)
        }
        MuteStore.setMuted(sessionId, muted: willMute, aiChat: false)
        persistPinnedAndMuted()
        Task {
            do {
                _ = try await apiService.updateSessionPreferencesAsync(sessionId: sessionId, isMuted: willMute)
            } catch {
                if willMute {
                    mutedSessionIds.remove(sessionId)
                } else {
                    mutedSessionIds.insert(sessionId)
                }
                MuteStore.setMuted(sessionId, muted: !willMute, aiChat: false)
                persistPinnedAndMuted()
                errorMessage = L10n.err("更新免打扰失败：", "Failed to update mute: ", error: error)
            }
        }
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
            syncPreferencesFromServer(newSessions)
            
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
                    let updated = session.withUpdated(
                        lastMessage: finalLastMessage,
                        lastMessageAt: finalLastMessageAt,
                        unreadCount: finalUnread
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
    @discardableResult
    func updateSessionLastMessage(sessionId: Int, lastMessage: String, lastMessageAt: String, incrementUnread: Bool = false, resetUnread: Bool = false) -> Bool {
        lastMessageCache[sessionId] = (message: lastMessage, time: lastMessageAt)
        
        guard let index = sessions.firstIndex(where: { $0.id == sessionId }) else {
            print("⚠️ [会话更新] 会话不存在: sessionId=\(sessionId)，将尝试刷新列表")
            
            if incrementUnread {
                let currentUnread = unreadCountCache[sessionId] ?? 0
                unreadCountCache[sessionId] = currentUnread + 1
                print("🔢 [未读数缓存] sessionId=\(sessionId), \(currentUnread) -> \(currentUnread + 1)")
            }
            
            return false
        }
        
        let existingSession = sessions[index]
        
        let currentUnread = unreadCountCache[sessionId] ?? existingSession.unread_count ?? 0
        let newUnreadCount: Int
        
        if resetUnread {
            newUnreadCount = 0
        } else if incrementUnread {
            newUnreadCount = currentUnread + 1
        } else {
            newUnreadCount = currentUnread
        }
        
        unreadCountCache[sessionId] = newUnreadCount
        
        print("🔢 [未读数] sessionId=\(sessionId), \(currentUnread) -> \(newUnreadCount), 消息=\(lastMessage.prefix(20))")
        
        let updated = existingSession.withUpdated(
            lastMessage: lastMessage,
            lastMessageAt: lastMessageAt,
            unreadCount: newUnreadCount
        )
        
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
        let updated = existingSession.withUpdated(
            lastMessage: existingSession.last_message,
            lastMessageAt: existingSession.last_message_at,
            unreadCount: 0
        )
        
        var newSessions = sessions
        newSessions[index] = updated
        objectWillChange.send()
        sessions = newSessions
        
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
            persistPinnedAndMuted()
            await loadSessions()
        } catch {
            errorMessage = L10n.err("删除会话失败：", "Failed to delete chat: ", error: error)
        }
    }
}
