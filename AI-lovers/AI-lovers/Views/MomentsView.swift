import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct MomentsView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @EnvironmentObject var friendsViewModel: FriendsViewModel
    @StateObject private var viewModel = MomentsViewModel()
    @State private var showPostSheet = false
    @State private var isRefreshing = false
    @State private var showingLoadMore = false
    @State private var targetMomentId: Int? = nil

    private var themeColor: Color {
        Color(hex: authViewModel.currentUser?.theme_color ?? "#07C160")
    }
    
    var body: some View {
        NavigationView {
            ZStack(alignment: .center) {
                if viewModel.isLoading && viewModel.moments.isEmpty {
                    ProgressView(L10n.t(.loading, lang: languageSettings.current))
                        .progressViewStyle(CircularProgressViewStyle())
                } else if viewModel.moments.isEmpty {
                    VStack(spacing: AppTheme.spacingXL) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 56))
                            .foregroundColor(AppTheme.tertiaryText)
                        Text(L10n.t(.momentsEmpty, lang: languageSettings.current))
                            .font(AppTheme.Typography.title3)
                            .foregroundColor(AppTheme.secondaryText)
                        Button(action: { showPostSheet = true }) {
                            Text(L10n.t(.postFirstMoment, lang: languageSettings.current))
                                .font(AppTheme.Typography.headline)
                                .foregroundColor(.white)
                                .padding(.horizontal, 28)
                                .padding(.vertical, 14)
                                .background(
                                    RoundedRectangle(cornerRadius: AppTheme.cornerRadiusL, style: .continuous)
                                        .fill(themeColor)
                                )
                                .shadow(color: themeColor.opacity(0.3), radius: 8, x: 0, y: 4)
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    ScrollViewReader { proxy in
                    ScrollView {
                        RefreshControl(isRefreshing: $isRefreshing, coordinateSpace: .named("RefreshControl")) {
                            Task {
                                await refreshMoments()
                            }
                        }
                        
                        LazyVStack(spacing: 20) {
                            ForEach(viewModel.moments) { moment in
                                MomentCard(moment: moment, viewModel: viewModel)
                                    .id(moment.id)
                                    .onAppear {
                                        // 当显示最后一个项目时，加载更多
                                        if moment.id == viewModel.moments.last?.id && !viewModel.isLoadingMore && viewModel.hasMorePages {
                                            Task {
                                                await viewModel.loadMoreMoments()
                                            }
                                        }
                                    }
                            }
                            
                            if viewModel.isLoadingMore {
                                ProgressView(L10n.t(.loadMore, lang: languageSettings.current))
                                    .padding()
                            }
                            
                            if !viewModel.hasMorePages && !viewModel.moments.isEmpty {
                                Text(L10n.t(.noMore, lang: languageSettings.current))
                                    .font(.caption)
                                    .foregroundColor(.gray)
                                    .padding()
                            }
                        }
                        .padding()
                    }
                    .coordinateSpace(name: "RefreshControl")
                    .onChange(of: targetMomentId) { momentId in
                        guard let momentId else { return }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                            withAnimation {
                                proxy.scrollTo(momentId, anchor: .top)
                            }
                            targetMomentId = nil
                        }
                    }
                    }
                }
                
                if let error = viewModel.errorMessage {
                    VStack {
                        Spacer()
                        Text(error)
                            .font(.caption)
                            .foregroundColor(.white)
                            .padding()
                            .background(Color.red.opacity(0.8))
                            .cornerRadius(10)
                            .padding()
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { showPostSheet = true }) {
                        Image(systemName: "camera.fill")
                    }
                }
            }
            .sheet(isPresented: $showPostSheet) {
                PostMomentView(viewModel: viewModel)
                    .environmentObject(friendsViewModel)
            }
            .onAppear {
                if viewModel.moments.isEmpty {
                    Task {
                        await viewModel.loadMoments()
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpenMoment"))) { notification in
                if let momentId = notification.userInfo?["momentId"] as? Int {
                    targetMomentId = momentId
                    Task {
                        if !viewModel.moments.contains(where: { $0.id == momentId }) {
                            await viewModel.loadMoments()
                        }
                    }
                }
            }
            .navigationTitle(L10n.t(.titleMoments, lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
        }
    }
    
    private func refreshMoments() async {
        isRefreshing = true
        await viewModel.loadMoments()
        isRefreshing = false
    }
}

struct RefreshControl: View {
    @Binding var isRefreshing: Bool
    let coordinateSpace: CoordinateSpace
    var onRefresh: () -> Void
    
    @State private var progress: CGFloat = 0
    @State private var offset: CGFloat = 0
    
    var body: some View {
        GeometryReader { geometry in
            if geometry.frame(in: coordinateSpace).minY > 0 {
                let pullProgress = min(geometry.frame(in: coordinateSpace).minY / 120, 1.0)
                
                ZStack(alignment: .center) {
                    if isRefreshing {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle())
                    } else {
                        Image(systemName: "arrow.down")
                            .font(.system(size: 16, weight: .bold))
                            .rotationEffect(.degrees(pullProgress * 180))
                            .opacity(pullProgress)
                    }
                }
                .frame(width: geometry.size.width, height: max(geometry.frame(in: coordinateSpace).minY, 0))
                .offset(y: -max(geometry.frame(in: coordinateSpace).minY, 0) / 2)
                .onChange(of: geometry.frame(in: coordinateSpace).minY) { newValue in
                    offset = newValue
                    
                    if newValue > 120 && !isRefreshing {
                        progress = 1.0
                    } else if !isRefreshing {
                        progress = newValue / 120
                    }
                    
                    if newValue <= 0 && isRefreshing {
                        onRefresh()
                    }
                }
            }
        }
        .frame(height: 0)
    }
}

