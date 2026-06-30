import Foundation
import UIKit

/// 图片本地缓存：按 URL 存盘，先读本地再网络，网络成功后写回本地
final class ImageCacheService {
    static let shared = ImageCacheService()
    
    private let fileManager = FileManager.default
    private let queue = DispatchQueue(label: "com.ai-lovers.imagecache", attributes: .concurrent)
    private var memoryCache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 100
        c.totalCostLimit = 50 * 1024 * 1024 // 50MB
        return c
    }()
    
    private var cacheDirectory: URL {
        let dir = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first!
            .appendingPathComponent("ImageCache", isDirectory: true)
        if !fileManager.fileExists(atPath: dir.path) {
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }
    
    private func cacheKey(for url: URL) -> String {
        url.absoluteString.data(using: .utf8).map { $0.base64EncodedString().replacingOccurrences(of: "/", with: "_") } ?? url.absoluteString
    }
    
    private func fileURL(for url: URL) -> URL {
        cacheDirectory.appendingPathComponent(cacheKey(for: url), isDirectory: false)
    }
    
    /// 先从内存/磁盘取图，没有再返回 nil（由调用方再请求网络）
    func image(for url: URL) -> UIImage? {
        let key = cacheKey(for: url) as NSString
        if let mem = memoryCache.object(forKey: key) { return mem }
        return queue.sync {
            let path = fileURL(for: url).path
            guard fileManager.fileExists(atPath: path),
                  let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
                  let img = UIImage(data: data) else { return nil }
            memoryCache.setObject(img, forKey: key)
            return img
        }
    }
    
    /// 将图片数据写入磁盘并放入内存缓存（网络加载成功后调用）
    func save(data: Data, for url: URL) {
        guard UIImage(data: data) != nil else { return }
        let key = cacheKey(for: url) as NSString
        let path = fileURL(for: url)
        queue.async(flags: .barrier) { [weak self] in
            try? data.write(to: path)
            if let img = UIImage(data: data) {
                self?.memoryCache.setObject(img, forKey: key)
            }
        }
    }
    
    /// 将 UIImage 写入缓存（例如从网络已解码的图片）
    func save(image: UIImage, for url: URL) {
        guard let data = image.jpegData(compressionQuality: 0.85) ?? image.pngData() else { return }
        save(data: data, for: url)
    }
}
