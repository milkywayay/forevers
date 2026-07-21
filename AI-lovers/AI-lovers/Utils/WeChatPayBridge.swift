import Foundation
import UIKit

/// 微信 App 支付桥接（委托给 WeChatBridge）
enum WeChatPayBridge {
    static var appId: String { WeChatBridge.appId }

    static func isWeChatInstalled() -> Bool {
        WeChatBridge.isWeChatInstalled()
    }

    @discardableResult
    static func pay(_ params: WeChatAppPayParams) -> Bool {
        WeChatBridge.pay(params)
    }
}
