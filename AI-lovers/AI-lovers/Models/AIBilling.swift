import Foundation

struct AIBillingStatus: Codable {
    let free_limit: Int
    let used: Int
    let credits: Int
    let price_cny: Double
}

struct AICreditsResponse: Codable {
    let message: String
    let credits: Int?
}

