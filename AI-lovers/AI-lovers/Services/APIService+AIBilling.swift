import Foundation
import Combine

extension APIService {
    func getAIBillingStatusAsync() async throws -> AIBillingStatus {
        return try await requestPublic(endpoint: "/ai/billing-status").async()
    }

    // 仅用于测试/运营（后端需要 ALLOW_AI_CREDITS_TOPUP=true）
    func addAICreditsAsync(amount: Int) async throws -> AICreditsResponse {
        let data = try? JSONSerialization.data(withJSONObject: ["amount": amount])
        return try await requestPublic(endpoint: "/ai/credits/add", method: "POST", body: data).async()
    }
}

