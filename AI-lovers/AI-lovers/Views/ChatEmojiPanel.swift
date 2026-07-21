import SwiftUI
import PhotosUI

struct ChatEmojiPanel: View {
    @EnvironmentObject var languageSettings: AppLanguageSettings
    var themeColor: Color
    var onInsertEmoji: (String) -> Void
    var onSendSticker: (Sticker) -> Void
    var onManagePacks: () -> Void

    @State private var packs: [StickerPack] = []
    @State private var customStickers: [Sticker] = []
    /// 0 = 系统 emoji，1 = 自定义表情，2+ = 表情包
    @State private var selectedTab = 1
    @State private var isLoading = false
    @State private var showAddCustom = false
    @State private var pendingCustomImages: [UIImage] = []
    @State private var pendingGifData: [Data] = []
    @State private var showCropFlow = false
    @State private var isUploadingCustom = false
    @State private var stickerToDelete: Sticker?
    @State private var showDeleteConfirm = false
    @State private var toastMessage: String?

    private let emojiColumns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 8)
    private let stickerColumns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)
    private static let customCacheKey = "cached_custom_stickers_v1"

    var body: some View {
        VStack(spacing: 0) {
            if let toastMessage {
                Text(toastMessage)
                    .font(.caption)
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity)
                    .background(Color.black.opacity(0.7))
            }
            content
                .frame(height: 220)
            tabBar
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
        }
        .background(AppTheme.cardBackground)
        .task { await reloadAll() }
        .sheet(isPresented: $showAddCustom, onDismiss: {
            if !pendingCustomImages.isEmpty || !pendingGifData.isEmpty {
                if !pendingCustomImages.isEmpty {
                    showCropFlow = true
                } else {
                    Task { await uploadCustom(images: [], gifs: pendingGifData) }
                }
            }
        }) {
            ImagePicker(
                selectedImages: $pendingCustomImages,
                selectedGifData: $pendingGifData,
                maxSelection: 24
            )
        }
        .fullScreenCover(isPresented: $showCropFlow) {
            StickerMakeFlow(
                images: $pendingCustomImages,
                gifDataList: $pendingGifData,
                onFinished: {
                    showCropFlow = false
                    let imgs = pendingCustomImages
                    let gifs = pendingGifData
                    pendingCustomImages = []
                    pendingGifData = []
                    Task { await uploadCustom(images: imgs, gifs: gifs) }
                }
            )
            .environmentObject(languageSettings)
        }
        .confirmationDialog(
            L10n.raw("删除该表情？", "Delete this sticker?", lang: languageSettings.current),
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button(L10n.raw("删除", "Delete", lang: languageSettings.current), role: .destructive) {
                if let stickerToDelete {
                    Task { await deleteCustom(stickerToDelete) }
                }
            }
            Button(L10n.raw("取消", "Cancel", lang: languageSettings.current), role: .cancel) {}
        }
    }

    @ViewBuilder
    private var content: some View {
        switch selectedTab {
        case 0:
            emojiContent
        case 1:
            customContent
        default:
            packContent(index: selectedTab - 2)
        }
    }

    private var emojiContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if !RecentEmojiStore.recent.isEmpty {
                    Text(L10n.raw("最近使用", "Recently used", lang: languageSettings.current))
                        .font(.caption)
                        .foregroundColor(AppTheme.secondaryText)
                        .padding(.horizontal, 12)
                    LazyVGrid(columns: emojiColumns, spacing: 6) {
                        ForEach(RecentEmojiStore.recent, id: \.self) { e in
                            emojiButton(e)
                        }
                    }
                    .padding(.horizontal, 10)
                }
                Text(L10n.raw("表情", "Emoji", lang: languageSettings.current))
                    .font(.caption)
                    .foregroundColor(AppTheme.secondaryText)
                    .padding(.horizontal, 12)
                LazyVGrid(columns: emojiColumns, spacing: 6) {
                    ForEach(SystemEmojiCatalog.all, id: \.self) { e in
                        emojiButton(e)
                    }
                }
                .padding(.horizontal, 10)
            }
            .padding(.vertical, 8)
        }
    }

    private var customContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.raw("自定义表情", "Custom Stickers", lang: languageSettings.current))
                    .font(.caption)
                    .foregroundColor(AppTheme.secondaryText)
                    .padding(.horizontal, 12)
                    .padding(.top, 8)

                LazyVGrid(columns: stickerColumns, spacing: 10) {
                    Button {
                        pendingCustomImages = []
                        pendingGifData = []
                        showAddCustom = true
                    } label: {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(
                                    style: StrokeStyle(lineWidth: 1.2, dash: [5, 4])
                                )
                                .foregroundColor(AppTheme.tertiaryText.opacity(0.7))
                            if isUploadingCustom {
                                ProgressView()
                            } else {
                                Image(systemName: "plus")
                                    .font(.system(size: 28, weight: .light))
                                    .foregroundColor(AppTheme.secondaryText)
                            }
                        }
                        .frame(height: 72)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(isUploadingCustom)

                    ForEach(customStickers) { sticker in
                        Button {
                            onSendSticker(sticker)
                        } label: {
                            stickerThumb(sticker)
                                .frame(height: 72)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                stickerToDelete = sticker
                                showDeleteConfirm = true
                            } label: {
                                Label(
                                    L10n.raw("删除", "Delete", lang: languageSettings.current),
                                    systemImage: "trash"
                                )
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
            }
        }
    }

    @ViewBuilder
    private func packContent(index: Int) -> some View {
        if packs.indices.contains(index) {
            let stickers = packs[index].stickers ?? []
            if stickers.isEmpty {
                Text(L10n.raw("暂无表情，去制作一个吧", "No stickers yet", lang: languageSettings.current))
                    .foregroundColor(AppTheme.secondaryText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: stickerColumns, spacing: 10) {
                        ForEach(stickers) { sticker in
                            Button {
                                onSendSticker(sticker)
                            } label: {
                                stickerThumb(sticker)
                                    .frame(height: 64)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button {
                                    Task { await addToCustom(urls: [sticker.image_url]) }
                                } label: {
                                    Label(
                                        L10n.raw("添加到我的表情", "Add to My Stickers", lang: languageSettings.current),
                                        systemImage: "heart"
                                    )
                                }
                            }
                        }
                    }
                    .padding(12)
                }
            }
        }
    }

    @ViewBuilder
    private func stickerThumb(_ sticker: Sticker) -> some View {
        let urlStr = sticker.thumb_url ?? sticker.image_url
        if Moment.isGifURL(urlStr) {
            RemoteAnimatedGIFView(url: urlStr)
        } else if let url = URL(string: urlStr) {
            SecureAsyncImage(url: url) { image in
                image.resizable().scaledToFit()
            } placeholder: {
                RoundedRectangle(cornerRadius: 8).fill(Color.gray.opacity(0.12))
            }
        } else {
            RoundedRectangle(cornerRadius: 8).fill(Color.gray.opacity(0.12))
        }
    }

    private var tabBar: some View {
        HStack(spacing: 6) {
            tabIcon(index: 0, systemName: "face.smiling")
            tabIcon(index: 1, systemName: "heart.fill")
            ForEach(Array(packs.enumerated()), id: \.element.id) { idx, pack in
                tabChip(index: idx + 2, title: String(pack.name.prefix(1)))
            }
            Spacer(minLength: 4)
            Button(action: onManagePacks) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 22))
                    .foregroundColor(themeColor)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.raw("制作表情包", "Create sticker pack", lang: languageSettings.current))
        }
    }

    private func tabIcon(index: Int, systemName: String) -> some View {
        Button {
            selectedTab = index
        } label: {
            Image(systemName: systemName)
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(selectedTab == index ? themeColor : AppTheme.secondaryText)
                .frame(width: 36, height: 32)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(selectedTab == index ? themeColor.opacity(0.12) : Color.clear)
                )
        }
        .buttonStyle(.plain)
    }

    private func tabChip(index: Int, title: String) -> some View {
        Button {
            selectedTab = index
        } label: {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(selectedTab == index ? themeColor : AppTheme.secondaryText)
                .frame(width: 32, height: 32)
                .background(
                    Circle()
                        .fill(selectedTab == index ? themeColor.opacity(0.12) : Color.gray.opacity(0.1))
                )
        }
        .buttonStyle(.plain)
    }

    private func emojiButton(_ e: String) -> some View {
        Button {
            RecentEmojiStore.record(e)
            onInsertEmoji(e)
        } label: {
            Text(e).font(.system(size: 26))
        }
        .buttonStyle(.plain)
    }

    private func reloadAll() async {
        if customStickers.isEmpty, let cached = loadCachedCustom() {
            customStickers = cached
        }
        isLoading = true
        defer { isLoading = false }

        do {
            packs = try await APIService.shared.getStickerPacksAsync().packs
        } catch {
            // 保留已有 packs，避免整页清空
        }

        do {
            let customResp = try await APIService.shared.getCustomStickersAsync()
            customStickers = customResp.stickers
            saveCachedCustom(customResp.stickers)
        } catch {
            // 失败时保留本地/缓存，不要清空
            if customStickers.isEmpty, let cached = loadCachedCustom() {
                customStickers = cached
            }
        }
    }

    private func uploadCustom(images: [UIImage], gifs: [Data]) async {
        guard !images.isEmpty || !gifs.isEmpty else { return }
        isUploadingCustom = true
        defer { isUploadingCustom = false }
        do {
            var urls: [String] = []
            for img in images {
                guard let data = img.jpegData(compressionQuality: 0.85) else { continue }
                let up = try await APIService.shared.uploadImageAsync(imageData: data)
                urls.append(up.url)
            }
            for (i, gif) in gifs.enumerated() {
                let up = try await APIService.shared.uploadImageAsync(
                    imageData: gif,
                    mimeType: "image/gif",
                    filename: "sticker_\(i).gif"
                )
                urls.append(up.url)
            }
            guard !urls.isEmpty else { return }
            try await addToCustom(urls: urls)
        } catch {
            toastMessage = L10n.err("添加失败：", "Add failed: ", error: error)
            await reloadAll()
        }
    }

    private func addToCustom(urls: [String]) async {
        do {
            let resp = try await APIService.shared.addCustomStickersAsync(imageUrls: urls)
            customStickers = resp.stickers + customStickers.filter { old in
                !resp.stickers.contains(where: { $0.id == old.id })
            }
            saveCachedCustom(customStickers)
            selectedTab = 1
            toastMessage = L10n.raw("已添加到我的表情", "Added to My Stickers", lang: languageSettings.current)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { toastMessage = nil }
        } catch {
            toastMessage = L10n.err("添加失败：", "Add failed: ", error: error)
        }
    }

    private func deleteCustom(_ sticker: Sticker) async {
        do {
            _ = try await APIService.shared.deleteStickerAsync(stickerId: sticker.id)
            customStickers.removeAll { $0.id == sticker.id }
            saveCachedCustom(customStickers)
        } catch {
            await reloadAll()
        }
        stickerToDelete = nil
    }

    private func saveCachedCustom(_ stickers: [Sticker]) {
        if let data = try? JSONEncoder().encode(stickers) {
            UserDefaults.standard.set(data, forKey: Self.customCacheKey)
        }
    }

    private func loadCachedCustom() -> [Sticker]? {
        guard let data = UserDefaults.standard.data(forKey: Self.customCacheKey) else { return nil }
        return try? JSONDecoder().decode([Sticker].self, from: data)
    }
}

