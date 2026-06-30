import Foundation
import Combine

/// 管理当前登录用户ID
@MainActor
class CurrentUserManager: ObservableObject {
    static let shared = CurrentUserManager()
    
    @Published var currentUserId: Int? = nil
    
    private init() {}
    
    func setCurrentUserId(_ userId: Int?) {
        currentUserId = userId
        print("👤 [CurrentUserManager] 当前用户ID: \(userId?.description ?? "nil")")
    }
}