struct MomentCard: View {
    let moment: Moment
    @ObservedObject var viewModel: MomentsViewModel
    @State private var showComments = false
    @State private var showLikes = false
    @State private var showDeleteConfirm = false
    @State private var showReportSheet = false
    @State private var showImageViewer = false
    @State private var selectedImageIndex = 0
    @State private var showUserProfile = false
    @Environment(\.colorScheme) var colorScheme
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @EnvironmentObject var authViewModel: AuthViewModel

    private let mediaCornerRadius: CGFloat = 10

    private var effectiveCurrentUserId: Int? {
        authViewModel.currentUser?.id ?? CurrentUserManager.shared.currentUserId
    }

    private var isOwnMoment: Bool {
        guard let uid = effectiveCurrentUserId else { return false }
        return moment.user_id == uid
    }
    
    // 获取头像URL，如果是自己发布的且moment.avatar_url为空，使用currentUser的avatar
    private var avatarUrl: String? {
        if isOwnMoment {
            // 如果是自己发布的，优先使用moment.avatar_url，如果为空则使用currentUser的avatar
            return moment.avatar_url?.isEmpty == false ? moment.avatar_url : authViewModel.currentUser?.avatar_url
        }
        return moment.avatar_url
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 用户信息
            HStack {
                Button(action: {
                    showUserProfile = true
                }) {
                    SecureAsyncImage(url: URL(string: avatarUrl ?? "")) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } placeholder: {
                        Image(systemName: "person.circle.fill")
                            .foregroundColor(.gray)
                    }
                    .frame(width: 40, height: 40)
                    .clipShape(Circle())
                }
                .buttonStyle(.plain)
                
                Button(action: {
                    showUserProfile = true
                }) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(moment.nickname ?? L10n.userFallback)
                            .font(.headline)
                            .foregroundColor(.primary)
                        if let timestamp = moment.timestamp {
                            Text(timestamp, style: .relative)
                                .font(.caption)
                                .foregroundColor(.gray)
                        }
                    }
                }
                .buttonStyle(.plain)
                
                Spacer()
                
                if isOwnMoment {
                    Button(action: { showDeleteConfirm = true }) {
                        Image(systemName: "trash")
                            .font(.system(size: 14))
                            .foregroundColor(.red.opacity(0.85))
                            .padding(8)
                    }
                    .accessibilityLabel(L10n.raw("删除动态", "Delete moment", lang: languageSettings.current))
                }
            }
            
            // 内容
            if let content = moment.content, !content.isEmpty {
                Text(content)
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
            }
            
            // 图片
            if let images = moment.images, !images.isEmpty {
                if images.count == 1 {
                    if let url = URL(string: images[0]) {
                        AdaptiveRemoteImage(
                            url: url,
                            maxSize: CGSize(width: 320, height: 360),
                            minSize: CGSize(width: 140, height: 140),
                            cornerRadius: mediaCornerRadius,
                            backgroundOpacity: 0.03,
                            onTap: {
                                selectedImageIndex = 0
                                showImageViewer = true
                            }
                        )
                    }
                } else {
                    let columns = images.count == 4 ? [GridItem(.flexible()), GridItem(.flexible())] : 
                                 Array(repeating: GridItem(.flexible(), spacing: 4), count: min(3, images.count))
                    
                    LazyVGrid(columns: columns, spacing: 4) {
                        ForEach(images.indices, id: \.self) { index in
                            SecureAsyncImage(url: URL(string: images[index])) { image in
                                image
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .onTapGesture {
                                        selectedImageIndex = index
                                        showImageViewer = true
                                    }
                            } placeholder: {
                                ZStack {
                                    Rectangle()
                                        .fill(Color.gray.opacity(0.2))
                                    Image(systemName: "photo")
                                        .font(.system(size: 14))
                                        .foregroundColor(.gray)
                                }
                            }
                            .frame(height: 100)
                            .clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }
                }
            }
            
            // 视频
            if let videoUrl = moment.video_url {
                VideoPlayerComponent(url: videoUrl, thumbnail: moment.video_thumbnail, enableTapToTogglePlay: true, autoplayMutedInFeed: true)
            }
            
            // 位置
            if let location = moment.location, !location.isEmpty {
                HStack {
                    Image(systemName: "location.fill")
                        .foregroundColor(.gray)
                    Text(location)
                        .font(.caption)
                        .foregroundColor(.gray)
                }
                .padding(.top, 4)
            }
            
            // 点赞和评论信息
            if (moment.like_count ?? 0) > 0 || (moment.comment_count ?? 0) > 0 {
                VStack(alignment: .leading, spacing: 4) {
                    Divider()
                    
                    if (moment.like_count ?? 0) > 0 {
                        Button(action: { showLikes = true }) {
                            HStack(spacing: 4) {
                                Image(systemName: "heart.fill")
                                    .foregroundColor(.red)
                                    .font(.system(size: 12))
                                
                                Text(
                                    L10n.effectiveLanguage(from: languageSettings.current) == .en
                                        ? "\(moment.like_count ?? 0) likes"
                                        : "\(moment.like_count ?? 0) 人点赞"
                                )
                                    .font(.caption)
                                    .foregroundColor(.gray)
                            }
                        }
                    }
                }
            }
            
            // 操作栏
            HStack(spacing: 16) {
                Button(action: {
                    Task {
                        await viewModel.toggleLike(momentId: moment.id)
                    }
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: moment.is_liked == true ? "heart.fill" : "heart")
                            .foregroundColor(moment.is_liked == true ? .red : .gray)
                        Text("\(moment.like_count ?? 0)")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }
                }
                
                Button(action: { showComments = true }) {
                    HStack(spacing: 4) {
                        Image(systemName: "bubble.right")
                            .foregroundColor(.gray)
                        Text("\(moment.comment_count ?? 0)")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }
                }
                
                // 分享按钮
                Button(action: {
                    // 分享功能
                    let content = moment.content ?? L10n.raw("分享了一条动态", "Shared a moment", lang: languageSettings.current)
                    let activityVC = UIActivityViewController(activityItems: [content], applicationActivities: nil)
                    if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                       let root = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController
                        ?? scene.windows.first?.rootViewController {
                        root.present(activityVC, animated: true, completion: nil)
                    }
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "square.and.arrow.up")
                            .foregroundColor(.gray)
                        Text(L10n.raw("分享", "Share", lang: languageSettings.current))
                            .font(.caption)
                            .foregroundColor(.gray)
                    }
                }
                
                Spacer()
            }
            .padding(.top, 8)
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(20)
        .shadow(color: Color.black.opacity(0.03), radius: 10, x: 0, y: 4)
        .contextMenu {
            if isOwnMoment {
                Button(role: .destructive) {
                    showDeleteConfirm = true
                } label: {
                    Label(L10n.raw("删除动态", "Delete moment", lang: languageSettings.current), systemImage: "trash")
                }
            } else {
                Button {
                    showReportSheet = true
                } label: {
                    Label(L10n.raw("举报", "Report", lang: languageSettings.current), systemImage: "exclamationmark.bubble")
                }
            }
        }
        .sheet(isPresented: $showReportSheet) {
            ReportSheet(targetType: "moment", targetId: moment.id)
                .environmentObject(languageSettings)
        }
        .alert(L10n.raw("删除这条动态？", "Delete this moment?", lang: languageSettings.current), isPresented: $showDeleteConfirm) {
            Button(L10n.raw("删除", "Delete", lang: languageSettings.current), role: .destructive) {
                Task {
                    await viewModel.deleteMoment(momentId: moment.id)
                }
            }
            Button(L10n.raw("取消", "Cancel", lang: languageSettings.current), role: .cancel) {}
        } message: {
            Text(L10n.raw("删除后无法恢复", "This cannot be undone.", lang: languageSettings.current))
        }
        .sheet(isPresented: $showComments) {
            MomentCommentsView(momentId: moment.id, viewModel: viewModel)
        }
        .sheet(isPresented: $showLikes) {
            MomentLikesView(momentId: moment.id, viewModel: viewModel)
        }
        .fullScreenCover(isPresented: $showImageViewer) {
            if let images = moment.images, !images.isEmpty {
                ImageViewer(
                    images: images,
                    initialIndex: selectedImageIndex,
                    isPresented: $showImageViewer
                )
            }
        }
        .sheet(isPresented: $showUserProfile) {
            OtherUserProfileSheet(userId: moment.user_id)
                .environmentObject(authViewModel)
                .environmentObject(languageSettings)
        }
    }
}

