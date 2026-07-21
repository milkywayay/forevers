import Foundation

extension KeyedDecodingContainer {
    /// 兼容后端返回 `true/false` 或 `0/1`（甚至 `"0"/"1"`）的布尔字段解码
    func decodeBoolOrIntIfPresent(forKey key: Key) throws -> Bool? {
        if let b = try? decodeIfPresent(Bool.self, forKey: key) {
            return b
        }
        if let i = try? decodeIfPresent(Int.self, forKey: key) {
            return i != 0
        }
        if let s = try? decodeIfPresent(String.self, forKey: key) {
            let lower = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if ["true", "yes", "y"].contains(lower) { return true }
            if ["false", "no", "n"].contains(lower) { return false }
            if let i = Int(lower) { return i != 0 }
        }
        return nil
    }

    /// Required Bool that also accepts Int / String encodings.
    func decodeBoolOrInt(forKey key: Key) throws -> Bool {
        if let b = try decodeBoolOrIntIfPresent(forKey: key) {
            return b
        }
        throw DecodingError.keyNotFound(
            key,
            DecodingError.Context(codingPath: codingPath, debugDescription: "Expected Bool/Int/String for \(key.stringValue)")
        )
    }
}

