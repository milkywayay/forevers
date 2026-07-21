import SwiftUI

/// 可点击预览的头像 URL 包装
struct AvatarPreviewItem: Identifiable, Hashable {
    let id: String
    let url: URL

    init(url: URL) {
        self.url = url
        self.id = url.absoluteString
    }
}

enum AvatarPreviewActivation {
    case tap
    case longPress
}

/// 通用头像全屏预览入口
struct PreviewableAvatar<Content: View>: View {
    let urlString: String?
    var activation: AvatarPreviewActivation = .tap
    @ViewBuilder var content: () -> Content

    @State private var previewItem: AvatarPreviewItem?

    var body: some View {
        content()
            .contentShape(Rectangle())
            .modifier(AvatarPreviewGestureModifier(activation: activation, action: openPreview))
            .fullScreenCover(item: $previewItem) { item in
                ChatImagePreviewView(url: item.url)
            }
            .accessibilityAddTraits(.isButton)
    }

    private func openPreview() {
        guard let raw = urlString?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty,
              let url = URL(string: raw) else { return }
        previewItem = AvatarPreviewItem(url: url)
    }
}

private struct AvatarPreviewGestureModifier: ViewModifier {
    let activation: AvatarPreviewActivation
    let action: () -> Void

    func body(content: Content) -> some View {
        switch activation {
        case .tap:
            content.onTapGesture(perform: action)
        case .longPress:
            content.onLongPressGesture(minimumDuration: 0.35, perform: action)
        }
    }
}

extension View {
    /// 给任意头像视图加上预览（无 URL 时不响应）
    func previewableAvatar(
        urlString: String?,
        activation: AvatarPreviewActivation = .tap
    ) -> some View {
        PreviewableAvatar(urlString: urlString, activation: activation) { self }
    }
}