struct ImageViewer: View {
    let images: [String]
    let initialIndex: Int
    @Binding var isPresented: Bool
    @State private var currentIndex: Int
    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var offset = CGSize.zero
    @State private var lastOffset = CGSize.zero
    
    init(images: [String], initialIndex: Int, isPresented: Binding<Bool>) {
        self.images = images
        self.initialIndex = initialIndex
        self._isPresented = isPresented
        self._currentIndex = State(initialValue: initialIndex)
    }
    
    var body: some View {
        ZStack {
            Color.black.edgesIgnoringSafeArea(.all)
            
            TabView(selection: $currentIndex) {
                ForEach(images.indices, id: \.self) { index in
                    ZStack {
                        SecureAsyncImage(url: URL(string: images[index])) { image in
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .scaleEffect(index == currentIndex ? scale : 1)
                                .offset(index == currentIndex ? offset : .zero)
                                .gesture(
                                    MagnificationGesture()
                                        .onChanged { value in
                                            let delta = value / lastScale
                                            lastScale = value
                                            scale = min(max(scale * delta, 1), 5)
                                        }
                                        .onEnded { _ in
                                            lastScale = 1.0
                                            if scale < 1.1 {
                                                withAnimation {
                                                    scale = 1.0
                                                    offset = .zero
                                                }
                                            }
                                        }
                                )
                                .gesture(
                                    DragGesture()
                                        .onChanged { value in
                                            if scale > 1 {
                                                offset = CGSize(
                                                    width: lastOffset.width + value.translation.width,
                                                    height: lastOffset.height + value.translation.height
                                                )
                                            }
                                        }
                                        .onEnded { _ in
                                            lastOffset = offset
                                            if scale <= 1 {
                                                withAnimation {
                                                    offset = .zero
                                                }
                                            }
                                        }
                                )
                                .onTapGesture(count: 2) {
                                    withAnimation {
                                        if scale > 1 {
                                            scale = 1.0
                                            offset = .zero
                                            lastOffset = .zero
                                        } else {
                                            scale = 3.0
                                        }
                                    }
                                }
                        } placeholder: {
                            ProgressView()
                        }
                    }
                    .tag(index)
                }
            }
            .tabViewStyle(PageTabViewStyle())
            .indexViewStyle(PageIndexViewStyle(backgroundDisplayMode: .always))
            
            VStack {
                HStack {
                    Spacer()
                    Button(action: {
                        isPresented = false
                    }) {
                        Image(systemName: "xmark")
                            .font(.title)
                            .foregroundColor(.white)
                            .padding()
                            .background(Circle().fill(Color.black.opacity(0.5)))
                    }
                    .padding()
                }
                Spacer()
                
                Text("\(currentIndex + 1)/\(images.count)")
                    .foregroundColor(.white)
                    .padding(8)
                    .background(Capsule().fill(Color.black.opacity(0.5)))
                    .padding(.bottom)
            }
        }
        .onTapGesture {
            isPresented = false
        }
        .onChange(of: currentIndex) { _ in
            scale = 1.0
            offset = .zero
            lastOffset = .zero
        }
    }
}

