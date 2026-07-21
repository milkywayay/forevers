import SwiftUI

// MARK: - 浮生寰语 · 高端设计系统（2024–2025 潮流）
// 风格：简约、留白、柔和阴影、大圆角、统一强调色

struct AppTheme {
    // MARK: - 语义色（浅色 / 深色自适应）
    static let background = Color(.systemGroupedBackground)
    static let secondaryBackground = Color(.secondarySystemGroupedBackground)
    static let tertiaryBackground = Color(.tertiarySystemGroupedBackground)
    static let cardBackground = Color(.systemBackground)
    
    static let primaryText = Color.primary
    static let secondaryText = Color.secondary
    static let tertiaryText = Color(.tertiaryLabel)
    
    /// 品牌主色：沉稳青绿（高端感，可被用户主题覆盖）
    static let accentGreen = Color(red: 0.05, green: 0.65, blue: 0.52)   // #0DA685
    static let accentBlue = Color(red: 0.25, green: 0.55, blue: 0.95)
    static let accentInstagramStart = Color(red: 0.99, green: 0.26, blue: 0.41)
    static let accentInstagramEnd = Color(red: 0.95, green: 0.48, blue: 0.16)
    
    /// 高端渐变（登录/强调用）
    static let gradientPrimary = LinearGradient(
        colors: [
            Color(red: 0.08, green: 0.45, blue: 0.55),
            Color(red: 0.12, green: 0.35, blue: 0.48)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    static let gradientAccent = LinearGradient(
        colors: [
            Color(red: 0.05, green: 0.65, blue: 0.52),
            Color(red: 0.08, green: 0.52, blue: 0.48)
        ],
        startPoint: .leading,
        endPoint: .trailing
    )
    
    static let unreadBadge = Color.red
    static let onlineIndicator = Color(red: 0.20, green: 0.78, blue: 0.35)
    
    // MARK: - 间距（8pt 网格，略加大留白）
    static let spacingXXS: CGFloat = 4
    static let spacingXS: CGFloat = 8
    static let spacingS: CGFloat = 14
    static let padding: CGFloat = 20
    static let spacing: CGFloat = 14
    static let spacingL: CGFloat = 24
    static let spacingXL: CGFloat = 32
    
    // MARK: - 圆角（大圆角潮流）
    static let cornerRadiusS: CGFloat = 10
    static let cornerRadius: CGFloat = 14
    static let cornerRadiusL: CGFloat = 20
    static let cornerRadiusXL: CGFloat = 24
    static let bubbleCornerRadius: CGFloat = 20
    static let avatarCornerRadius: CGFloat = 14
    
    // MARK: - 阴影（柔和、多层）
    static let cardShadow = Shadow(color: Color.black.opacity(0.06), radius: 16, x: 0, y: 6)
    static let cardShadowLight = Shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 2)
    static let bubbleShadow = Shadow(color: Color.black.opacity(0.06), radius: 6, x: 0, y: 2)
    
    struct Shadow {
        let color: Color
        let radius: CGFloat
        let x: CGFloat
        let y: CGFloat
    }
    
    // MARK: - 字体（层级清晰、略加大标题）
    enum Typography {
        static let largeTitle = Font.system(size: 30, weight: .bold)
        static let title1 = Font.system(size: 24, weight: .bold)
        static let title2 = Font.system(size: 21, weight: .semibold)
        static let title3 = Font.system(size: 18, weight: .semibold)
        static let headline = Font.system(size: 17, weight: .semibold)
        static let body = Font.system(size: 16, weight: .regular)
        static let callout = Font.system(size: 15, weight: .regular)
        static let subheadline = Font.system(size: 14, weight: .regular)
        static let footnote = Font.system(size: 13, weight: .regular)
        static let caption = Font.system(size: 12, weight: .regular)
        static let caption2 = Font.system(size: 11, weight: .regular)
    }
}

// MARK: - 视图修饰器
struct CardModifier: ViewModifier {
    var cornerRadius: CGFloat = AppTheme.cornerRadiusL
    var padding: CGFloat = AppTheme.padding
    
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(AppTheme.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .shadow(
                color: AppTheme.cardShadow.color,
                radius: AppTheme.cardShadow.radius,
                x: AppTheme.cardShadow.x,
                y: AppTheme.cardShadow.y
            )
    }
}

struct ListRowCardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.vertical, AppTheme.spacingXS)
            .padding(.horizontal, AppTheme.padding)
            .background(AppTheme.cardBackground)
            .listRowInsets(EdgeInsets(top: AppTheme.spacingXXS, leading: AppTheme.padding, bottom: AppTheme.spacingXXS, trailing: AppTheme.padding))
            .listRowBackground(AppTheme.cardBackground)
    }
}

extension View {
    func cardStyle(cornerRadius: CGFloat = AppTheme.cornerRadiusL, padding: CGFloat = AppTheme.padding) -> some View {
        modifier(CardModifier(cornerRadius: cornerRadius, padding: padding))
    }

    /// 在次级页面隐藏主 Tab 底栏（iOS 18 浮动 TabBar 需 SwiftUI toolbar API）
    func hidesMainTabBar() -> some View {
        toolbar(.hidden, for: .tabBar)
    }
}

// MARK: - 主按钮样式
struct PrimaryButtonStyle: ButtonStyle {
    var color: Color = AppTheme.accentGreen
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppTheme.Typography.headline)
            .foregroundColor(.white)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.cornerRadiusL, style: .continuous)
                    .fill(color)
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .opacity(configuration.isPressed ? 0.92 : 1.0)
            .animation(.easeOut(duration: 0.2), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    var color: Color = AppTheme.accentGreen
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppTheme.Typography.headline)
            .foregroundColor(color)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.cornerRadiusL, style: .continuous)
                    .fill(color.opacity(0.12))
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.2), value: configuration.isPressed)
    }
}

// MARK: - 搜索栏样式
struct SearchBarStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, AppTheme.spacingS)
            .padding(.vertical, 12)
            .background(AppTheme.tertiaryBackground)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius, style: .continuous))
            .font(AppTheme.Typography.callout)
    }
}

extension View {
    func searchBarStyle() -> some View {
        modifier(SearchBarStyle())
    }
}

// MARK: - 分割线
struct ThinDivider: View {
    var body: some View {
        Divider()
            .background(Color(.separator).opacity(0.5))
            .padding(.leading, 0)
    }
}
