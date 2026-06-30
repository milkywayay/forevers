import Foundation

struct User: Codable, Identifiable {
    let id: Int
    let email: String?  // 隐私保护：email 改为可选，后端不再返回给非本人
    let nickname: String?
    let avatar_url: String?
    let theme_color: String?
    let chat_background: String?
    let chat_background_opacity: Double?
    let created_at: String?
    
    var displayName: String {
        if let nickname = nickname, !nickname.isEmpty {
            return nickname
        }
        if let email = email, !email.isEmpty {
            return email.components(separatedBy: "@").first ?? L10n.userFallback
        }
        return L10n.userFallback
    }
}

struct AuthResponse: Codable {
    let message: String
    let token: String
    let user: User
}

struct UserProfile: Codable {
    let user: User
}
