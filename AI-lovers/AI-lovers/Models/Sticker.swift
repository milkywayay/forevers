import Foundation

struct Sticker: Codable, Identifiable, Hashable {
    let id: Int
    let pack_id: Int
    let image_url: String
    let thumb_url: String?
    let sort_order: Int?
}

struct StickerPack: Codable, Identifiable, Hashable {
    let id: Int
    let owner_user_id: Int?
    let name: String
    let cover_url: String?
    let is_system: Bool?
    let is_custom: Bool?
    let stickers: [Sticker]?
}

struct StickerPacksResponse: Codable {
    let packs: [StickerPack]
}

struct StickerPackResponse: Codable {
    let pack: StickerPack
}

struct StickersCreateResponse: Codable {
    let stickers: [Sticker]
}

struct CustomStickersResponse: Codable {
    let pack_id: Int
    let stickers: [Sticker]
}