struct PostMomentView: View {
    @ObservedObject var viewModel: MomentsViewModel
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @EnvironmentObject var friendsViewModel: FriendsViewModel
    @StateObject private var locationManager = LocationManager()
    @State private var content = ""
    @State private var selectedImages: [UIImage] = []
    @State private var selectedGifData: [Data] = []
    @State private var showImagePicker = false
    @State private var selectedVideo: URL? = nil
    @State private var showVideoPicker = false
    @State private var showCameraPhoto = false
    @State private var showCameraVideo = false
    @State private var location = ""
    @State private var useAutoLocation = true
    @State private var visibility: MomentVisibility = .friends
    @State private var exceptedUserIds: Set<Int> = []
    @State private var showPrivacyPicker = false
    @State private var showPostError = false

    private var canPost: Bool {
        let hasText = !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasMedia = !selectedImages.isEmpty || !selectedGifData.isEmpty || selectedVideo != nil
        if visibility == .friendsExcept && exceptedUserIds.isEmpty { return false }
        return hasText || hasMedia
    }

    private var postDisabledHint: String? {
        if visibility == .friendsExcept && exceptedUserIds.isEmpty {
            return L10n.raw("「不给谁看」需至少选一位好友", "Pick at least one friend to hide from", lang: languageSettings.current)
        }
        let hasText = !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasMedia = !selectedImages.isEmpty || !selectedGifData.isEmpty || selectedVideo != nil
        if !hasText && !hasMedia {
            return L10n.raw("请添加文字或图片/视频", "Add text or media first", lang: languageSettings.current)
        }
        return nil
    }
    
    var body: some View {
        NavigationView {
            Form {
                Section(L10n.raw("内容", "Content", lang: languageSettings.current)) {
                    TextEditor(text: $content)
                        .frame(height: 100)
                }

                Section(L10n.raw("可见范围", "Visibility", lang: languageSettings.current)) {
                    Button {
                        showPrivacyPicker = true
                    } label: {
                        HStack {
                            Image(systemName: visibility.systemImage)
                                .foregroundColor(AppTheme.accentGreen)
                            Text(visibility.label(lang: languageSettings.current))
                                .foregroundColor(.primary)
                            Spacer()
                            if visibility == .friendsExcept && !exceptedUserIds.isEmpty {
                                Text(L10n.raw(
                                    "排除 \(exceptedUserIds.count) 人",
                                    "Hidden from \(exceptedUserIds.count)",
                                    lang: languageSettings.current
                                ))
                                .font(.caption)
                                .foregroundColor(.secondary)
                            }
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                Section(L10n.raw("媒体", "Media", lang: languageSettings.current)) {
                    if !selectedImages.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(selectedImages.indices, id: \.self) { index in
                                    Image(uiImage: selectedImages[index])
                                        .resizable()
                                        .aspectRatio(contentMode: .fill)
                                        .frame(width: 100, height: 100)
                                        .clipped()
                                        .cornerRadius(8)
                                }
                            }
                        }
                    }

                    if !selectedGifData.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(selectedGifData.indices, id: \.self) { index in
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 8)
                                            .fill(Color.gray.opacity(0.2))
                                            .frame(width: 100, height: 100)
                                        VStack(spacing: 4) {
                                            Image(systemName: "photo.on.rectangle.angled")
                                            Text("GIF")
                                                .font(.caption.bold())
                                        }
                                        .foregroundColor(.secondary)
                                    }
                                    .overlay(alignment: .topTrailing) {
                                        Button {
                                            selectedGifData.remove(at: index)
                                        } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .foregroundColor(.gray)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    
                    if let video = selectedVideo {
                        HStack {
                            VideoThumbnailView(video: video)
                                .frame(width: 120, height: 80)
                                .cornerRadius(8)

                            Button(action: { selectedVideo = nil }) {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.gray)
                            }
                        }
                    }

                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: 12),
                            GridItem(.flexible(), spacing: 12)
                        ],
                        spacing: 12
                    ) {
                        mediaOptionButton(
                            title: L10n.raw("选择图片", "Photos", lang: languageSettings.current),
                            systemImage: "photo.on.rectangle"
                        ) {
                            showImagePicker = true
                        }
                        mediaOptionButton(
                            title: L10n.raw("选择视频", "Video", lang: languageSettings.current),
                            systemImage: "film"
                        ) {
                            showVideoPicker = true
                        }
                        mediaOptionButton(
                            title: L10n.raw("拍照", "Camera", lang: languageSettings.current),
                            systemImage: "camera.fill"
                        ) {
                            showCameraPhoto = true
                        }
                        mediaOptionButton(
                            title: L10n.raw("录像", "Record", lang: languageSettings.current),
                            systemImage: "video.fill"
                        ) {
                            showCameraVideo = true
                        }
                    }
                    .padding(.vertical, 4)

