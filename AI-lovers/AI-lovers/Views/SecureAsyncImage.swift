import SwiftUI

/// 使用自定义URLSession的AsyncImage，支持SSL证书验证
struct SecureAsyncImage<Content: View, Placeholder: View>: View {
    let url: URL?
    let onUIImage: ((UIImage) -> Void)?
    @ViewBuilder let content: (Image) -> Content
    @ViewBuilder let placeholder: () -> Placeholder
    
    @State private var image: UIImage?
    @State private var isLoading = true
    @State private var error: Error?
    @State private var currentURL: URL?
    @State private var currentTask: URLSessionDataTask?

    init(
        url: URL?,
        onUIImage: ((UIImage) -> Void)? = nil,
        @ViewBuilder content: @escaping (Image) -> Content,
        @ViewBuilder placeholder: @escaping () -> Placeholder
    ) {
        self.url = url
        self.onUIImage = onUIImage
        self.content = content
        self.placeholder = placeholder
    }
    
    var body: some View {
        Group {
            if let image = image {
                content(Image(uiImage: image))
            } else if isLoading {
                placeholder()
            } else {
                placeholder()
            }
        }
        .onAppear {
            if currentURL != url {
                loadImage()
            }
        }
        .onChange(of: url) { newURL in
            if currentURL != newURL {
                currentTask?.cancel()
                loadImage()
            }
        }
        .onDisappear {
            currentTask?.cancel()
        }
    }
    
    private func loadImage() {
        guard let url = url else {
            isLoading = false
            currentURL = nil
            return
        }
        
        if currentURL == url && image != nil {
            return
        }
        
        currentURL = url
        isLoading = true
        error = nil
        
        // 先读本地缓存，有则直接展示
        if let cached = ImageCacheService.shared.image(for: url) {
            DispatchQueue.main.async {
                self.image = cached
                self.isLoading = false
                self.onUIImage?(cached)
            }
            // 后台再拉网络更新缓存（可选：减少重复请求可加短期内存 Set 记录正在请求的 URL）
            fetchAndCache(from: url)
            return
        }
        
        fetchAndCache(from: url)
    }
    
    private func fetchAndCache(from url: URL) {
        let task = APIService.shared.session.dataTask(with: url) { data, response, error in
            DispatchQueue.main.async {
                self.isLoading = false
                self.currentTask = nil
                
                if let error = error {
                    if (error as NSError).code != NSURLErrorCancelled {
                        self.error = error
                    }
                    return
                }
                
                guard let data = data, let uiImage = UIImage(data: data) else { return }
                ImageCacheService.shared.save(data: data, for: url)
                self.image = uiImage
                self.onUIImage?(uiImage)
            }
        }
        currentTask = task
        task.resume()
    }
}

