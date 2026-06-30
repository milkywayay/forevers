import SwiftUI
import StoreKit

struct AIRechargeView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @Environment(\.dismiss) var dismiss

    // 你的正式商品 ID（100 次 / 1000 次）
    private let productCredits: [(id: String, credits: Int)] = [
        ("com.milkyway.forevers.ai.credits100", 100),
        ("com.milkyway.forevers.ai.credits1000", 1000)
    ]

    @State private var productsById: [String: Product] = [:]
    @State private var isLoading = false
    @State private var purchasingProductId: String? = nil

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

            Section(L10n.raw("套餐", "Plans", lang: languageSettings.current)) {
                if !authViewModel.isAuthenticated {
                    Text(L10n.raw("请先登录后再购买。", "Please log in before purchasing.", lang: languageSettings.current))
                        .foregroundColor(.secondary)
                } else {
                    ForEach(productCredits, id: \.id) { item in
                        let product = productsById[item.id]
                        Button {
                            Task { await buy(productId: item.id) }
                        } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(L10n.raw("AI 聊天次数（\(item.credits) 次）", "AI credits (\(item.credits))", lang: languageSettings.current))
                                        .foregroundColor(.primary)
                                    Text(item.id)
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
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
                        .disabled(!authViewModel.isAuthenticated || purchasingProductId != nil)
                    }
                }
            }
        }
        .navigationTitle(L10n.t(.aiRecharge, lang: languageSettings.current))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(L10n.raw("刷新", "Refresh", lang: languageSettings.current)) { Task { await loadProducts() } }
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
            alertTitle = L10n.raw("加载失败", "Load failed", lang: languageSettings.current)
            alertMessage = error.localizedDescription
            showAlert = true
        }
    }

    @MainActor
    private func buy(productId: String) async {
        guard authViewModel.isAuthenticated else {
            alertTitle = L10n.raw("请先登录", "Please log in", lang: languageSettings.current)
            alertMessage = L10n.raw("登录后才可以购买并发放次数。", "You must be logged in to purchase and receive credits.", lang: languageSettings.current)
            showAlert = true
            return
        }

        if productsById[productId] == nil {
            await loadProducts()
        }
        guard let product = productsById[productId] else {
            alertTitle = L10n.raw("未找到商品", "Product not found", lang: languageSettings.current)
            alertMessage = L10n.raw("暂时无法获取商品信息，请稍后重试。", "Unable to fetch product info. Please try again later.", lang: languageSettings.current)
            showAlert = true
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
                    // 将 JWS 交给后端验签并发放 credits（沙盒/正式都走同一条链路）
                    do {
                        let resp = try await APIService.shared.verifyIAPPurchaseAsync(signedTransaction: verification.jwsRepresentation)
                        await transaction.finish()
                        let envText = (resp.environment == "production") ? "正式" : "沙盒"
                        let added = resp.added ?? 0
                        let credits = resp.credits ?? 0
                        alertTitle = L10n.raw("购买成功", "Purchase successful", lang: languageSettings.current)
                        let envShown = L10n.effectiveLanguage(from: languageSettings.current) == .en
                            ? (resp.environment == "production" ? "Production" : "Sandbox")
                            : envText
                        alertMessage = L10n.raw(
                            "购买成功（\(envShown)）。本次发放 +\(added)，当前剩余 \(credits)。",
                            "Purchase successful (\(envShown)). Granted +\(added). Remaining \(credits).",
                            lang: languageSettings.current
                        )
                        showAlert = true
                    } catch {
                        alertTitle = L10n.raw("购买成功", "Purchase successful", lang: languageSettings.current)
                        alertMessage = L10n.raw("已完成购买，但发放次数失败：\(error.localizedDescription)", "Purchased, but granting credits failed: \(error.localizedDescription)", lang: languageSettings.current)
                        showAlert = true
                    }

                case .unverified(_, let error):
                    alertTitle = L10n.raw("购买失败", "Purchase failed", lang: languageSettings.current)
                    alertMessage = L10n.raw("交易未通过校验：\(error.localizedDescription)", "Transaction unverified: \(error.localizedDescription)", lang: languageSettings.current)
                    showAlert = true
                }

            case .pending:
                alertTitle = L10n.raw("处理中", "Pending", lang: languageSettings.current)
                alertMessage = L10n.raw("订单待处理，稍后可再试。", "The purchase is pending. Please try later.", lang: languageSettings.current)
                showAlert = true

            case .userCancelled:
                alertTitle = L10n.raw("已取消", "Cancelled", lang: languageSettings.current)
                alertMessage = L10n.raw("你已取消购买。", "You cancelled the purchase.", lang: languageSettings.current)
                showAlert = true

            @unknown default:
                alertTitle = L10n.raw("购买失败", "Purchase failed", lang: languageSettings.current)
                alertMessage = L10n.raw("未知购买结果。", "Unknown purchase result.", lang: languageSettings.current)
                showAlert = true
            }
        } catch {
            alertTitle = L10n.raw("购买失败", "Purchase failed", lang: languageSettings.current)
            alertMessage = error.localizedDescription
            showAlert = true
        }
    }
}

