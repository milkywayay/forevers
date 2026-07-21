import Foundation

extension APIService {
    func getPaymentProductsAsync() async throws -> PaymentProductsResponse {
        return try await requestPublic(endpoint: "/payment/products").async()
    }

    func createPaymentOrderAsync(productId: String, channel: String, platform: String = "ios") async throws -> CreatePaymentResponse {
        let body = CreatePaymentRequest(product_id: productId, channel: channel, platform: platform)
        let data = try JSONEncoder().encode(body)
        return try await requestPublic(endpoint: "/payment/create", method: "POST", body: data).async()
    }

    func getPaymentOrderAsync(orderNo: String) async throws -> PaymentOrderStatusResponse {
        return try await requestPublic(endpoint: "/payment/orders/\(orderNo)").async()
    }
}
