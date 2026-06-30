import Foundation
import Combine

extension APIService {
    func updateAPNSDeviceTokenAsync(token: String) async throws -> DeleteResponse {
        let data = try? JSONSerialization.data(withJSONObject: ["apns_device_token": token])
        return try await requestPublic(endpoint: "/user/device-token", method: "PUT", body: data).async()
    }
}

