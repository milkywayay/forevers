import Foundation

struct APIConfig {
    // ============================================
    // SSH连接配置
    // ============================================
    // SSH服务器信息（用于SSH隧道或直接连接）
    static let sshHost = "82.156.87.57"
    static let sshUser = "root"
    static let sshPort = 22
    static let sshPath = "/www/wwwroot/message.cosmicps.com"
    
    // SSH连接选项
    static let sshStrictHostKeyChecking = false  // 开发环境可设为false
    static let sshConnectTimeout = 30
    
    // ============================================
    // API服务器配置
    // ============================================
    // 生产环境URL
    static let baseURL = "https://message.cosmicps.com/api"
    static let socketURL = "https://message.cosmicps.com"
    
    // 开发环境URL（通过SSH隧道时使用）
    // 如果使用SSH隧道，将本地端口映射到远程服务器
    // 例如: ssh -L 3000:127.0.0.1:3001 root@82.156.87.57
    static let devBaseURL = "http://localhost:3000/api"
    static let devSocketURL = "http://localhost:3000"
    
    // 当前使用的URL（根据环境自动切换）
    #if DEBUG
    // 开发环境：可以通过SSH隧道连接
    static var currentBaseURL: String {
        // 检查是否使用SSH隧道模式
        if UserDefaults.standard.bool(forKey: "use_ssh_tunnel") {
            return devBaseURL
        }
        return baseURL
    }
    
    static var currentSocketURL: String {
        if UserDefaults.standard.bool(forKey: "use_ssh_tunnel") {
            return devSocketURL
        }
        return socketURL
    }
    #else
    // 生产环境：始终使用HTTPS
    static let currentBaseURL = baseURL
    static let currentSocketURL = socketURL
    #endif
    
    // ============================================
    // SSH连接辅助方法
    // ============================================
    /// 构建SSH连接命令字符串（用于调试和文档）
    static func buildSSHCommand() -> String {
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
        
        cmd += " \(sshUser)@\(sshHost)"
        
        return cmd
    }
    
    /// 构建SSH隧道命令字符串（用于本地开发）
    /// - Parameters:
    ///   - localPort: 本地端口
    ///   - remoteHost: 远程主机（通常是127.0.0.1）
    ///   - remotePort: 远程端口
    static func buildSSHTunnelCommand(localPort: Int = 3000, remoteHost: String = "127.0.0.1", remotePort: Int = 3001) -> String {
        var cmd = buildSSHCommand()
        cmd += " -L \(localPort):\(remoteHost):\(remotePort) -N"
        return cmd
    }
}
