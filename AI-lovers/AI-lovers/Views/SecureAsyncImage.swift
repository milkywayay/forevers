import SwiftUI

/// 使用自定义 URLSession 的异步图片，支持缓存；兼容 LazyVGrid 单元格复用。
struct SecureAsyncImage<Content: View, Placeholder: View>: View {
    let url: URL?
    let onUIImage: ((UIImage) -> Void)?
    @ViewBuilder let content: (Image) -> Content
    @ViewBuilder let placeholder: () -> Placeholder

    @State private var image: UIImage?
    @State private var isLoading = false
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
            } else {
                placeholder()
            }
        }
        .onAppear {
            loadImageIfNeeded()
        }
        .onChange(of: url) { newURL in
            if currentURL != newURL {
                currentTask?.cancel()
                currentTask = nil
                image = nil
                loadImageIfNeeded(force: true)
            }
        }
        .onDisappear {
            // LazyVGrid 会频繁触发出屏；取消请求后必须清掉 currentURL，
            // 否则再次进入时会误以为已加载而永久灰块。
            currentTask?.cancel()
            currentTask = nil
            if image == nil {
                currentURL = nil
                isLoading = false
            }
        }
    }

    private func loadImageIfNeeded(force: Bool = false) {
        guard let url = url else {
            image = nil
            isLoading = false
            currentURL = nil
            return
        }

        if !force, image != nil, currentURL == url {
            return
        }
        if !force, isLoading, currentURL == url, currentTask != nil {
            return
        }

        loadImage(url: url)
    }

    private func loadImage(url: URL) {
        currentURL = url
        isLoading = true
        error = nil

        if let cached = ImageCacheService.shared.image(for: url) {
            image = cached
            isLoading = false
            onUIImage?(cached)
            return
        }

        let task = APIService.shared.session.dataTask(with: url) { data, response, error in
            DispatchQueue.main.async {
                // 单元格已切到别的 URL，丢弃过期回调
                guard self.currentURL == url else { return }
                self.currentTask = nil
                self.isLoading = false

                if let error = error {
                    let ns = error as NSError
                    if ns.code == NSURLErrorCancelled { return }
                    self.error = error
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
