import SwiftUI
import UIKit

/// 聊天背景裁剪：按手机竖屏比例（约 9:19.5）拖动缩放后导出
struct AspectCropEditor: View {
    let sourceImage: UIImage
    var aspectWidth: CGFloat = 9
    var aspectHeight: CGFloat = 19.5
    var title: String = ""
    var onCancel: () -> Void
    var onCrop: (UIImage) -> Void

    @EnvironmentObject var languageSettings: AppLanguageSettings
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                GeometryReader { geo in
                    let maxW = geo.size.width - 32
                    let maxH = geo.size.height - 120
                    let frame = fittedCropFrame(maxWidth: maxW, maxHeight: maxH)
                    ZStack {
                        Image(uiImage: sourceImage)
                            .resizable()
                            .scaledToFill()
                            .frame(width: frame.width * scale, height: frame.height * scale)
                            .offset(offset)
                            .gesture(
                                DragGesture()
                                    .onChanged { v in
                                        offset = CGSize(
                                            width: lastOffset.width + v.translation.width,
                                            height: lastOffset.height + v.translation.height
                                        )
                                    }
                                    .onEnded { _ in lastOffset = offset }
                            )
                            .simultaneousGesture(
                                MagnificationGesture()
                                    .onChanged { v in
                                        scale = max(1, min(5, lastScale * v))
                                    }
                                    .onEnded { _ in lastScale = scale }
                            )

                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color.white, lineWidth: 2)
                            .frame(width: frame.width, height: frame.height)
                            .allowsHitTesting(false)

                        Color.black.opacity(0.5)
                            .mask(
                                Rectangle()
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .frame(width: frame.width, height: frame.height)
                                            .blendMode(.destinationOut)
                                    )
                                    .compositingGroup()
                            )
                            .allowsHitTesting(false)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .navigationTitle(title.isEmpty
                ? L10n.raw("裁剪背景", "Crop background", lang: languageSettings.current)
                : title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.raw("取消", "Cancel", lang: languageSettings.current), action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.raw("完成", "Done", lang: languageSettings.current)) {
                        if let cropped = renderCrop() {
                            onCrop(cropped)
                        }
                    }
                }
            }
        }
    }

    private func fittedCropFrame(maxWidth: CGFloat, maxHeight: CGFloat) -> CGSize {
        let ratio = aspectWidth / max(aspectHeight, 0.1)
        var w = maxWidth
        var h = w / ratio
        if h > maxHeight {
            h = maxHeight
            w = h * ratio
        }
        return CGSize(width: w, height: h)
    }

    private func renderCrop() -> UIImage? {
        // 导出较高分辨率竖图，适配聊天全屏背景
        let exportW: CGFloat = 1080
        let exportH = exportW * (aspectHeight / max(aspectWidth, 0.1))
        let frame = CGSize(width: exportW, height: exportH)
        let renderer = UIGraphicsImageRenderer(size: frame)
        return renderer.image { _ in
            let imgSize = sourceImage.size
            guard imgSize.width > 0, imgSize.height > 0 else { return }
            // 与预览一致：先 cover 再乘 scale，再加 offset（按预览框比例换算）
            let preview = fittedCropFrame(maxWidth: UIScreen.main.bounds.width - 32, maxHeight: UIScreen.main.bounds.height - 220)
            let unit = frame.width / max(preview.width, 1)
            let base = max(preview.width / imgSize.width, preview.height / imgSize.height)
            let drawW = imgSize.width * base * scale * unit
            let drawH = imgSize.height * base * scale * unit
            let x = (frame.width - drawW) / 2 + offset.width * unit
            let y = (frame.height - drawH) / 2 + offset.height * unit
            sourceImage.draw(in: CGRect(x: x, y: y, width: drawW, height: drawH))
        }
    }
}
