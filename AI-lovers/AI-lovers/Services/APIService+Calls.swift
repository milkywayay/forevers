import Foundation

extension APIService {
    func inviteCallAsync(sessionId: Int, mediaType: String) async throws -> CallInviteResponse {
        let data = try JSONSerialization.data(withJSONObject: [
            "session_id": sessionId,
            "media_type": mediaType,
        ])
        return try await requestPublic(endpoint: "/calls/invite", method: "POST", body: data).async()
    }

    func acceptCallAsync(callId: Int) async throws -> CallActionResponse {
        try await requestPublic(endpoint: "/calls/\(callId)/accept", method: "POST", body: nil as Data?).async()
    }

    func rejectCallAsync(callId: Int) async throws -> DeleteResponse {
        try await requestPublic(endpoint: "/calls/\(callId)/reject", method: "POST", body: nil as Data?).async()
    }

    func cancelCallAsync(callId: Int) async throws -> DeleteResponse {
        try await requestPublic(endpoint: "/calls/\(callId)/cancel", method: "POST", body: nil as Data?).async()
    }

    func hangupCallAsync(callId: Int) async throws -> CallActionResponse {
        try await requestPublic(endpoint: "/calls/\(callId)/hangup", method: "POST", body: nil as Data?).async()
    }

    func getCallTokenAsync(callId: Int) async throws -> CallTokenResponse {
        try await requestPublic(endpoint: "/calls/\(callId)/token", method: "GET", body: nil as Data?).async()
    }
}
