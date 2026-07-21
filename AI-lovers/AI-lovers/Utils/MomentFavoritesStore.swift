import Foundation

enum MomentFavoritesStore {
    private static let key = "moment_favorites_by_user"

    private static func loadAll() -> [String: [Int]] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([String: [Int]].self, from: data) else {
            return [:]
        }
        return decoded
    }

    private static func saveAll(_ map: [String: [Int]]) {
        guard let data = try? JSONEncoder().encode(map) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    private static func userKey(_ userId: Int) -> String {
        userId > 0 ? "\(userId)" : "guest"
    }

    static func isFavorited(_ momentId: Int, userId: Int) -> Bool {
        let map = loadAll()
        return map[userKey(userId)]?.contains(momentId) == true
    }

    static func toggle(_ momentId: Int, userId: Int) {
        var map = loadAll()
        let key = userKey(userId)
        var list = map[key] ?? []
        if let index = list.firstIndex(of: momentId) {
            list.remove(at: index)
        } else {
            list.append(momentId)
        }
        map[key] = list
        saveAll(map)
    }
}
