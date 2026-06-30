import Foundation

struct VirtualCharacter: Codable, Identifiable {
    let id: Int
    let user_id: Int
    let name: String
    let avatar_url: String?
    let personality: String?
    let background_story: String?
    let created_at: String?
    let updated_at: String?
}

struct VirtualCharactersResponse: Codable {
    let characters: [VirtualCharacter]
}
