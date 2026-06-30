import Foundation

struct APIError: Error, LocalizedError {
    let statusCode: Int
    let message: String
    let code: String?
    
    init(statusCode: Int, message: String, code: String? = nil) {
        self.statusCode = statusCode
        self.message = message
        self.code = code
    }
    
    var errorDescription: String? {
        return localizedMessage
    }

    /// 按错误码 + 当前语言返回友好文案；无匹配时回退到后端原始 message
    var localizedMessage: String {
        let isEn = AppLanguage.en == L10n.effectiveLanguage(from: AppLanguageSettings.currentLanguage)
        if let code = code, let mapped = APIError.localizedText(for: code, isEn: isEn) {
            return mapped
        }
        return message
    }

    private static func localizedText(for code: String, isEn: Bool) -> String? {
        let map: [String: (String, String)] = [
            // 网络
            "NET_NO_INTERNET": ("网络连接失败，请检查网络", "No internet connection. Please check your network."),
            "NET_TIMEOUT": ("请求超时，请稍后重试", "Request timed out. Please try again."),
            "NET_NO_HOST": ("找不到服务器，请检查网络", "Server not found. Please check your network."),
            "NET_CANNOT_CONNECT": ("无法连接到服务器，请稍后重试", "Cannot connect to the server. Please try again later."),
            // 好友
            "NOT_FRIEND": ("你们已不是好友", "You are no longer friends."),
            "FRIEND_REQUEST_EXISTS": ("已经是好友或已有待处理请求", "Already friends or a request is pending."),
            "BLOCKED_BY_TARGET": ("无法添加该用户", "Unable to add this user."),
            "YOU_BLOCKED_TARGET": ("你已拉黑该用户，请先解除拉黑", "You have blocked this user. Unblock first."),
            "NO_PENDING_REQUEST": ("好友请求已失效或已处理，请刷新列表或让对方重新发送", "This friend request expired or was already handled. Refresh the list or ask them to send again."),
            "ALREADY_FRIENDS": ("你们已是好友", "You are already friends."),
            "NOT_BLOCKED": ("未拉黑该用户", "This user is not blocked."),
            "INVALID_FRIEND_ID": ("无效的用户", "Invalid user."),
            // 聊天
            "EMPTY_MESSAGE": ("消息内容不能为空", "Message cannot be empty."),
            "MESSAGE_TOO_LONG": ("消息内容过长", "Message is too long."),
            "MESSAGE_NOT_FOUND": ("消息不存在", "Message not found."),
            "NOT_OWN_MESSAGE": ("只能撤回自己的消息", "You can only recall your own messages."),
            // AI
            "AI_PAYMENT_REQUIRED": ("聊天次数已用完，请充值后继续", "You've run out of chats. Please recharge to continue."),
            "AI_EMPTY_REPLY": ("AI 未返回有效内容，请重试", "AI returned no content. Please try again.")
        ]
        guard let pair = map[code] else { return nil }
        return isEn ? pair.1 : pair.0
    }

    static func from(_ error: Error) -> APIError {
        if let apiError = error as? APIError {
            return apiError
        }
        
        if let urlError = error as? URLError {
            let message: String
            let code: String
            switch urlError.code {
            case .notConnectedToInternet:
                message = "网络连接失败，请检查网络"; code = "NET_NO_INTERNET"
            case .timedOut:
                message = "请求超时，请稍后重试"; code = "NET_TIMEOUT"
            case .cannotFindHost:
                message = "找不到服务器，请检查网络"; code = "NET_NO_HOST"
            case .cannotConnectToHost:
                message = "无法连接到服务器，请稍后重试"; code = "NET_CANNOT_CONNECT"
            default:
                message = urlError.localizedDescription; code = "URL_ERROR"
            }
            return APIError(statusCode: urlError.code.rawValue, message: message, code: code)
        }
        
        return APIError(statusCode: 0, message: error.localizedDescription)
    }
}