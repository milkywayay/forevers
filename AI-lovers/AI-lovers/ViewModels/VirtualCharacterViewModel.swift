import Foundation
import Combine

@MainActor
class VirtualCharacterViewModel: ObservableObject {
    @Published var characters: [VirtualCharacter] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    
    private let apiService = APIService.shared
    
    private static let charactersCacheKey = "virtual_characters"
    
    func loadCharacters() async {
        if let cached = LocalDataCache.shared.load(VirtualCharactersResponse.self, forKey: Self.charactersCacheKey) {
            characters = cached.characters
        }
        
        isLoading = true
        errorMessage = nil
        do {
            let response = try await apiService.getVirtualCharactersAsync()
            LocalDataCache.shared.save(response, forKey: Self.charactersCacheKey)
            characters = response.characters
        } catch {
            errorMessage = L10n.err("加载虚拟角色失败：", "Failed to load characters: ", error: error)
        }
        isLoading = false
    }

    func deleteCharacter(id: Int) async -> Bool {
        errorMessage = nil
        do {
            _ = try await apiService.deleteVirtualCharacterAsync(characterId: id)
            characters.removeAll { $0.id == id }
            let cached = VirtualCharactersResponse(characters: characters)
            LocalDataCache.shared.save(cached, forKey: Self.charactersCacheKey)
            NotificationCenter.default.post(name: NSNotification.Name("SessionUpdated"), object: nil)
            return true
        } catch {
            errorMessage = L10n.err("删除虚拟角色失败：", "Failed to delete character: ", error: error)
            return false
        }
    }
}

@MainActor
class CreateCharacterViewModel: ObservableObject {
    @Published var isLoading = false
    @Published var errorMessage: String?
    
    private let apiService = APIService.shared
    
    @discardableResult
    func createCharacter(
        name: String,
        personality: String?,
        backgroundStory: String?,
        avatarStyle: String = "auto"
    ) async -> Bool {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        
        do {
            _ = try await apiService.createVirtualCharacterAsync(
                name: name,
                personality: personality,
                background_story: backgroundStory,
                avatar_style: avatarStyle
            )
            return true
        } catch {
            errorMessage = L10n.err("创建虚拟角色失败：", "Failed to create character: ", error: error)
            return false
        }
    }
}

/// AI 聊天列表：虚拟角色会话 + 续聊会话（与好友聊天列表同构）
@MainActor
final class AIChatSessionsViewModel: ObservableObject {
    @Published var sessions: [ChatSession] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var pinnedSessionIds: [Int] = []
    @Published var mutedSessionIds: Set<Int> = []

    private let apiService = APIService.shared
    private static let sessionsCacheKey = "chat_sessions"
    private static let pinnedKey = "ai_chat_pinned_session_ids"
    private static let mutedKey = "ai_chat_muted_session_ids"
    private var lastMessageCache: [Int: (message: String, time: String)] = [:]
    private var unreadCountCache: [Int: Int] = [:]

    init() {
        pinnedSessionIds = UserDefaults.standard.array(forKey: Self.pinnedKey) as? [Int] ?? []
        let muted = UserDefaults.standard.array(forKey: Self.mutedKey) as? [Int] ?? []
        mutedSessionIds = Set(muted)
    }

    private static func isAISession(_ session: ChatSession) -> Bool {
        session.chat_type == "virtual" || session.chat_type == "ai_continue"
    }

    func loadSessions() async {
        if let cached = LocalDataCache.shared.load(ChatSessionsResponse.self, forKey: Self.sessionsCacheKey) {
            sessions = cached.sessions.filter(Self.isAISession)
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let resp = try await apiService.getChatSessionsAsync()
            LocalDataCache.shared.save(resp, forKey: Self.sessionsCacheKey)
            var list = resp.sessions.filter(Self.isAISession)
            syncPreferencesFromServer(list)
            for i in list.indices {
                let id = list[i].id
                if let cached = lastMessageCache[id] {
                    list[i] = replacingLastMessage(list[i], message: cached.message, time: cached.time, unread: unreadCountCache[id] ?? list[i].unread_count)
                } else if let unread = unreadCountCache[id] {
                    list[i] = replacingLastMessage(list[i], message: list[i].last_message, time: list[i].last_message_at, unread: unread)
                }
            }
            sessions = list
        } catch {
            errorMessage = L10n.err("加载 AI 会话失败：", "Failed to load AI chats: ", error: error)
        }
    }

