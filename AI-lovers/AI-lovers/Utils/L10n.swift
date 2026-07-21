import Foundation

enum L10n {
    enum Key {
        // Tab / top
        case tabChats, tabMoments, tabAI, tabMe
        case titleChats, titleMoments, titleAI, titleMe

        // Common
        case ok, cancel
        case settings
        case myMoments
        case friends
        case editProfile
        case accountManagement
        case language
        case aiRecharge
        case aiRemaining
        case buyCredits
        case about
        case version
        case logout
        case logoutConfirmTitle
        case logoutConfirmMessage
        case deleteAccount
        case deleteAccountConfirmTitle
        case deleteAccountConfirmMessage
        case deleteAccountWarning
        case languageSwitchedTitle
        case languageSwitchedMessage

        // Moments
        case loading
        case momentsEmpty
        case postFirstMoment
        case loadMore
        case noMore

        // Notifications toast
        case toastNewMessage

        // AI 第三方数据共享披露（App Store 5.1.1(i) / 5.1.2(i)）
        case aiConsentTitle
        case aiConsentIntro
        case aiConsentDataSentHeader
        case aiConsentDataSentItem
        case aiConsentRecipientsHeader
        case aiConsentRecipientsDetail
        case aiConsentFooter
        case aiConsentAgree
        case aiConsentDecline
        case aiConsentPrivacyLink
        /// 登录/注册页：隐私政策同意文案
        case privacyAgreeLabel
    }

    static func effectiveLanguage(from selected: AppLanguage) -> AppLanguage {
        guard selected == .system else { return selected }
        let id = Locale.current.identifier.lowercased()
        if id.hasPrefix("zh") || id.contains("zh-") || id.contains("zh_") {
            return .zhHans
        }
        return .en
    }

    static func t(_ key: Key, lang selected: AppLanguage) -> String {
        let lang = effectiveLanguage(from: selected)

        switch (lang, key) {
        case (.en, .tabChats): return "Chats"
        case (.en, .tabMoments): return "Moments"
        case (.en, .tabAI): return "Characters"
        case (.en, .tabMe): return "Me"

        case (.en, .titleChats): return "Chats"
        case (.en, .titleMoments): return "Moments"
        case (.en, .titleAI): return "Characters"
        case (.en, .titleMe): return "Me"

        case (.en, .ok): return "OK"
        case (.en, .cancel): return "Cancel"
        case (.en, .settings): return "Settings"
        case (.en, .myMoments): return "My Moments"
        case (.en, .friends): return "Friends"
        case (.en, .editProfile): return "Edit Profile"
        case (.en, .accountManagement): return "Account Management"
        case (.en, .language): return "Language"
        case (.en, .aiRecharge): return "AI Recharge"
        case (.en, .aiRemaining): return "AI left"
        case (.en, .buyCredits): return "Buy credits"
        case (.en, .about): return "About"
        case (.en, .version): return "Version"
        case (.en, .logout): return "Log out"
        case (.en, .logoutConfirmTitle): return "Confirm log out"
        case (.en, .logoutConfirmMessage): return "Are you sure you want to log out?"
        case (.en, .deleteAccount): return "Delete Account"
        case (.en, .deleteAccountConfirmTitle): return "Delete Account"
        case (.en, .deleteAccountConfirmMessage): return "Are you sure you want to permanently delete your account? This action cannot be undone. All your data including messages, moments, and friends will be permanently deleted."
        case (.en, .deleteAccountWarning): return "This will permanently delete your account and all data."
        case (.en, .languageSwitchedTitle): return "Language switched"
        case (.en, .languageSwitchedMessage): return "Switched to “%@”."

        case (.en, .loading): return "Loading…"
        case (.en, .momentsEmpty): return "No moments yet"
        case (.en, .postFirstMoment): return "Post your first moment"
        case (.en, .loadMore): return "Loading more…"
        case (.en, .noMore): return "No more"

        case (.en, .toastNewMessage): return "New message"

        case (.en, .aiConsentTitle): return "AI Data Sharing"
        case (.en, .aiConsentIntro): return "To provide AI replies, we send your conversation text through our servers to third-party AI providers (e.g. OpenAI, Alibaba Tongyi) to generate responses."
        case (.en, .aiConsentDataSentHeader): return "Data we send"
        case (.en, .aiConsentDataSentItem): return "The text you enter in this conversation"
        case (.en, .aiConsentRecipientsHeader): return "Who receives the data"
        case (.en, .aiConsentRecipientsDetail): return "Our servers (message.cosmicps.com) and our third-party AI providers (to generate replies; providers may include OpenAI, Alibaba Cloud Tongyi, etc., as we use in production)."
        case (.en, .aiConsentFooter): return "We only use your conversation for AI replies after you tap \"Agree and continue\". You can view our full Privacy Policy in Settings at any time."
        case (.en, .aiConsentAgree): return "Agree and continue"
        case (.en, .aiConsentDecline): return "Decline"
        case (.en, .aiConsentPrivacyLink): return "Privacy Policy"
        case (.en, .privacyAgreeLabel): return "I have read and agree to the Privacy Policy"

        default:
            // zh-Hans / fallback（现有 app 大部分文案就是中文）
            switch key {
            case .tabChats: return "聊天"
            case .tabMoments: return "朋友圈"
            case .tabAI: return "角色"
            case .tabMe: return "我的"
            case .titleChats: return "聊天"
            case .titleMoments: return "朋友圈"
            case .titleAI: return "AI 角色"
            case .titleMe: return "我的"
            case .ok: return "好的"
            case .cancel: return "取消"
            case .settings: return "设置"
            case .myMoments: return "我的朋友圈"
            case .friends: return "好友管理"
            case .editProfile: return "编辑资料"
            case .accountManagement: return "账号管理"
            case .language: return "语言"
            case .aiRecharge: return "AI 充值"
            case .aiRemaining: return "AI 剩余次数"
            case .buyCredits: return "购买聊天次数"
            case .about: return "关于"
            case .version: return "版本"
            case .logout: return "退出登录"
            case .logoutConfirmTitle: return "确认退出"
            case .logoutConfirmMessage: return "确定要退出登录吗？"
            case .deleteAccount: return "删除账户"
            case .deleteAccountConfirmTitle: return "删除账户"
            case .deleteAccountConfirmMessage: return "确定要永久删除您的账户吗？此操作无法撤销。您的所有数据，包括消息、朋友圈和好友关系都将被永久删除。"
            case .deleteAccountWarning: return "这将永久删除您的账户和所有数据。"
            case .languageSwitchedTitle: return "语言已切换"
            case .languageSwitchedMessage: return "已切换为「%@」。"
            case .loading: return "加载中..."
            case .momentsEmpty: return "暂无朋友圈内容"
            case .postFirstMoment: return "发布第一条动态"
            case .loadMore: return "加载更多..."
            case .noMore: return "没有更多内容了"
            case .toastNewMessage: return "收到新消息"
            case .aiConsentTitle: return "使用 AI 功能须知"
            case .aiConsentIntro: return "为向您提供智能回复，我们需要将您与 AI 的对话内容经我们的服务器发送至第三方 AI 服务提供方（如 OpenAI、通义千问等）用于生成回复。"
            case .aiConsentDataSentHeader: return "我们会发送的数据"
            case .aiConsentDataSentItem: return "您在本对话中输入的文本内容"
            case .aiConsentRecipientsHeader: return "数据接收方"
            case .aiConsentRecipientsDetail: return "我们的服务器（message.cosmicps.com）以及我们合作的第三方 AI 服务提供方（用于生成回复，具体厂商可能包括 OpenAI、阿里云通义千问等，以实际使用的服务为准）。"
            case .aiConsentFooter: return "只有您点击「同意并继续」后，我们才会将您的对话内容用于 AI 回复生成。您可随时在设置中查看完整隐私政策。"
            case .aiConsentAgree: return "同意并继续"
            case .aiConsentDecline: return "不同意"
            case .aiConsentPrivacyLink: return "隐私政策"
            case .privacyAgreeLabel: return "我已阅读并同意《隐私政策》"
            }
        }
    }

