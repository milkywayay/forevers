import Foundation
import Combine

/// 管理当前打开的聊天会话ID
@MainActor
class CurrentSessionManager: ObservableObject {
    static let shared = CurrentSessionManager()
    
    @Published var currentSessionId: Int? = nil
    
    private init() {}
    
    func setCurrentSession(_ sessionId: Int?) {
        currentSessionId = sessionId
        print("🔔 [CurrentSessionManager] 当前会话ID: \(sessionId?.description ?? "nil")")
    }
}
