import Foundation

struct APIConfig {
    // ============================================
    // SSH连接配置（运维参考，勿把密码写入仓库）
    // ============================================
    static let sshHost = "82.156.87.57"
    static let sshUser = "root"
    static let sshPort = 22
    static let sshPath = "/www/wwwroot/message.cosmicps.com"
    /// 硅谷机（腾讯云 Santa Clara）；SSH 需公钥，勿提交 root 密码
    static let sshHostNA = "43.162.95.109"

    static let sshStrictHostKeyChecking = false
    static let sshConnectTimeout = 30

    // ============================================
    // API服务器配置（按 ServerRegion 分流）
    // ============================================
    static let chinaBaseURL = ServerRegion.china.baseURL
    static let chinaSocketURL = ServerRegion.china.socketURL
    static let naBaseURL = ServerRegion.siliconValley.baseURL
    static let naSocketURL = ServerRegion.siliconValley.socketURL

    /// 兼容旧命名：国内默认节点
    static let baseURL = chinaBaseURL
    static let socketURL = chinaSocketURL

    static let devBaseURL = "http://localhost:3000/api"
    static let devSocketURL = "http://localhost:3000"

    static var activeRegion: ServerRegion {
        ServerRegionRouter.current
    }

    static var currentBaseURL: String {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "use_ssh_tunnel") {
            return devBaseURL
        }
        #endif
        return activeRegion.baseURL
    }

    static var currentSocketURL: String {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "use_ssh_tunnel") {
            return devSocketURL
        }
        #endif
        return activeRegion.socketURL
    }

    /// TLS / ATS 相关可信主机（精确匹配，避免子串绕过）
    static var trustedAPIHosts: Set<String> {
        [
            "message.cosmicps.com",
            "cosmicps.com",
            "www.cosmicps.com",
            "api.cosmicps.com",
            "82.156.87.57",
            "43.162.95.109",
        ]
    }

    static func isTrustedAPIHost(_ host: String) -> Bool {
        let h = host.lowercased()
        if trustedAPIHosts.contains(h) { return true }
        // 腾讯云 COS 等资源域名
        if h.hasSuffix(".myqcloud.com") { return true }
        if h.hasSuffix(".cosmicps.com") { return true }
        return false
    }

    static func buildSSHCommand(host: String = sshHost) -> String {
        var cmd = "ssh"
        if sshPort != 22 {
            cmd += " -p \(sshPort)"
        }
        if !sshStrictHostKeyChecking {
            cmd += " -o StrictHostKeyChecking=no"
        }
        if sshConnectTimeout > 0 {
            cmd += " -o ConnectTimeout=\(sshConnectTimeout)"
        }
        cmd += " \(sshUser)@\(host)"
        return cmd
    }

    static func buildSSHTunnelCommand(localPort: Int = 3000, remoteHost: String = "127.0.0.1", remotePort: Int = 3001) -> String {
        var cmd = buildSSHCommand()
        cmd += " -L \(localPort):\(remoteHost):\(remotePort) -N"
        return cmd
    }
}
