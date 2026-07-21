import Foundation
import UIKit

/// 支付宝 App 支付桥接。
/// 需在 Xcode 中链接 AlipaySDK-iOS，并配置 URL Scheme（如 foreversalipay）
enum AlipayBridge {
    static let callbackScheme = "forevers"

    @discardableResult
    static func pay(orderString: String) -> Bool {
        guard let url = URL(string: "alipay://"), UIApplication.shared.canOpenURL(url) else {
            return false
        }

        guard let sdk = NSClassFromString("AlipaySDK") as? NSObject.Type else {
            return false
        }
        let defaultSel = NSSelectorFromString("defaultService")
        guard sdk.responds(to: defaultSel),
              let service = sdk.perform(defaultSel)?.takeUnretainedValue() as? NSObject else {
            return false
        }

        let paySel = NSSelectorFromString("payOrder:fromScheme:callback:")
        guard service.responds(to: paySel) else { return false }

        typealias PayFn = @convention(c) (AnyObject, Selector, NSString, NSString, AnyObject?) -> Void
        let imp = service.method(for: paySel)
        let fn = unsafeBitCast(imp, to: PayFn.self)
        fn(service, paySel, orderString as NSString, callbackScheme as NSString, nil)
        return true
    }
}
