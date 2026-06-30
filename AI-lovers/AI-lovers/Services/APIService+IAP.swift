import Foundation
import Combine

extension APIService {
    func verifyIAPPurchaseAsync(signedTransaction: String) async throws -> IAPVerifyAndGrantResponse {
        let data = try JSONSerialization.data(withJSONObject: ["signedTransaction": signedTransaction])
        return try await requestPublic(endpoint: "/iap/verify-and-grant", method: "POST", body: data).async()
    }
}