                    Text(L10n.raw("可同时添加视频与多图/GIF，刷动态时左右滑动切换", "Video, photos and GIFs can be combined; swipe horizontally in feed", lang: languageSettings.current))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                Section(L10n.raw("位置", "Location", lang: languageSettings.current)) {
                    Toggle(L10n.raw("使用当前位置", "Use current location", lang: languageSettings.current), isOn: $useAutoLocation)

                    if useAutoLocation {
                        HStack {
                            Image(systemName: "location.fill")
                                .foregroundColor(.gray)
                            Text(location.isEmpty
                                 ? L10n.raw("未获取", "Not available", lang: languageSettings.current)
                                 : location)
                                .foregroundColor(location.isEmpty ? .secondary : .primary)
                            Spacer()
                            Button(L10n.raw("刷新", "Refresh", lang: languageSettings.current)) {
                                locationManager.requestOnce()
                            }
                            .font(.caption)
                        }
                        if let err = locationManager.lastError {
                            Text(err)
                                .font(.caption)
                                .foregroundColor(.red)
                        }
                    } else {
                        TextField(L10n.raw("位置（可选）", "Location (optional)", lang: languageSettings.current), text: $location)
                            .foregroundColor(.primary)
                            .font(.body)
                    }
                }

                if let hint = postDisabledHint, !viewModel.isPosting {
                    Section {
                        Text(hint)
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle(L10n.raw("发布动态", "Post", lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(L10n.raw("取消", "Cancel", lang: languageSettings.current)) { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    if viewModel.isPosting {
                        ProgressView()
                    } else {
                        Button(L10n.raw("发布", "Post", lang: languageSettings.current)) {
                            let finalLocation = location.isEmpty ? nil : location
                            Task {
                                let ok = await viewModel.postMoment(
                                    content: content.isEmpty ? nil : content,
                                    images: selectedImages,
                                    gifDataList: selectedGifData,
                                    video: selectedVideo,
                                    location: finalLocation,
                                    visibility: visibility,
                                    exceptedUserIds: Array(exceptedUserIds)
                                )
                                if ok {
                                    dismiss()
                                } else if viewModel.errorMessage != nil {
                                    showPostError = true
                                }
                            }
                        }
                        .disabled(!canPost)
                    }
                }
            }
            .alert(
                L10n.raw("无法发布", "Can't Post", lang: languageSettings.current),
                isPresented: $showPostError
            ) {
                Button(L10n.raw("好的", "OK", lang: languageSettings.current)) {
                    viewModel.errorMessage = nil
                }
            } message: {
                Text(viewModel.errorMessage ?? L10n.raw("请稍后重试", "Please try again", lang: languageSettings.current))
            }
            .sheet(isPresented: $showPrivacyPicker) {
                NavigationStack {
                    MomentPrivacyPickerView(
                        friendsViewModel: friendsViewModel,
                        visibility: $visibility,
                        exceptedUserIds: $exceptedUserIds
                    )
                    .environmentObject(languageSettings)
                }
            }
            .sheet(isPresented: $showImagePicker) {
                ImagePicker(
                    selectedImages: $selectedImages,
                    selectedGifData: $selectedGifData,
                    maxSelection: 9
                )
            }
            .sheet(isPresented: $showVideoPicker) {
                VideoPicker(selectedVideo: $selectedVideo)
            }
            .sheet(isPresented: $showCameraPhoto) {
                CameraPicker(
                    mode: .photo,
                    onPhoto: { img in
                        // 相机拍照：追加到图片列表
                        selectedImages.append(img)
                    },
                    onVideo: { _ in }
                )
            }
            .sheet(isPresented: $showCameraVideo) {
                CameraPicker(
                    mode: .video,
                    onPhoto: { _ in },
                    onVideo: { url in
                        selectedVideo = url
                    }
                )
            }
            .onAppear {
                if useAutoLocation {
                    locationManager.requestOnce()
                }
            }
            .onChange(of: locationManager.currentPlaceText) { newValue in
                if useAutoLocation {
                    location = newValue
                }
            }
            .onChange(of: useAutoLocation) { newValue in
                if newValue {
                    // 切回自动时立即刷新一次
                    locationManager.requestOnce()
                }
            }
        }
    }

    private func mediaOptionButton(
        title: String,
        systemImage: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 22, weight: .medium))
                    .foregroundColor(AppTheme.accentGreen)
                    .frame(height: 28)
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color(.separator).opacity(0.35), lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
    }
}