    func upsert(_ session: ChatSession) {
        guard Self.isAISession(session) else { return }
        if let idx = sessions.firstIndex(where: { $0.id == session.id }) {
            sessions[idx] = session
        } else {
            sessions.insert(session, at: 0)
        }
    }

    func isPinned(_ id: Int) -> Bool { pinnedSessionIds.contains(id) }
    func isMuted(_ id: Int) -> Bool { mutedSessionIds.contains(id) }

    private func persistPinnedAndMuted() {
        UserDefaults.standard.set(pinnedSessionIds, forKey: Self.pinnedKey)
        UserDefaults.standard.set(Array(mutedSessionIds), forKey: Self.mutedKey)
        for id in mutedSessionIds {
            MuteStore.setMuted(id, muted: true, aiChat: true)
        }
    }

    private func syncPreferencesFromServer(_ sessions: [ChatSession]) {
        var pinned = pinnedSessionIds
        var muted = mutedSessionIds
        for s in sessions {
            if let serverPinned = s.is_pinned {
                if serverPinned {
                    if !pinned.contains(s.id) { pinned.insert(s.id, at: 0) }
                } else {
                    pinned.removeAll { $0 == s.id }
                }
            }
            if let serverMuted = s.is_muted {
                MuteStore.setMuted(s.id, muted: serverMuted, aiChat: true)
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
            pinnedSessionIds.insert(sessionId, at: 0)
        } else {
            pinnedSessionIds.removeAll { $0 == sessionId }
        }
        persistPinnedAndMuted()
        Task {
            do {
                _ = try await apiService.updateSessionPreferencesAsync(sessionId: sessionId, isPinned: willPin)
            } catch {
                if willPin {
                    pinnedSessionIds.removeAll { $0 == sessionId }
                } else {
                    pinnedSessionIds.insert(sessionId, at: 0)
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
        MuteStore.setMuted(sessionId, muted: willMute, aiChat: true)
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
                MuteStore.setMuted(sessionId, muted: !willMute, aiChat: true)
                persistPinnedAndMuted()
                errorMessage = L10n.err("更新免打扰失败：", "Failed to update mute: ", error: error)
            }
        }
    }

    func clearUnreadCount(sessionId: Int) {
        unreadCountCache[sessionId] = 0
        guard let index = sessions.firstIndex(where: { $0.id == sessionId }) else { return }
        sessions[index] = replacingLastMessage(
            sessions[index],
            message: sessions[index].last_message,
            time: sessions[index].last_message_at,
            unread: 0
        )
    }

    @discardableResult
    func updateSessionLastMessage(
        sessionId: Int,
        lastMessage: String,
        lastMessageAt: String,
        incrementUnread: Bool = false,
        resetUnread: Bool = false
    ) -> Bool {
        lastMessageCache[sessionId] = (message: lastMessage, time: lastMessageAt)
        guard let index = sessions.firstIndex(where: { $0.id == sessionId }) else {
            if incrementUnread {
                unreadCountCache[sessionId] = (unreadCountCache[sessionId] ?? 0) + 1
            }
            return false
        }
        let existing = sessions[index]
        let currentUnread = unreadCountCache[sessionId] ?? existing.unread_count ?? 0
        let newUnread: Int
        if resetUnread {
            newUnread = 0
        } else if incrementUnread {
            newUnread = currentUnread + 1
        } else {
            newUnread = currentUnread
        }
        unreadCountCache[sessionId] = newUnread
        let updated = replacingLastMessage(existing, message: lastMessage, time: lastMessageAt, unread: newUnread)
        var newSessions = sessions
        newSessions.remove(at: index)
        newSessions.insert(updated, at: 0)
        sessions = newSessions
        return true
    }

    func deleteSession(_ sessionId: Int) async {
        do {
            _ = try await apiService.deleteSessionAsync(sessionId: sessionId)
            sessions.removeAll { $0.id == sessionId }
            pinnedSessionIds.removeAll { $0 == sessionId }
            mutedSessionIds.remove(sessionId)
            persistPinnedAndMuted()
        } catch {
            errorMessage = L10n.err("删除会话失败：", "Failed to delete chat: ", error: error)
        }
    }

    private func replacingLastMessage(
        _ session: ChatSession,
        message: String?,
        time: String?,
        unread: Int?
    ) -> ChatSession {
        session.withUpdated(lastMessage: message, lastMessageAt: time, unreadCount: unread)
    }
}

/// 兼容旧命名
typealias AIContinueSessionsViewModel = AIChatSessionsViewModel
