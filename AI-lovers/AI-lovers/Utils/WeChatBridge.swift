import Foundation
import UIKit

extension Notification.Name {
    static let weChatAuthCodeReceived = Notification.Name("WeChatAuthCodeReceived")
    static let weChatAuthFailed = Notification.Name("WeChatAuthFailed")
}

/// 微信 OpenSDK 桥接（登录 + 支付）。
/// 需在 Xcode 中链接 WechatOpenSDK，并在 Info.plist 配置 URL Scheme：wx{AppID}
enum WeChatBridge {
    /// 与 Info.plist `CFBundleURLSchemes` 中 wx 前缀一致
    static let appId = "wxd0ef84f519b9990b"

    static func isWeChatInstalled() -> Bool {
        guard let url = URL(string: "weixin://") else { return false }
        return UIApplication.shared.canOpenURL(url)
    }

    @discardableResult
    static func registerApp() -> Bool {
        guard let wxApi = NSClassFromString("WXApi") as? NSObject.Type else { return false }
        let registerSel = NSSelectorFromString("registerApp:universalLink:")
        guard wxApi.responds(to: registerSel) else { return false }
        _ = wxApi.perform(registerSel, with: appId, with: nil)
        return true
    }

    /// 发起微信 OAuth 登录，授权后通过 `weChatAuthCodeReceived` 通知回传 code
    @discardableResult
    static func requestLogin(state: String = UUID().uuidString) -> Bool {
        guard isWeChatInstalled() else { return false }
        registerApp()

        guard let wxApi = NSClassFromString("WXApi") as? NSObject.Type,
              let reqClass = NSClassFromString("SendAuthReq") as? NSObject.Type,
              let req = reqClass.init() as? NSObject else {
            return false
        }

        req.setValue("snsapi_userinfo", forKey: "scope")
        req.setValue(state, forKey: "state")

        let sendSel = NSSelectorFromString("sendReq:completion:")
        if wxApi.responds(to: sendSel) {
            typealias SendReq = @convention(c) (AnyObject, Selector, AnyObject, AnyObject?) -> Bool
            let imp = wxApi.method(for: sendSel)
            let fn = unsafeBitCast(imp, to: SendReq.self)
            return fn(wxApi, sendSel, req, nil)
        }

        let legacySel = NSSelectorFromString("sendReq:")
        if wxApi.responds(to: legacySel) {
            _ = wxApi.perform(legacySel, with: req)
            return true
        }
        return false
    }

    /// 处理微信回调 URL（oauth?code=...）
    @discardableResult
    static func handleOpenURL(_ url: URL) -> Bool {
        if let wxApi = NSClassFromString("WXApi") as? NSObject.Type {
            let handleSel = NSSelectorFromString("handleOpenURL:delegate:")
            if wxApi.responds(to: handleSel) {
                _ = wxApi.perform(handleSel, with: url, with: WeChatAuthDelegate.shared)
                return true
            }
        }
        return parseAuthCode(from: url)
    }

    @discardableResult
    static func parseAuthCode(from url: URL) -> Bool {
        guard url.scheme?.lowercased() == appId.lowercased() else { return false }
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return false }
        let code = components.queryItems?.first(where: { $0.name == "code" })?.value
        if let code, !code.isEmpty {
            NotificationCenter.default.post(
                name: .weChatAuthCodeReceived,
                object: nil,
                userInfo: ["code": code]
            )
            return true
        }
        if let errCode = components.queryItems?.first(where: { $0.name == "errCode" })?.value,
           errCode != "0" {
            let message = components.queryItems?.first(where: { $0.name == "errStr" })?.value
                ?? L10n.raw("微信授权失败", "WeChat authorization failed", lang: L10n.lang)
            NotificationCenter.default.post(
                name: .weChatAuthFailed,
                object: nil,
                userInfo: ["message": message]
            )
        }
        return false
    }

    @discardableResult
    static func pay(_ params: WeChatAppPayParams) -> Bool {
        guard isWeChatInstalled() else { return false }
        registerApp()

        guard let wxApi = NSClassFromString("WXApi") as? NSObject.Type else { return false }
        guard let reqClass = NSClassFromString("PayReq") as? NSObject.Type,
              let req = reqClass.init() as? NSObject else { return false }

        req.setValue(params.appid, forKey: "openID")
        req.setValue(params.partnerid, forKey: "partnerId")
        req.setValue(params.prepayid, forKey: "prepayId")
        req.setValue(params.package, forKey: "package")
        req.setValue(params.noncestr, forKey: "nonceStr")
        req.setValue(params.timestamp, forKey: "timeStamp")
        req.setValue(params.sign, forKey: "sign")

        let sendSel = NSSelectorFromString("sendReq:completion:")
        if wxApi.responds(to: sendSel) {
            typealias SendReq = @convention(c) (AnyObject, Selector, AnyObject, AnyObject?) -> Bool
            let imp = wxApi.method(for: sendSel)
            let fn = unsafeBitCast(imp, to: SendReq.self)
            return fn(wxApi, sendSel, req, nil)
        }

        let legacySel = NSSelectorFromString("sendReq:")
        if wxApi.responds(to: legacySel) {
            _ = wxApi.perform(legacySel, with: req)
            return true
        }
        return false
    }
}

/// 运行时接收 SendAuthResp（需链接 WechatOpenSDK）
private final class WeChatAuthDelegate: NSObject {
    static let shared = WeChatAuthDelegate()

    @objc func onResp(_ resp: NSObject) {
        let errCode = (resp.value(forKey: "errCode") as? Int32) ?? -1
        if errCode == 0, let code = resp.value(forKey: "code") as? String, !code.isEmpty {
            NotificationCenter.default.post(
                name: .weChatAuthCodeReceived,
                object: nil,
                userInfo: ["code": code]
            )
            return
        }
        let message = (resp.value(forKey: "errStr") as? String)
            ?? L10n.raw("微信授权已取消", "WeChat authorization cancelled", lang: L10n.lang)
        NotificationCenter.default.post(
            name: .weChatAuthFailed,
            object: nil,
            userInfo: ["message": message]
        )
    }
}