struct MomentCommentsView: View {
    let momentId: Int
    @ObservedObject var viewModel: MomentsViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @State private var commentText = ""
    @State private var showAICommentSheet = false
    @State private var isLoading = false
    @State private var showActionSheet = false
    @State private var selectedComment: MomentComment? = nil
    @Environment(\.colorScheme) var colorScheme

    private var themeColor: Color {
        Color(hex: authViewModel.currentUser?.theme_color ?? "#07C160")
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                VStack {
                    if viewModel.isLoadingComments(for: momentId) {
                        ProgressView(L10n.raw("加载评论中...", "Loading comments…", lang: languageSettings.current))
                            .padding()
                    } else if viewModel.comments(for: momentId).isEmpty {
                        VStack(spacing: 20) {
                            Image(systemName: "bubble.left.and.bubble.right")
                                .font(.system(size: 50))
                                .foregroundColor(.gray)
                            Text(L10n.raw("暂无评论", "No comments yet", lang: languageSettings.current))
                                .font(.headline)
                                .foregroundColor(.gray)
                            Text(L10n.raw("来发表第一条评论吧", "Be the first to comment", lang: languageSettings.current))
                                .font(.subheadline)
                                .foregroundColor(.gray)
                        }
                        .padding(.top, 50)
                    } else {
                        List {
                            ForEach(viewModel.comments(for: momentId)) { comment in
                                CommentRow(
                                    comment: comment,
                                    currentUserId: viewModel.currentUserId,
                                    onReply: {
                                        viewModel.setReplyingTo(momentId: momentId, comment: comment)
                                    },
                                    onLongPress: {
                                        selectedComment = comment
                                        showActionSheet = true
                                    }
                                )
                                .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                                .listRowBackground(Color(.secondarySystemGroupedBackground))
                                .contextMenu {
                                    if comment.user_id == viewModel.currentUserId {
                                        Button(role: .destructive) {
                                            Task {
                                                await viewModel.deleteComment(momentId: momentId, commentId: comment.id)
                                            }
                                        } label: {
                                            Label(L10n.raw("删除评论", "Delete", lang: languageSettings.current), systemImage: "trash")
                                        }
                                    }
                                    
                                    Button {
                                        viewModel.setReplyingTo(momentId: momentId, comment: comment)
                                    } label: {
                                        Label(L10n.raw("回复", "Reply", lang: languageSettings.current), systemImage: "arrowshape.turn.up.left")
                                    }
                                }
                            }
                        }
                        .listStyle(PlainListStyle())
                        .refreshable {
                            await viewModel.loadComments(momentId: momentId)
                        }
                    }
                    
                    Divider()
                    
                    VStack(spacing: 8) {
                        // 回复提示
                        if let replyingTo = viewModel.replyingToComment(for: momentId) {
                            HStack {
                                Text(L10n.raw("回复: ", "Reply to: ", lang: languageSettings.current) + (replyingTo.nickname ?? L10n.raw("用户", "User", lang: languageSettings.current)))
                                    .font(.caption)
                                    .foregroundColor(themeColor)
                                
                                Spacer()
                                
                                Button(action: {
                                    viewModel.clearReplyingTo(momentId: momentId)
                                }) {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundColor(.gray)
                                }
                            }
                            .padding(.horizontal)
                            .padding(.top, 4)
                        }
                        
                        HStack {
                            TextField(
                                viewModel.replyingToComment(for: momentId) != nil
                                    ? L10n.raw("回复...", "Reply…", lang: languageSettings.current)
                                    : L10n.raw("写评论...", "Write a comment…", lang: languageSettings.current),
                                text: $commentText
                            )
                                .textFieldStyle(.roundedBorder)
                                .foregroundColor(.primary)
                                .font(.body)
                            
                            Button(action: {
                                Task {
                                    isLoading = true
                                    let text = commentText
                                    let ok = await viewModel.postComment(
                                        momentId: momentId, 
                                        content: text,
                                        replyToCommentId: viewModel.replyingToComment(for: momentId)?.id
                                    )
                                    if ok { commentText = "" }
                                    isLoading = false
                                }
                            }) {
                                if isLoading {
                                    ProgressView()
                                        .progressViewStyle(CircularProgressViewStyle())
                                } else {
                                    Text(L10n.raw("发送", "Send", lang: languageSettings.current))
                                }
                            }
                            .disabled(commentText.isEmpty || isLoading)
                        }
                        .padding(.horizontal)
                        
                        // AI评论按钮（全局总开关默认关闭）
                        if MomentsAICommentPrefs.isEnabled && viewModel.deletedFriends.count > 0 {
                            Button(action: {
                                showAICommentSheet = true
                            }) {
                                HStack {
                                    Image(systemName: "sparkles")
                                    Text(L10n.raw("AI模拟评论", "AI comment", lang: languageSettings.current))
                                }
                                .font(.caption)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(themeColor.opacity(0.12))
                                .foregroundColor(themeColor)
                                .cornerRadius(15)
                            }
                            .padding(.bottom, 8)
                        }
                    }
                    .padding(.vertical, 4)
                    .background(Color(.secondarySystemGroupedBackground))
                }
                
                if let error = viewModel.errorMessage {
                    VStack {
                        Spacer()
                        Text(error)
                            .font(.caption)
                            .foregroundColor(.white)
                            .padding()
                            .background(Color.red.opacity(0.8))
                            .cornerRadius(10)
                            .padding()
                    }
                }
            }
            .navigationTitle(L10n.raw("评论", "Comments", lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                Task {
                    await viewModel.loadComments(momentId: momentId)
                    await viewModel.loadDeletedFriends()
                }
            }
            .sheet(isPresented: $showAICommentSheet) {
                AICommentView(momentId: momentId, viewModel: viewModel)
            }
            .confirmationDialog(
                L10n.raw("评论操作", "Actions", lang: languageSettings.current),
                isPresented: $showActionSheet,
                titleVisibility: .hidden
            ) {
                if let comment = selectedComment {
                    if comment.user_id == viewModel.currentUserId {
                        Button(L10n.raw("删除评论", "Delete", lang: languageSettings.current), role: .destructive) {
                            Task {
                                await viewModel.deleteComment(momentId: momentId, commentId: comment.id)
                            }
                        }
                    }
                    
                    Button(L10n.raw("回复", "Reply", lang: languageSettings.current)) {
                        viewModel.setReplyingTo(momentId: momentId, comment: comment)
                    }
                    
                    Button(L10n.raw("取消", "Cancel", lang: languageSettings.current), role: .cancel) {
                        selectedComment = nil
                    }
                }
            }
        }
    }
}

