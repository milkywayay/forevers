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

struct CharacterMemory: Codable, Identifiable {
    let id: Int
    let content: String
    let source_message_id: Int?
    let importance: Int?
    let created_at: String?
}

struct CharacterMemoriesResponse: Codable {
    let memories: [CharacterMemory]
}

struct ProactiveSettings: Codable {
    var enabled: Bool
    var morning_enabled: Bool
    var evening_enabled: Bool
    var last_sent_at: String?

    enum CodingKeys: String, CodingKey {
        case enabled, morning_enabled, evening_enabled, last_sent_at
    }

    init(enabled: Bool = false, morning_enabled: Bool = true, evening_enabled: Bool = true, last_sent_at: String? = nil) {
        self.enabled = enabled
        self.morning_enabled = morning_enabled
        self.evening_enabled = evening_enabled
        self.last_sent_at = last_sent_at
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try c.decodeBoolFlexible(forKey: .enabled) ?? false
        morning_enabled = try c.decodeBoolFlexible(forKey: .morning_enabled) ?? true
        evening_enabled = try c.decodeBoolFlexible(forKey: .evening_enabled) ?? true
        last_sent_at = try c.decodeIfPresent(String.self, forKey: .last_sent_at)
    }
}

struct ProactiveSettingsResponse: Codable {
    let settings: ProactiveSettings
}

struct AffinityInfo: Codable {
    let score: Int
    let level: Int
    let label: String?
}

struct SimpleSuccessResponse: Codable {
    let success: Bool?
    let message: String?
}

/// Per-character TTS auto-speak preference (UserDefaults).
enum AICharacterSpeechPrefs {
    private static func key(_ characterId: Int) -> String {
        "ai_auto_speak_character_\(characterId)"
    }

    static func isAutoSpeakEnabled(characterId: Int) -> Bool {
        UserDefaults.standard.bool(forKey: key(characterId))
    }

    static func setAutoSpeakEnabled(_ enabled: Bool, characterId: Int) {
        UserDefaults.standard.set(enabled, forKey: key(characterId))
    }
}

/// Global master switch for Moments AI comments (default OFF).
enum MomentsAICommentPrefs {
    private static let key = "moments_ai_comment_master_enabled"

    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: key) }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}

private extension KeyedDecodingContainer {
    func decodeBoolFlexible(forKey key: Key) throws -> Bool? {
        if let b = try? decodeIfPresent(Bool.self, forKey: key) { return b }
        if let i = try? decodeIfPresent(Int.self, forKey: key) { return i != 0 }
        if let s = try? decodeIfPresent(String.self, forKey: key) {
            let lower = s.lowercased()
            if ["1", "true", "yes"].contains(lower) { return true }
            if ["0", "false", "no"].contains(lower) { return false }
        }
        return nil
    }
}
