import Foundation

extension APIService {
    func getStickerPacksAsync() async throws -> StickerPacksResponse {
        try await requestPublic(endpoint: "/stickers/packs", method: "GET", body: nil as Data?).async()
    }

    func getCustomStickersAsync() async throws -> CustomStickersResponse {
        try await requestPublic(endpoint: "/stickers/custom", method: "GET", body: nil as Data?).async()
    }

    func addCustomStickersAsync(imageUrls: [String]) async throws -> StickersCreateResponse {
        let data = try JSONSerialization.data(withJSONObject: ["image_urls": imageUrls])
        return try await requestPublic(endpoint: "/stickers/custom", method: "POST", body: data).async()
    }

    func createStickerPackAsync(name: String) async throws -> StickerPackResponse {
        let data = try JSONSerialization.data(withJSONObject: ["name": name])
        return try await requestPublic(endpoint: "/stickers/packs", method: "POST", body: data).async()
    }

    func addStickersToPackAsync(packId: Int, imageUrls: [String]) async throws -> StickersCreateResponse {
        let data = try JSONSerialization.data(withJSONObject: ["image_urls": imageUrls])
        return try await requestPublic(endpoint: "/stickers/packs/\(packId)/items", method: "POST", body: data).async()
    }

    func addStickerPackToMineAsync(packId: Int) async throws -> DeleteResponse {
        try await requestPublic(endpoint: "/stickers/packs/\(packId)/add", method: "POST", body: nil as Data?).async()
    }

    func deleteStickerAsync(stickerId: Int) async throws -> DeleteResponse {
        try await requestPublic(endpoint: "/stickers/\(stickerId)", method: "DELETE", body: nil as Data?).async()
    }

    func deleteStickerPackAsync(packId: Int) async throws -> DeleteResponse {
        try await requestPublic(endpoint: "/stickers/packs/\(packId)", method: "DELETE", body: nil as Data?).async()
    }
}