struct CommentRow: View {
    let comment: MomentComment
    let currentUserId: Int
    let onReply: () -> Void
    let onLongPress: () -> Void
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings

    private var themeColor: Color {
        Color(hex: authViewModel.currentUser?.theme_color ?? "#07C160")
    }
    
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            SecureAsyncImage(url: URL(string: comment.avatar_url ?? "")) { image in
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } placeholder: {
                Image(systemName: "person.circle.fill")
                    .foregroundColor(.gray)
            }
            .frame(width: 32, height: 32)
            .clipShape(Circle())
            
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .center, spacing: 4) {
                    Text(comment.nickname ?? L10n.raw("用户", "User", lang: languageSettings.current))
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundColor(themeColor)
                    
                    if comment.is_ai == true {
                        Text("AI")
                            .font(.system(size: 9))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 2)
                            .background(Color.purple.opacity(0.2))
                            .foregroundColor(.purple)
                            .cornerRadius(4)
                    }
                    
                    if comment.is_friend == true {
                        Text(L10n.raw("好友", "Friend", lang: languageSettings.current))
                            .font(.system(size: 9))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 2)
                            .background(themeColor.opacity(0.12))
                            .foregroundColor(themeColor)
                            .cornerRadius(4)
                    }
                    
                    if comment.user_id == currentUserId {
                        Text(L10n.raw("我", "Me", lang: languageSettings.current))
                            .font(.system(size: 9))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 2)
                            .background(Color.green.opacity(0.1))
                            .foregroundColor(.green)
                            .cornerRadius(4)
                    }
                    
                    Spacer()
                    
                    if let timestamp = comment.timestamp {
                        Text(timestamp, style: .relative)
                            .font(.caption2)
                            .foregroundColor(.gray)
                    }
                }
                
                if comment.isReply {
                    HStack(spacing: 4) {
                        Image(systemName: "arrowshape.turn.up.right.fill")
                            .font(.system(size: 8))
                            .foregroundColor(.gray)
                        
                        Text(L10n.raw("回复", "Reply", lang: languageSettings.current))
                            .font(.caption2)
                            .foregroundColor(.gray)
                        
                        Text(comment.reply_to_nickname ?? L10n.raw("用户", "User", lang: languageSettings.current))
                            .font(.caption2)
                        .foregroundColor(themeColor)
                    }
                    .padding(.top, 2)
                }
                
                Text(comment.content)
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                
                HStack {
                    Spacer()
                    Button(action: onReply) {
                        Text(L10n.raw("回复", "Reply", lang: languageSettings.current))
                            .font(.caption2)
                            .foregroundColor(.gray)
                    }
                    .buttonStyle(BorderlessButtonStyle())
                    .padding(.top, 2)
                }
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            onReply()
        }
        .onLongPressGesture {
            onLongPress()
        }
    }
}

struct AICommentView: View {
    let momentId: Int
    @ObservedObject var viewModel: MomentsViewModel
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @State private var selectedFriendId: Int?
    @State private var isGenerating = false

    private var themeColor: Color {
        Color(hex: authViewModel.currentUser?.theme_color ?? "#07C160")
    }
    
