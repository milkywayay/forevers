import SwiftUI

/// 自适应图片容器：根据真实图片尺寸计算展示尺寸（竖图不被横框撑满）
struct AdaptiveRemoteImage: View {
    let url: URL
    let maxSize: CGSize
    let minSize: CGSize
    let cornerRadius: CGFloat
    let backgroundOpacity: Double
    let onTap: (() -> Void)?

    @State private var naturalSize: CGSize?

    init(
        url: URL,
        maxSize: CGSize,
        minSize: CGSize = CGSize(width: 120, height: 120),
        cornerRadius: CGFloat = 12,
        backgroundOpacity: Double = 0.03,
        onTap: (() -> Void)? = nil
    ) {
        self.url = url
        self.maxSize = maxSize
        self.minSize = minSize
        self.cornerRadius = cornerRadius
        self.backgroundOpacity = backgroundOpacity
        self.onTap = onTap
    }

    var body: some View {
        let target = targetSize()
        SecureAsyncImage(
            url: url,
            onUIImage: { ui in
                // UIImage.size 是点尺寸；用于计算宽高比足够
                naturalSize = ui.size
            },
            content: { image in
                image
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            },
            placeholder: {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.gray.opacity(0.2))
                    .frame(width: max(minSize.width, 160), height: max(minSize.height, 160))
                    .overlay(ProgressView())
            }
        )
        .frame(width: target.width, height: target.height)
        .background(Color.black.opacity(backgroundOpacity))
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .onTapGesture {
            onTap?()
        }
    }

    private func targetSize() -> CGSize {
        guard let s = naturalSize, s.width > 0, s.height > 0 else {
            // 未知尺寸：给一个不夸张的默认
            return CGSize(width: min(maxSize.width, 220), height: min(maxSize.height, 220))
        }

        // 先按 maxSize 等比缩放
        let fitScale = min(maxSize.width / s.width, maxSize.height / s.height, 1.0)
        var w = s.width * fitScale
        var h = s.height * fitScale

        // 再保证不小于 minSize（但不超过 maxSize）
        let needUpScale = max(minSize.width / max(s.width, 1), minSize.height / max(s.height, 1), 1.0)
        let upScale = min(needUpScale, maxSize.width / s.width, maxSize.height / s.height)

        if w < minSize.width || h < minSize.height {
            w = s.width * upScale
            h = s.height * upScale
        }

        // 最终兜底
        w = min(maxSize.width, max(minSize.width, w))
        h = min(maxSize.height, max(minSize.height, h))
        return CGSize(width: w, height: h)
    }
}

