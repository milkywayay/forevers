import Foundation

struct PaymentProduct: Codable, Identifiable {
    var id: String { product_id }
    let product_id: String
    let title: String
    let credits: Int
    let price_cny: Double
}

struct PaymentProductsResponse: Codable {
    let products: [PaymentProduct]
    let channels: PaymentChannels
}

struct PaymentChannels: Codable {
    let wechat: Bool
    let alipay: Bool
}

struct CreatePaymentRequest: Codable {
    let product_id: String
    let channel: String
    let platform: String
}

struct WeChatAppPayParams: Codable {
    let appid: String
    let partnerid: String
    let prepayid: String
    let package: String
    let noncestr: String
    let timestamp: String
    let sign: String
}

struct AlipayAppPayParams: Codable {
    let order_string: String
}

struct CreatePaymentResponse: Codable {
    let order_no: String
    let channel: String
    let product: PaymentProduct
    let wechat: WeChatAppPayParams?
    let alipay: AlipayAppPayParams?
}

struct PaymentOrderStatusResponse: Codable {
    let order: PaymentOrder
    let credits: Int
}

struct PaymentOrder: Codable {
    let order_no: String
    let channel: String
    let product_id: String
    let title: String
    let amount_cny: Double
    let credits: Int
    let status: String
    let trade_no: String?
    let paid_at: String?
    let created_at: String?
}