    var body: some View {
        NavigationView {
            VStack {
                if viewModel.deletedFriends.isEmpty {
                    VStack(spacing: 20) {
                        Image(systemName: "person.fill.questionmark")
                            .font(.system(size: 50))
                            .foregroundColor(.gray)
                        Text(L10n.raw("没有可用的好友", "No available friends", lang: languageSettings.current))
                            .font(.headline)
                            .foregroundColor(.gray)
                        Text(L10n.raw("您需要有已删除但允许AI评论的好友", "You need a friend eligible for AI comments.", lang: languageSettings.current))
                            .font(.subheadline)
                            .foregroundColor(.gray)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }
                    .padding(.top, 50)
                } else {
                    List {
                        Section(header: Text(L10n.raw("选择要模拟的好友", "Choose a friend", lang: languageSettings.current))) {
                            ForEach(viewModel.deletedFriends) { friend in
                                Button(action: {
                                    selectedFriendId = friend.friend_id
                                }) {
                                    HStack {
                                        SecureAsyncImage(url: URL(string: friend.avatar_url ?? "")) { image in
                                            image
                                                .resizable()
                                                .aspectRatio(contentMode: .fill)
                                        } placeholder: {
                                            Image(systemName: "person.circle.fill")
                                                .foregroundColor(.gray)
                                        }
                                        .frame(width: 40, height: 40)
                                        .clipShape(Circle())
                                        
                                        VStack(alignment: .leading) {
                                            Text(friend.nickname ?? L10n.raw("用户", "User", lang: languageSettings.current))
                                                .font(.headline)
                                            Text(friend.email ?? "")
                                                .font(.caption)
                                                .foregroundColor(.gray)
                                        }
                                        
                                        Spacer()
                                        
                                        if selectedFriendId == friend.friend_id {
                                            Image(systemName: "checkmark.circle.fill")
                                                .foregroundColor(themeColor)
                                        }
                                    }
                                }
                            }
                        }
                        
                        Section(header: Text(L10n.raw("说明", "Info", lang: languageSettings.current))) {
                            Text(L10n.raw("AI将模拟所选好友的评论风格，根据他们的聊天记录生成一条评论。", "AI will mimic the selected friend's style based on chat history.", lang: languageSettings.current))
                                .font(.caption)
                                .foregroundColor(.gray)
                        }
                    }
                }
            }
            .navigationTitle(L10n.raw("AI模拟评论", "AI Comment", lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(L10n.raw("取消", "Cancel", lang: languageSettings.current)) {
                        dismiss()
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L10n.raw("生成", "Generate", lang: languageSettings.current)) {
                        if let friendId = selectedFriendId {
                            Task {
                                isGenerating = true
                                await viewModel.generateAIComment(
                                    momentId: momentId,
                                    friendId: friendId,
                                    lang: languageSettings.current
                                )
                                isGenerating = false
                                dismiss()
                            }
                        }
                    }
                    .disabled(selectedFriendId == nil || isGenerating)
                    .opacity(selectedFriendId == nil || isGenerating ? 0.5 : 1)
                }
            }
            .overlay(
                Group {
                    if isGenerating {
                        VStack {
                            ProgressView(L10n.raw("正在生成评论...", "Generating…", lang: languageSettings.current))
                                .progressViewStyle(CircularProgressViewStyle())
                        }
                        .frame(width: 200, height: 100)
                        .background(Color(UIColor.systemBackground))
                        .cornerRadius(10)
                        .shadow(radius: 10)
                    }
                }
            )
        }
    }
}

struct VideoPlayerView: View {
    let url: String
    let thumbnail: String?
    
    var body: some View {
        ZStack {
            if let thumbnail = thumbnail {
                SecureAsyncImage(url: URL(string: thumbnail)) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Color.gray
                }
            } else {
                Color.gray
            }
            
            Image(systemName: "play.circle.fill")
                .font(.system(size: 50))
                .foregroundColor(.white)
        }
    }
}

struct ImagePicker: UIViewControllerRepresentable {
    @Binding var selectedImages: [UIImage]
    @Binding var selectedGifData: [Data]
    let maxSelection: Int
    @Environment(\.dismiss) var dismiss
    
    init(selectedImages: Binding<[UIImage]>, selectedGifData: Binding<[Data]> = .constant([]), maxSelection: Int) {
        self._selectedImages = selectedImages
        self._selectedGifData = selectedGifData
        self.maxSelection = maxSelection
    }
    
    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = maxSelection
        
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }
    
    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: ImagePicker
        
        init(_ parent: ImagePicker) {
            self.parent = parent
        }
        
        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            parent.dismiss()
            
            for result in results {
                let provider = result.itemProvider
                if provider.hasItemConformingToTypeIdentifier(UTType.gif.identifier) {
                    provider.loadDataRepresentation(forTypeIdentifier: UTType.gif.identifier) { data, _ in
                        guard let data else { return }
                        DispatchQueue.main.async {
                            self.parent.selectedGifData.append(data)
                        }
                    }
                    continue
                }
                provider.loadObject(ofClass: UIImage.self) { object, _ in
                    if let image = object as? UIImage {
                        DispatchQueue.main.async {
                            self.parent.selectedImages.append(image)
                        }
                    }
                }
            }
        }
    }
}

// 用户资料视图（用于朋友圈点击头像）
struct UserProfileView: View {
    let userId: Int

    var body: some View {
        OtherUserProfileSheet(userId: userId)
    }
}

#Preview {
    MomentsView()
}
