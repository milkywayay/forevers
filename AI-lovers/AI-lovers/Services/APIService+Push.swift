import Foundation
import Combine

extension APIService {
    func updateAPNSDeviceTokenAsync(token: String, env: String, bundleId: String?) async throws -> DeleteResponse {
        var payload: [String: Any] = [
            "apns_device_token": token,
            "apns_env": env,
        ]
        if let bundleId, !bundleId.isEmpty {
            payload["apns_bundle_id"] = bundleId
        }
        let data = try JSONSerialization.data(withJSONObject: payload)
        return try await requestPublic(endpoint: "/user/device-token", method: "PUT", body: data).async()
    }
}

