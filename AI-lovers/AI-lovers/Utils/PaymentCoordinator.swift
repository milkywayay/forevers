import Foundation
import Combine

@MainActor
final class PaymentCoordinator: ObservableObject {
    static let shared = PaymentCoordinator()

    @Published var pendingOrderNo: String?

    private init() {}

    func setPending(orderNo: String) {
        pendingOrderNo = orderNo
    }

    func clearPending() {
        pendingOrderNo = nil
    }

    func pollOrderStatus(orderNo: String, maxAttempts: Int = 12) async throws -> PaymentOrderStatusResponse {
        var last: PaymentOrderStatusResponse?
        for _ in 0..<maxAttempts {
            let resp = try await APIService.shared.getPaymentOrderAsync(orderNo: orderNo)
            last = resp
            if resp.order.status == "paid" {
                return resp
            }
            try await Task.sleep(nanoseconds: 2_000_000_000)
        }
        return last ?? PaymentOrderStatusResponse(
            order: PaymentOrder(
                order_no: orderNo,
                channel: "",
                product_id: "",
                title: "",
                amount_cny: 0,
                credits: 0,
                status: "pending",
                trade_no: nil,
                paid_at: nil,
                created_at: nil
            ),
            credits: 0
        )
    }
}
