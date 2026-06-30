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
    
    func createCharacter(name: String, personality: String?, backgroundStory: String?) async {
        isLoading = true
        errorMessage = nil
        
        do {
            _ = try await apiService.createVirtualCharacterAsync(
                name: name,
                personality: personality,
                background_story: backgroundStory
            )
        } catch {
            errorMessage = L10n.err("创建虚拟角色失败：", "Failed to create character: ", error: error)
        }
        
        isLoading = false
    }
}

/// AI 模块里展示「续聊」会话列表（chat_type == ai_continue）
@MainActor
final class AIContinueSessionsViewModel: ObservableObject {
    @Published var sessions: [ChatSession] = []
    @Published var isLoading = false
    @Published var errorMessage: String?

    private let apiService = APIService.shared
    private static let sessionsCacheKey = "chat_sessions"

    func loadSessions() async {
        if let cached = LocalDataCache.shared.load(ChatSessionsResponse.self, forKey: Self.sessionsCacheKey) {
            sessions = cached.sessions.filter { $0.chat_type == "ai_continue" }
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let resp = try await apiService.getChatSessionsAsync()
            LocalDataCache.shared.save(resp, forKey: Self.sessionsCacheKey)
            sessions = resp.sessions.filter { $0.chat_type == "ai_continue" }
        } catch {
            errorMessage = L10n.err("加载续聊会话失败：", "Failed to load continue chat: ", error: error)
        }
    }

    func upsert(_ session: ChatSession) {
        if let idx = sessions.firstIndex(where: { $0.id == session.id }) {
            sessions[idx] = session
        } else {
            sessions.insert(session, at: 0)
        }
    }
}
