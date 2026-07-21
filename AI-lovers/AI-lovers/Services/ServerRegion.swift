import Foundation

/// 应用后端区域：中国大陆走国内机，其余走硅谷机。
enum ServerRegion: String, CaseIterable {
    case china
    case siliconValley

    var displayName: String {
        switch self {
        case .china: return "中国"
        case .siliconValley: return "硅谷"
        }
    }

    var baseURL: String {
        switch self {
        case .china: return "https://message.cosmicps.com/api"
        case .siliconValley: return "https://43.162.95.109/api"
        }
    }

    var socketURL: String {
        switch self {
        case .china: return "https://message.cosmicps.com"
        case .siliconValley: return "https://43.162.95.109"
        }
    }

    var apiHost: String {
        switch self {
        case .china: return "message.cosmicps.com"
        case .siliconValley: return "43.162.95.109"
        }
    }
}

/// 按设备地域推断并持久化当前 API 节点；登录后保持不变，避免账号串服。
enum ServerRegionRouter {
    private static let storageKey = "preferred_server_region"

    static var current: ServerRegion {
        if let raw = UserDefaults.standard.string(forKey: storageKey),
           let saved = ServerRegion(rawValue: raw) {
            return saved
        }
        let detected = detectFromDevice()
        UserDefaults.standard.set(detected.rawValue, forKey: storageKey)
        return detected
    }

    /// 显式切换节点（调试或账号跨区时用）；会触发 Socket 重建由调用方处理。
    static func setRegion(_ region: ServerRegion) {
        let previous = current
        UserDefaults.standard.set(region.rawValue, forKey: storageKey)
        if previous != region {
            NotificationCenter.default.post(
                name: NSNotification.Name("ServerRegionDidChange"),
                object: nil,
                userInfo: ["region": region.rawValue]
            )
        }
    }

    /// 首次安装 / 未登录时按设备地域自动选择。
    static func ensureResolved() {
        _ = current
    }

    /// 登出后可重新按设备地域分流（可选）。
    static func resetToDeviceRegion() {
        let detected = detectFromDevice()
        setRegion(detected)
    }

    static func detectFromDevice() -> ServerRegion {
        if isChinaMainlandDevice() {
            return .china
        }
        return .siliconValley
    }

    /// 中国大陆：区域码 CN，或常见国内时区。
    static func isChinaMainlandDevice() -> Bool {
        if #available(iOS 16, *) {
            if let region = Locale.current.region?.identifier.uppercased(), region == "CN" {
                return true
            }
        } else if let region = Locale.current.regionCode?.uppercased(), region == "CN" {
            return true
        }

        let tz = TimeZone.current.identifier
        let chinaTimeZones: Set<String> = [
            "Asia/Shanghai",
            "Asia/Chongqing",
            "Asia/Harbin",
            "Asia/Urumqi",
            "Asia/Kashgar",
            "PRC",
        ]
        if chinaTimeZones.contains(tz) {
            return true
        }

        // 简体中文 + 未识别为海外时区时，倾向国内（覆盖部分未改系统区域的国内用户）
        let lang: String?
        if #available(iOS 16, *) {
            lang = Locale.current.language.languageCode?.identifier
        } else {
            lang = Locale.current.languageCode
        }
        if lang == "zh" {
            let overseasHints = ["America/", "Europe/", "Australia/", "Pacific/", "Africa/", "Atlantic/"]
            if !overseasHints.contains(where: { tz.hasPrefix($0) }) {
                return true
            }
        }

        return false
    }
}
