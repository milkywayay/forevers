import Foundation

struct IAPVerifyAndGrantResponse: Codable {
    let message: String
    let environment: String?
    let product_id: String?
    let transaction_id: String?
    let added: Int?
    let credits: Int?
}

