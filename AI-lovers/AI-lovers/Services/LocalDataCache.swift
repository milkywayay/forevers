import Foundation

/// 通用本地数据缓存：先读本地展示，再由业务层请求接口，有更新则写回并刷新
final class LocalDataCache {
    static let shared = LocalDataCache()
    
    private let fileManager = FileManager.default
    private let queue = DispatchQueue(label: "com.ai-lovers.localdatacache", attributes: .concurrent)
    
    private var cacheDirectory: URL {
        let dir = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first!
            .appendingPathComponent("LocalDataCache", isDirectory: true)
        if !fileManager.fileExists(atPath: dir.path) {
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }
    
    private func fileURL(forKey key: String) -> URL {
        let safe = key.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? key
        return cacheDirectory.appendingPathComponent("\(safe).json", isDirectory: false)
    }
    
    func load<T: Decodable>(_ type: T.Type, forKey key: String) -> T? {
        queue.sync {
            let path = fileURL(forKey: key).path
            guard fileManager.fileExists(atPath: path),
                  let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else { return nil }
            return try? JSONDecoder().decode(T.self, from: data)
        }
    }
    
    func loadData(forKey key: String) -> Data? {
        queue.sync {
            let path = fileURL(forKey: key).path
            guard fileManager.fileExists(atPath: path) else { return nil }
            return try? Data(contentsOf: URL(fileURLWithPath: path))
        }
    }
    
    func save<T: Encodable>(_ value: T, forKey key: String) {
        queue.async(flags: .barrier) { [weak self] in
            guard let self = self,
                  let data = try? JSONEncoder().encode(value) else { return }
            try? data.write(to: self.fileURL(forKey: key))
        }
    }
    
    func save(data: Data, forKey key: String) {
        queue.async(flags: .barrier) { [weak self] in
            guard let self = self else { return }
            try? data.write(to: self.fileURL(forKey: key))
        }
    }
    
    func remove(forKey key: String) {
        queue.async(flags: .barrier) { [weak self] in
            let path = self?.fileURL(forKey: key).path ?? ""
            if self?.fileManager.fileExists(atPath: path) == true {
                try? self?.fileManager.removeItem(atPath: path)
            }
        }
    }
}