    static func format(_ key: Key, lang: AppLanguage, _ arg: String) -> String {
        String(format: t(key, lang: lang), arg)
    }

    /// 快速双语：中文/英文二选一（避免为每个字符串都建 key）
    static func raw(_ zh: String, _ en: String, lang selected: AppLanguage) -> String {
        effectiveLanguage(from: selected) == .en ? en : zh
    }

    static func toastMomentLike(lang: AppLanguage, name: String) -> String {
        let l = effectiveLanguage(from: lang)
        switch l {
        case .en:
            return "\(name) liked your moment"
        default:
            return "\(name) 赞了你的朋友圈"
        }
    }

    static func toastMomentComment(lang: AppLanguage, name: String) -> String {
        let l = effectiveLanguage(from: lang)
        switch l {
        case .en:
            return "\(name) commented on your moment"
        default:
            return "\(name) 评论了你的朋友圈"
        }
    }

    /// 当前语言（供 ViewModel / Service 使用）
    static var lang: AppLanguage { AppLanguageSettings.currentLanguage }

    /// 错误前缀 + 本地化错误信息
    static func err(_ zhPrefix: String, _ enPrefix: String, error: Error) -> String {
        let msg = (error as? APIError)?.localizedMessage ?? error.localizedDescription
        return raw(zhPrefix, enPrefix, lang: lang) + msg
    }

    /// 媒体消息占位符
    static func mediaPlaceholder(_ type: String) -> String {
        switch type {
        case "image": return raw("[图片]", "[Image]", lang: lang)
        case "video": return raw("[视频]", "[Video]", lang: lang)
        case "audio": return raw("[语音]", "[Audio]", lang: lang)
        case "file": return raw("[文件]", "[File]", lang: lang)
        case "location": return raw("[位置]", "[Location]", lang: lang)
        case "sticker": return raw("[表情]", "[Sticker]", lang: lang)
        default: return raw("[消息]", "[Message]", lang: lang)
        }
    }

    static var userFallback: String { raw("用户", "User", lang: lang) }

    /// 应用显示名称
    static func appName(lang selected: AppLanguage = lang) -> String {
        raw("浮生寰语", "VanishWord", lang: selected)
    }

    /// API 请求用语言码（与后端 notifyService.resolveEmailLang 对齐）
    static func apiLanguageCode(from selected: AppLanguage = lang) -> String {
        effectiveLanguage(from: selected) == .en ? "en" : "zh"
    }

    /// 验证码发送成功后的提示（含垃圾箱提醒）
    static func verificationCodeSentHint(lang selected: AppLanguage = lang) -> String {
        raw(
            "验证码已发送。如未收到，请检查垃圾箱或垃圾邮件文件夹。",
            "Verification code sent. If you don't see it, check your spam or junk folder.",
            lang: selected
        )
    }
}