struct CreateStickerPackView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var languageSettings: AppLanguageSettings
    var themeColor: Color
    var onDone: () -> Void

    @State private var name = ""
    @State private var selectedImages: [UIImage] = []
    @State private var selectedGifData: [Data] = []
    @State private var showPicker = false
    @State private var showCropFlow = false
    @State private var isUploading = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section(L10n.raw("名称", "Name", lang: languageSettings.current)) {
                    TextField(L10n.raw("表情包名称", "Pack name", lang: languageSettings.current), text: $name)
                }
                Section(L10n.raw("表情图片", "Stickers", lang: languageSettings.current)) {
                    Button {
                        showPicker = true
                    } label: {
                        Label(
                            L10n.raw("从相册选择（支持 GIF）", "Choose from Photos (GIF OK)", lang: languageSettings.current),
                            systemImage: "photo.on.rectangle"
                        )
                    }
                    if !selectedImages.isEmpty || !selectedGifData.isEmpty {
                        Text(L10n.raw(
                            "已选 \(selectedImages.count) 张图、\(selectedGifData.count) 个 GIF",
                            "\(selectedImages.count) images, \(selectedGifData.count) GIFs",
                            lang: languageSettings.current
                        ))
                        .font(.caption)
                        .foregroundColor(.secondary)
                    }
                }
                if let errorMessage {
                    Text(errorMessage).foregroundColor(.red)
                }
            }
            .navigationTitle(L10n.raw("制作表情包", "Create Stickers", lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.raw("取消", "Cancel", lang: languageSettings.current)) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isUploading {
                        ProgressView()
                    } else {
                        Button(L10n.raw("完成", "Done", lang: languageSettings.current)) {
                            if !selectedImages.isEmpty {
                                showCropFlow = true
                            } else {
                                Task { await create(images: [], gifs: selectedGifData) }
                            }
                        }
                        .disabled(
                            name.trimmingCharacters(in: .whitespaces).isEmpty
                                || (selectedImages.isEmpty && selectedGifData.isEmpty)
                        )
                    }
                }
            }
            .sheet(isPresented: $showPicker) {
                ImagePicker(
                    selectedImages: $selectedImages,
                    selectedGifData: $selectedGifData,
                    maxSelection: 24
                )
            }
            .fullScreenCover(isPresented: $showCropFlow) {
                StickerMakeFlow(
                    images: $selectedImages,
                    gifDataList: $selectedGifData,
                    onFinished: {
                        showCropFlow = false
                        let imgs = selectedImages
                        let gifs = selectedGifData
                        Task { await create(images: imgs, gifs: gifs) }
                    }
                )
                .environmentObject(languageSettings)
            }
        }
    }

    private func create(images: [UIImage], gifs: [Data]) async {
        isUploading = true
        errorMessage = nil
        defer { isUploading = false }
        do {
            let packResp = try await APIService.shared.createStickerPackAsync(name: name.trimmingCharacters(in: .whitespaces))
            var urls: [String] = []
            for img in images {
                guard let data = img.jpegData(compressionQuality: 0.85) else { continue }
                let up = try await APIService.shared.uploadImageAsync(imageData: data)
                urls.append(up.url)
            }
            for (i, gif) in gifs.enumerated() {
                let up = try await APIService.shared.uploadImageAsync(
                    imageData: gif,
                    mimeType: "image/gif",
                    filename: "pack_\(i).gif"
                )
                urls.append(up.url)
            }
            if !urls.isEmpty {
                _ = try await APIService.shared.addStickersToPackAsync(packId: packResp.pack.id, imageUrls: urls)
            }
            onDone()
            dismiss()
        } catch {
            errorMessage = L10n.err("创建失败：", "Create failed: ", error: error)
        }
    }
}
