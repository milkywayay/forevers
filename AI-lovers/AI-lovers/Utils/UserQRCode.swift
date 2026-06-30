import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

enum UserQRCode {
    static let webBase = "https://message.cosmicps.com/u"

    static func payload(for userId: Int) -> String {
        "\(webBase)/\(userId)"
    }

    static func parseUserId(from raw: String) -> Int? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        if let url = URL(string: text) {
            if url.scheme == "forevers", url.host == "user" {
                return Int(url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")))
            }
            if url.pathComponents.contains("u"), let last = url.pathComponents.last, let id = Int(last) {
                return id
            }
        }

        if text.contains("/u/"), let part = text.split(separator: "/").last, let id = Int(part) {
            return id
        }

        return Int(text)
    }

    private static let cache = NSCache<NSString, UIImage>()

    static func image(for userId: Int, size: CGFloat = 260) -> UIImage? {
        let key = "\(userId)_\(Int(size))" as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }
        guard let generated = makeImage(from: payload(for: userId), size: size) else {
            return nil
        }
        cache.setObject(generated, forKey: key)
        return generated
    }

    static func prewarm(userId: Int, size: CGFloat = 260) {
        Task.detached(priority: .utility) {
            _ = image(for: userId, size: size)
        }
    }

    static func makeImage(from payload: String, size: CGFloat = 240) -> UIImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(payload.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scale = size / output.extent.width
        let scaled = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    /// 生成可保存/分享的二维码名片图
    static func makeCardImage(nickname: String, payload: String, hint: String) -> UIImage? {
        guard let qrImage = makeImage(from: payload, size: 280) else { return nil }

        let width: CGFloat = 340
        let height: CGFloat = 420
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height))

        return renderer.image { _ in
            UIColor.white.setFill()
            UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: width, height: height), cornerRadius: 24).fill()

            let title = nickname as NSString
            let titleFont = UIFont.systemFont(ofSize: 22, weight: .semibold)
            let titleRect = CGRect(x: 24, y: 28, width: width - 48, height: 30)
            title.draw(in: titleRect, withAttributes: [
                .font: titleFont,
                .foregroundColor: UIColor.label,
                .paragraphStyle: centeredParagraph()
            ])

            let qrSide: CGFloat = 280
            let qrOrigin = CGPoint(x: (width - qrSide) / 2, y: 72)
            qrImage.draw(in: CGRect(origin: qrOrigin, size: CGSize(width: qrSide, height: qrSide)))

            let hintText = hint as NSString
            let hintFont = UIFont.systemFont(ofSize: 14, weight: .regular)
            let hintRect = CGRect(x: 24, y: height - 52, width: width - 48, height: 36)
            hintText.draw(in: hintRect, withAttributes: [
                .font: hintFont,
                .foregroundColor: UIColor.secondaryLabel,
                .paragraphStyle: centeredParagraph()
            ])
        }
    }

    private static func centeredParagraph() -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        return style
    }
}
