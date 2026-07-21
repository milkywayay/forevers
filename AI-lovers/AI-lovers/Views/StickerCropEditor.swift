import SwiftUI
import UIKit

/// 微信式正方形裁剪：拖动缩放后导出静图 JPEG
struct StickerCropEditor: View {
    let sourceImage: UIImage
    var onCancel: () -> Void
    var onCrop: (UIImage) -> Void

    @EnvironmentObject var languageSettings: AppLanguageSettings
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    private let cropSide: CGFloat = 280

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                GeometryReader { geo in
                    let side = min(cropSide, geo.size.width - 40)
                    ZStack {
                        Image(uiImage: sourceImage)
                            .resizable()
                            .scaledToFill()
                            .frame(width: side * scale, height: side * scale)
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
                                        scale = max(1, min(4, lastScale * v))
                                    }
                                    .onEnded { _ in lastScale = scale }
                            )

                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.white, lineWidth: 2)
                            .frame(width: side, height: side)
                            .allowsHitTesting(false)

                        Color.black.opacity(0.45)
                            .mask(
                                Rectangle()
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .frame(width: side, height: side)
                                            .blendMode(.destinationOut)
                                    )
                                    .compositingGroup()
                            )
                            .allowsHitTesting(false)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .navigationTitle(L10n.raw("裁剪表情", "Crop sticker", lang: languageSettings.current))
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

    private func renderCrop() -> UIImage? {
        let side = cropSide
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side))
        return renderer.image { ctx in
            let imgSize = sourceImage.size
            guard imgSize.width > 0, imgSize.height > 0 else { return }
            let base = max(side / imgSize.width, side / imgSize.height)
            let drawW = imgSize.width * base * scale
            let drawH = imgSize.height * base * scale
            let x = (side - drawW) / 2 + offset.width
            let y = (side - drawH) / 2 + offset.height
            sourceImage.draw(in: CGRect(x: x, y: y, width: drawW, height: drawH))
        }
    }
}

/// 选图后逐张裁剪（GIF 跳过裁剪，直接保留原数据）
struct StickerMakeFlow: View {
    @Binding var images: [UIImage]
    @Binding var gifDataList: [Data]
    var onFinished: () -> Void

    @EnvironmentObject var languageSettings: AppLanguageSettings
    @State private var pendingCrop: UIImage?
    @State private var cropped: [UIImage] = []
    @State private var queue: [UIImage] = []

    var body: some View {
        Group {
            if let pendingCrop {
                StickerCropEditor(
                    sourceImage: pendingCrop,
                    onCancel: {
                        advanceQueue()
                    },
                    onCrop: { img in
                        cropped.append(img)
                        advanceQueue()
                    }
                )
            } else {
                Color.clear.onAppear {
                    queue = images
                    cropped = []
                    advanceQueue()
                }
            }
        }
    }

    private func advanceQueue() {
        if queue.isEmpty {
            images = cropped
            onFinished()
            pendingCrop = nil
        } else {
            pendingCrop = queue.removeFirst()
        }
    }
}
