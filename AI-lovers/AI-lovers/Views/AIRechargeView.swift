import SwiftUI
import StoreKit

struct AIRechargeView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @Environment(\.dismiss) var dismiss

    private let productCredits: [(id: String, credits: Int)] = [
        ("com.milkyway.forevers.ai.credits100", 100),
        ("com.milkyway.forevers.ai.credits1000", 1000)
    ]

    @State private var productsById: [String: Product] = [:]
    @State private var paymentProducts: [PaymentProduct] = []
    @State private var channels = PaymentChannels(wechat: false, alipay: false)
    @State private var isLoading = false
    @State private var purchasingProductId: String? = nil
    @State private var payingKey: String? = nil

    @State private var alertTitle: String = ""
    @State private var alertMessage: String = ""
    @State private var showAlert = false

    var body: some View {
        List {
            Section {
                Text(L10n.raw("购买后会自动发放聊天次数。", "Credits will be granted automatically after purchase.", lang: languageSettings.current))
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }

            if channels.wechat || channels.alipay {
                Section(L10n.raw("微信 / 支付宝", "WeChat / Alipay", lang: languageSettings.current)) {
                    if paymentProducts.isEmpty {
                        Text(L10n.raw("正在加载套餐…", "Loading plans…", lang: languageSettings.current))
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(paymentProducts) { item in
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text(item.title)
                                        .font(.headline)
                                    Spacer()
                                    Text(String(format: "¥%.2f", item.price_cny))
                                        .foregroundColor(.secondary)
                                }
                                Text(L10n.raw("\(item.credits) 次", "\(item.credits) credits", lang: languageSettings.current))
                                    .font(.caption)
                                    .foregroundColor(.secondary)

                                HStack(spacing: 12) {
                                    if channels.wechat {
                                        Button {
                                            Task { await payWithChannel(productId: item.product_id, channel: "wechat") }
                                        } label: {
                                            Label(L10n.raw("微信支付", "WeChat Pay", lang: languageSettings.current), systemImage: "message.fill")
                                                .frame(maxWidth: .infinity)
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .tint(Color(red: 0.03, green: 0.76, blue: 0.38))
                                        .disabled(payingKey != nil)
                                    }
                                    if channels.alipay {
                                        Button {
                                            Task { await payWithChannel(productId: item.product_id, channel: "alipay") }
                                        } label: {
                                            Label(L10n.raw("支付宝", "Alipay", lang: languageSettings.current), systemImage: "creditcard.fill")
                                                .frame(maxWidth: .infinity)
                                        }
                                        .buttonStyle(.bordered)
                                        .disabled(payingKey != nil)
                                    }
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }

            Section(L10n.raw("Apple 内购", "Apple IAP", lang: languageSettings.current)) {
                if !authViewModel.isAuthenticated {
                    Text(L10n.raw("请先登录后再购买。", "Please log in before purchasing.", lang: languageSettings.current))
                        .foregroundColor(.secondary)
                } else {
                    ForEach(productCredits, id: \.id) { item in
                        let product = productsById[item.id]
                        Button {
                            Task { await buyIAP(productId: item.id) }
                        } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(L10n.raw("AI 聊天次数（\(item.credits) 次）", "AI credits (\(item.credits))", lang: languageSettings.current))
                                        .foregroundColor(.primary)
                                }
                                Spacer()
                                if purchasingProductId == item.id {
                                    ProgressView()
                                } else if let product {
                                    Text(product.displayPrice)
                                        .foregroundColor(.secondary)
                                } else {
                                    Text(isLoading
                                         ? L10n.raw("加载中…", "Loading…", lang: languageSettings.current)
                                         : L10n.raw("未加载", "Not loaded", lang: languageSettings.current))
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                        .disabled(!authViewModel.isAuthenticated || purchasingProductId != nil || payingKey != nil)
                    }
                }
            }
        }
        .navigationTitle(L10n.t(.aiRecharge, lang: languageSettings.current))
        .navigationBarTitleDisplayMode(.inline)
        .hidesMainTabBar()
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(L10n.raw("刷新", "Refresh", lang: languageSettings.current)) {
                    Task {
                        await loadProducts()
                        await loadPaymentProducts()
                    }
                }
                .disabled(isLoading)
            }
        }
        .alert(alertTitle, isPresented: $showAlert) {
            Button(L10n.t(.ok, lang: languageSettings.current)) {}
        } message: {
            Text(alertMessage)
        }
        .task {
            await loadProducts()
            await loadPaymentProducts()
        }
    }

    @MainActor
    private func loadPaymentProducts() async {
        guard authViewModel.isAuthenticated else { return }
        do {
            let resp = try await APIService.shared.getPaymentProductsAsync()
            paymentProducts = resp.products
            channels = resp.channels
        } catch {
            // 后端未配置支付时静默
        }
    }

    @MainActor
    private func payWithChannel(productId: String, channel: String) async {
        guard authViewModel.isAuthenticated else {
            showAlertMsg(
                title: L10n.raw("请先登录", "Please log in", lang: languageSettings.current),
                message: L10n.raw("登录后才可以购买。", "Log in to purchase.", lang: languageSettings.current)
            )
            return
        }

        let key = "\(channel)_\(productId)"
        payingKey = key
        defer { payingKey = nil }

        do {
            let resp = try await APIService.shared.createPaymentOrderAsync(productId: productId, channel: channel, platform: "ios")
            PaymentCoordinator.shared.setPending(orderNo: resp.order_no)

            if channel == "wechat", let wx = resp.wechat {
                if !WeChatPayBridge.pay(wx) {
                    showAlertMsg(
                        title: L10n.raw("无法调起微信支付", "Cannot open WeChat Pay", lang: languageSettings.current),
                        message: L10n.raw("请确认已安装微信，并在 Xcode 中集成 WechatOpenSDK、配置 URL Scheme wx{AppID}。", "Install WeChat and link WechatOpenSDK with URL scheme wx{AppID}.", lang: languageSettings.current)
                    )
                    return
                }
            } else if channel == "alipay", let ali = resp.alipay {
                if !AlipayBridge.pay(orderString: ali.order_string) {
                    showAlertMsg(
                        title: L10n.raw("无法调起支付宝", "Cannot open Alipay", lang: languageSettings.current),
                        message: L10n.raw("请确认已安装支付宝，并在 Xcode 中集成 AlipaySDK-iOS。", "Install Alipay and link AlipaySDK-iOS.", lang: languageSettings.current)
                    )
                    return
                }
            }

            let result = try await PaymentCoordinator.shared.pollOrderStatus(orderNo: resp.order_no)
            if result.order.status == "paid" {
                showAlertMsg(
                    title: L10n.raw("支付成功", "Payment successful", lang: languageSettings.current),
                    message: L10n.raw("已发放 \(result.order.credits) 次，当前剩余 \(result.credits) 次。", "Granted \(result.order.credits). Remaining \(result.credits).", lang: languageSettings.current)
                )
                PaymentCoordinator.shared.clearPending()
            } else {
                showAlertMsg(
                    title: L10n.raw("支付处理中", "Payment pending", lang: languageSettings.current),
                    message: L10n.raw("若已完成支付，请稍后刷新余额。", "If you have paid, refresh your balance later.", lang: languageSettings.current)
                )
            }
        } catch {
            showAlertMsg(
                title: L10n.raw("支付失败", "Payment failed", lang: languageSettings.current),
                message: error.localizedDescription
            )
        }
    }

    @MainActor
    private func loadProducts() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }

        do {
            let ids = productCredits.map(\.id)
            let products = try await Product.products(for: ids)
            var map: [String: Product] = [:]
            for p in products { map[p.id] = p }
            productsById = map
        } catch {
            // IAP 商品加载失败不阻断微信/支付宝
        }
    }

    @MainActor
    private func buyIAP(productId: String) async {
        guard authViewModel.isAuthenticated else {
            showAlertMsg(
                title: L10n.raw("请先登录", "Please log in", lang: languageSettings.current),
                message: L10n.raw("登录后才可以购买并发放次数。", "You must be logged in to purchase and receive credits.", lang: languageSettings.current)
            )
            return
        }

        if productsById[productId] == nil { await loadProducts() }
        guard let product = productsById[productId] else {
            showAlertMsg(
                title: L10n.raw("未找到商品", "Product not found", lang: languageSettings.current),
                message: L10n.raw("暂时无法获取商品信息，请稍后重试。", "Unable to fetch product info. Please try again later.", lang: languageSettings.current)
            )
            return
        }

        purchasingProductId = productId
        defer { purchasingProductId = nil }

        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    do {
                        let resp = try await APIService.shared.verifyIAPPurchaseAsync(signedTransaction: verification.jwsRepresentation)
                        await transaction.finish()
                        let envText = (resp.environment == "production") ? "正式" : "沙盒"
                        let envShown = L10n.effectiveLanguage(from: languageSettings.current) == .en
                            ? (resp.environment == "production" ? "Production" : "Sandbox")
                            : envText
                        showAlertMsg(
                            title: L10n.raw("购买成功", "Purchase successful", lang: languageSettings.current),
                            message: L10n.raw(
                                "购买成功（\(envShown)）。本次发放 +\(resp.added ?? 0)，当前剩余 \(resp.credits ?? 0)。",
                                "Purchase successful (\(envShown)). Granted +\(resp.added ?? 0). Remaining \(resp.credits ?? 0).",
                                lang: languageSettings.current
                            )
                        )
                    } catch {
                        showAlertMsg(
                            title: L10n.raw("购买成功", "Purchase successful", lang: languageSettings.current),
                            message: L10n.raw("已完成购买，但发放次数失败：\(error.localizedDescription)", "Purchased, but granting credits failed: \(error.localizedDescription)", lang: languageSettings.current)
                        )
                    }
                case .unverified(_, let error):
                    showAlertMsg(
                        title: L10n.raw("购买失败", "Purchase failed", lang: languageSettings.current),
                        message: L10n.raw("交易未通过校验：\(error.localizedDescription)", "Transaction unverified: \(error.localizedDescription)", lang: languageSettings.current)
                    )
                }
            case .pending:
                showAlertMsg(
                    title: L10n.raw("处理中", "Pending", lang: languageSettings.current),
                    message: L10n.raw("订单待处理，稍后可再试。", "The purchase is pending. Please try later.", lang: languageSettings.current)
                )
            case .userCancelled:
                showAlertMsg(
                    title: L10n.raw("已取消", "Cancelled", lang: languageSettings.current),
                    message: L10n.raw("你已取消购买。", "You cancelled the purchase.", lang: languageSettings.current)
                )
            @unknown default:
                showAlertMsg(
                    title: L10n.raw("购买失败", "Purchase failed", lang: languageSettings.current),
                    message: L10n.raw("未知购买结果。", "Unknown purchase result.", lang: languageSettings.current)
                )
            }
        } catch {
            showAlertMsg(
                title: L10n.raw("购买失败", "Purchase failed", lang: languageSettings.current),
                message: error.localizedDescription
            )
        }
    }

    private func showAlertMsg(title: String, message: String) {
        alertTitle = title
        alertMessage = message
        showAlert = true
    }
}
