import Foundation
import Combine

struct SavedAccount: Codable, Identifiable {
    let id: String
    let email: String
    let nickname: String?
    let avatar_url: String?
    let token: String
    let lastLoginAt: Date
}

class AccountManager: ObservableObject {
    static let shared = AccountManager()

    @Published var savedAccounts: [SavedAccount] = []
    @Published var currentAccountId: String?
    
    private let accountsKey = "saved_accounts"
    private let currentAccountKey = "current_account_id"
    
    private init() {
        loadAccounts()
    }
    
    func loadAccounts() {
        if let data = UserDefaults.standard.data(forKey: accountsKey),
           let accounts = try? JSONDecoder().decode([SavedAccount].self, from: data) {
            savedAccounts = accounts
        }
        currentAccountId = UserDefaults.standard.string(forKey: currentAccountKey)
    }
    
    func saveAccount(email: String, nickname: String?, avatar_url: String?, token: String) {
        let account = SavedAccount(
            id: UUID().uuidString,
            email: email,
            nickname: nickname,
            avatar_url: avatar_url,
            token: token,
            lastLoginAt: Date()
        )
        
        // 移除已存在的相同邮箱账号
        savedAccounts.removeAll { $0.email == email }
        savedAccounts.append(account)
        
        // 保存
        if let data = try? JSONEncoder().encode(savedAccounts) {
            UserDefaults.standard.set(data, forKey: accountsKey)
        }
        
        // 设置为当前账号
        switchToAccount(account.id)
    }
    
    func switchToAccount(_ accountId: String) {
        currentAccountId = accountId
        UserDefaults.standard.set(accountId, forKey: currentAccountKey)
        
        // 加载该账号的token
        if let account = savedAccounts.first(where: { $0.id == accountId }) {
            UserDefaults.standard.set(account.token, forKey: "auth_token")
            APIService.shared.setToken(account.token)
        }
    }
    
    func removeAccount(_ accountId: String) {
        savedAccounts.removeAll { $0.id == accountId }
        
        if let data = try? JSONEncoder().encode(savedAccounts) {
            UserDefaults.standard.set(data, forKey: accountsKey)
        }
        
        // 如果删除的是当前账号，切换到第一个账号
        if currentAccountId == accountId {
            if let firstAccount = savedAccounts.first {
                switchToAccount(firstAccount.id)
            } else {
                currentAccountId = nil
                UserDefaults.standard.removeObject(forKey: currentAccountKey)
                UserDefaults.standard.removeObject(forKey: "auth_token")
            }
        }
    }
    
    func getCurrentAccount() -> SavedAccount? {
        guard let accountId = currentAccountId else { return nil }
        return savedAccounts.first { $0.id == accountId }
    }
}
