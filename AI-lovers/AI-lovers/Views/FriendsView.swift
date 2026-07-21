import SwiftUI

struct FriendsView: View {
    @EnvironmentObject var viewModel: FriendsViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @StateObject private var unreadManager = FriendRequestUnreadManager.shared

    @State private var selectedTab = 0
    @State private var searchText = ""
    @State private var showAddFriend = false
    @State private var profileUserId: Int?
    @State private var isStartingChat = false

    private var themeColor: Color {
        Color(hex: authViewModel.currentUser?.theme_color ?? "#0DA685")
    }

    private var filteredFriends: [Friendship] {
        let keyword = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !keyword.isEmpty else { return viewModel.friends }
        return viewModel.friends.filter { friend in
            let name = (friend.nickname ?? "").lowercased()
            let email = (friend.email ?? "").lowercased()
            return name.contains(keyword) || email.contains(keyword)
        }
    }

    private var groupedFriends: [(letter: String, friends: [Friendship])] {
        let grouped = Dictionary(grouping: filteredFriends) { friend -> String in
            sectionLetter(for: friend.nickname ?? friend.email ?? "#")
        }
        return grouped.keys.sorted().map { key in
            let items = (grouped[key] ?? []).sorted {
                ($0.nickname ?? $0.email ?? "").localizedCaseInsensitiveCompare($1.nickname ?? $1.email ?? "") == .orderedAscending
            }
            return (key, items)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            headerSection
            tabSection
            if selectedTab == 0 {
                friendsSearchBar
                friendsContent
            } else {
                requestsContent
                    .onAppear { unreadManager.markAsSeen() }
            }
        }
        .background(AppTheme.background.ignoresSafeArea())
        .navigationTitle(L10n.raw("好友", "Friends", lang: languageSettings.current))
        .navigationBarTitleDisplayMode(.inline)
        .hidesMainTabBar()
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(action: { showAddFriend = true }) {
                    Image(systemName: "person.badge.plus")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(themeColor)
                }
            }
        }
        .sheet(isPresented: $showAddFriend) {
            AddFriendView(viewModel: viewModel)
                .environmentObject(languageSettings)
        }
        .sheet(isPresented: Binding(
            get: { profileUserId != nil },
            set: { if !$0 { profileUserId = nil } }
        )) {
            if let userId = profileUserId {
                OtherUserProfileSheet(userId: userId)
                    .environmentObject(authViewModel)
                    .environmentObject(languageSettings)
                    .environmentObject(viewModel)
            }
        }
        .overlay(friendsToastOverlay)
        .overlay {
            if isStartingChat {
                Color.black.opacity(0.12).ignoresSafeArea()
                ProgressView()
                    .padding(18)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .alert(L10n.raw("提示", "Notice", lang: languageSettings.current), isPresented: Binding(
            get: { viewModel.errorMessage != nil },
            set: { if !$0 { viewModel.errorMessage = nil } }
        )) {
            Button(L10n.raw("确定", "OK", lang: languageSettings.current)) { viewModel.errorMessage = nil }
        } message: {
            if let msg = viewModel.errorMessage { Text(msg) }
        }
        .onAppear {
            viewModel.loadFriends()
            viewModel.loadRequests()
            viewModel.loadDeletedFriends()
        }
        .onChange(of: selectedTab) { newTab in
            if newTab == 0 {
                viewModel.loadFriends()
                viewModel.loadDeletedFriends()
            } else {
                viewModel.loadRequests()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("AcceptFriendRequest"))) { notification in
            if let friendId = notification.userInfo?["friendId"] as? Int {
                viewModel.acceptFriendRequestFromNotification(friendId: friendId)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("RejectFriendRequest"))) { notification in
            if let friendId = notification.userInfo?["friendId"] as? Int {
                viewModel.rejectFriendRequest(friendId: friendId)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpenFriendRequests"))) { _ in
            selectedTab = 1
            viewModel.loadRequests()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpenFriendsListInFriendsView"))) { _ in
            selectedTab = 0
            viewModel.loadFriends()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpenFriendRequestsInFriendsView"))) { _ in
            selectedTab = 1
            viewModel.loadRequests()
        }
    }

    // MARK: - Header / Tabs / Search

    private var headerSection: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.raw("我的好友", "My Friends", lang: languageSettings.current))
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(.primary)
                Text(
                    L10n.raw(
                        "\(viewModel.friends.count) 位好友 · \(unreadManager.unreadCount) 条请求",
                        "\(viewModel.friends.count) friends · \(unreadManager.unreadCount) requests",
                        lang: languageSettings.current
                    )
                )
                .font(.system(size: 13))
                .foregroundColor(.secondary)
            }
            Spacer()
            Button {
                showAddFriend = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .bold))
                    Text(L10n.raw("添加", "Add", lang: languageSettings.current))
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    Capsule(style: .continuous).fill(themeColor)
                )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 14)
    }

    private var tabSection: some View {
        HStack(spacing: 8) {
            tabChip(
                title: L10n.raw("好友", "Friends", lang: languageSettings.current),
                tag: 0,
                count: viewModel.friends.count
            )
            tabChip(
                title: L10n.raw("请求", "Requests", lang: languageSettings.current),
                tag: 1,
                count: unreadManager.unreadCount,
                badgeStyle: true
            )
        }
        .padding(5)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(AppTheme.cardBackground)
                .shadow(color: Color.black.opacity(0.04), radius: 10, x: 0, y: 4)
        )
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
    }

    private func tabChip(title: String, tag: Int, count: Int, badgeStyle: Bool = false) -> some View {
        let selected = selectedTab == tag
        return Button {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                selectedTab = tag
            }
        } label: {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 15, weight: selected ? .semibold : .medium))
                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(badgeStyle && !selected ? .white : (selected ? themeColor : .secondary))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(
                            Capsule().fill(
                                badgeStyle && !selected
                                ? Color.red
                                : (selected ? themeColor.opacity(0.15) : Color.black.opacity(0.06))
                            )
                        )
                }
            }
            .foregroundColor(selected ? themeColor : .secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(selected ? themeColor.opacity(0.12) : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }

    private var friendsSearchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.secondary)
            TextField(
                L10n.raw("搜索好友昵称或邮箱", "Search friends", lang: languageSettings.current),
                text: $searchText
            )
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(AppTheme.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.black.opacity(0.04), lineWidth: 1)
        )
        .padding(.horizontal, 20)
        .padding(.bottom, 10)
    }

    // MARK: - Friends

    private var friendsContent: some View {
        ScrollView {
            LazyVStack(spacing: 18, pinnedViews: [.sectionHeaders]) {
                if viewModel.friends.isEmpty {
                    emptyState(
                        icon: "person.2",
                        title: L10n.raw("还没有好友", "No friends yet", lang: languageSettings.current),
                        subtitle: L10n.raw("点右上角添加，或扫一扫认识新朋友", "Tap Add to find people", lang: languageSettings.current)
                    )
                } else if filteredFriends.isEmpty {
                    emptyState(
                        icon: "magnifyingglass",
                        title: L10n.raw("没有匹配的好友", "No matching friends", lang: languageSettings.current),
                        subtitle: L10n.raw("换个关键词试试", "Try another keyword", lang: languageSettings.current)
                    )
                } else {
                    ForEach(groupedFriends, id: \.letter) { group in
                        Section {
                            VStack(spacing: 10) {
                                ForEach(group.friends) { friend in
                                    FriendCard(
                                        friend: friend,
                                        themeColor: themeColor,
                                        onOpenProfile: {
                                            profileUserId = friend.peerUserId
                                        },
                                        onChat: {
                                            Task { await startChat(with: friend.peerUserId) }
                                        },
                                        onDelete: {
                                            viewModel.deleteFriend(friendId: friend.peerUserId)
                                        }
                                    )
                                    .environmentObject(languageSettings)
                                }
                            }
                        } header: {
                            HStack {
                                Text(group.letter)
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(themeColor)
                                Text("\(group.friends.count)")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(.secondary)
                                Spacer()
                            }
                            .padding(.horizontal, 4)
                            .padding(.vertical, 4)
                            .background(AppTheme.background.opacity(0.95))
                        }
                    }

                    if !viewModel.deletedFriends.isEmpty && searchText.isEmpty {
                        deletedFriendsSection
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 28)
        }
        .refreshable {
            viewModel.loadFriends()
            viewModel.loadDeletedFriends()
        }
    }

    private var deletedFriendsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.raw("已删除的好友", "Deleted friends", lang: languageSettings.current))
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(.secondary)
                .padding(.top, 8)

            ForEach(viewModel.deletedFriends) { friend in
                DeletedFriendCard(friend: friend, viewModel: viewModel, themeColor: themeColor)
                    .environmentObject(languageSettings)
            }

            Text(L10n.raw("开启 AI 续聊后，可在动态评论等场景模拟对方说话风格。", "Enable AI continue to mimic their style in moments.", lang: languageSettings.current))
                .font(.caption2)
                .foregroundColor(.secondary)
                .padding(.top, 2)
        }
    }

    // MARK: - Requests

    private var requestsContent: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                if viewModel.incomingRequests.isEmpty && viewModel.outgoingRequests.isEmpty {
                    emptyState(
                        icon: "tray",
                        title: L10n.raw("暂无好友请求", "No requests", lang: languageSettings.current),
                        subtitle: L10n.raw("新的好友申请会出现在这里", "New requests will show up here", lang: languageSettings.current)
                    )
                } else {
                    if !viewModel.incomingRequests.isEmpty {
                        sectionLabel(L10n.raw("待处理", "Incoming", lang: languageSettings.current))
                        ForEach(viewModel.incomingRequests) { request in
                            IncomingRequestCard(
                                request: request,
                                themeColor: themeColor,
                                onAccept: { viewModel.acceptFriendRequest(friendId: request.requesterUserId) },
                                onReject: { viewModel.rejectFriendRequest(friendId: request.requesterUserId) },
                                onOpenProfile: { profileUserId = request.requesterUserId }
                            )
                            .environmentObject(languageSettings)
                        }
                    }

                    if !viewModel.outgoingRequests.isEmpty {
                        sectionLabel(L10n.raw("我发出的", "Sent", lang: languageSettings.current))
                        ForEach(viewModel.outgoingRequests) { request in
                            OutgoingRequestCard(request: request, themeColor: themeColor)
                                .environmentObject(languageSettings)
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 28)
        }
        .refreshable {
            viewModel.loadRequests()
        }
    }

    // MARK: - Helpers

    private func sectionLabel(_ text: String) -> some View {
        HStack {
            Text(text)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(.secondary)
            Spacer()
        }
        .padding(.top, 4)
    }

    private func emptyState(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(themeColor.opacity(0.12))
                    .frame(width: 72, height: 72)
                Image(systemName: icon)
                    .font(.system(size: 28, weight: .medium))
                    .foregroundColor(themeColor)
            }
            Text(title)
                .font(.system(size: 17, weight: .semibold))
            Text(subtitle)
                .font(.system(size: 13))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 64)
    }

    private func sectionLetter(for name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return "#" }
        let upper = String(first).uppercased()
        if ("A"..."Z").contains(upper) {
            return upper
        }
        return "#"
    }

    private func startChat(with userId: Int) async {
        guard !isStartingChat else { return }
        isStartingChat = true
        defer { isStartingChat = false }
        do {
            let response = try await APIService.shared.createChatSessionAsync(
                chatType: .real,
                targetUserId: userId
            )
            NotificationCenter.default.post(
                name: NSNotification.Name("OpenChatSession"),
                object: nil,
                userInfo: ["sessionId": response.session.id]
            )
        } catch {
            viewModel.errorMessage = L10n.err("创建会话失败：", "Failed to create chat: ", error: error)
        }
    }

    @ViewBuilder
    private var friendsToastOverlay: some View {
        if let msg = viewModel.successMessage {
            VStack {
                Text(msg)
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(themeColor)
                    .clipShape(Capsule())
                    .padding(.top, 10)
                Spacer()
            }
            .animation(.easeInOut(duration: 0.25), value: viewModel.successMessage)
        }
    }
}

// MARK: - Cards

private struct FriendCard: View {
    let friend: Friendship
    let themeColor: Color
    var onOpenProfile: () -> Void
    var onChat: () -> Void
    var onDelete: () -> Void

    @EnvironmentObject var languageSettings: AppLanguageSettings
    @State private var showDeleteConfirm = false

    private var displayName: String {
        friend.nickname ?? friend.email ?? L10n.raw("用户", "User", lang: languageSettings.current)
    }

    var body: some View {
        Button(action: onOpenProfile) {
            HStack(spacing: 14) {
                friendAvatar(url: friend.avatar_url, name: displayName, size: 52, themeColor: themeColor)

                VStack(alignment: .leading, spacing: 4) {
                    Text(displayName)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    if let email = friend.email, !(friend.nickname ?? "").isEmpty {
                        Text(email)
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    } else {
                        Text(L10n.raw("点击查看资料", "Tap to view profile", lang: languageSettings.current))
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                }

                Spacer(minLength: 8)

                Button(action: onChat) {
                    Image(systemName: "bubble.left.and.bubble.right.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(themeColor)
                        .frame(width: 38, height: 38)
                        .background(themeColor.opacity(0.12))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(AppTheme.cardBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.black.opacity(0.04), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.04), radius: 10, x: 0, y: 4)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(action: onOpenProfile) {
                Label(L10n.raw("查看资料", "View profile", lang: languageSettings.current), systemImage: "person.crop.circle")
            }
            Button(action: onChat) {
                Label(L10n.raw("发消息", "Message", lang: languageSettings.current), systemImage: "bubble.left")
            }
            Button(role: .destructive) {
                showDeleteConfirm = true
            } label: {
                Label(L10n.raw("删除好友", "Delete friend", lang: languageSettings.current), systemImage: "person.badge.minus")
            }
        }
        .alert(L10n.raw("删除好友", "Delete friend", lang: languageSettings.current), isPresented: $showDeleteConfirm) {
            Button(L10n.raw("取消", "Cancel", lang: languageSettings.current), role: .cancel) {}
            Button(L10n.raw("删除", "Delete", lang: languageSettings.current), role: .destructive, action: onDelete)
        } message: {
            Text(L10n.raw("确定删除该好友？删除后可在下方开启 AI 续聊。", "Delete this friend?", lang: languageSettings.current))
        }
    }
}

private struct DeletedFriendCard: View {
    let friend: Friendship
    @ObservedObject var viewModel: FriendsViewModel
    let themeColor: Color
    @EnvironmentObject var languageSettings: AppLanguageSettings

    private var isAIEnabled: Bool { friend.ai_comment_enabled == true }
    private var displayName: String {
        friend.nickname ?? friend.email ?? L10n.raw("用户", "User", lang: languageSettings.current)
    }

    var body: some View {
        HStack(spacing: 14) {
            friendAvatar(url: friend.avatar_url, name: displayName, size: 48, themeColor: themeColor)
            VStack(alignment: .leading, spacing: 4) {
                Text(displayName)
                    .font(.system(size: 15, weight: .semibold))
                Text(
                    isAIEnabled
                    ? L10n.raw("已开启 AI 续聊", "AI continue on", lang: languageSettings.current)
                    : L10n.raw("已关闭 AI 续聊", "AI continue off", lang: languageSettings.current)
                )
                .font(.caption)
                .foregroundColor(isAIEnabled ? themeColor : .secondary)
            }
            Spacer()
            Toggle("", isOn: Binding(
                get: { isAIEnabled },
                set: { viewModel.setAICommentEnabled(friendId: friend.friend_id, enabled: $0) }
            ))
            .labelsHidden()
            .tint(themeColor)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(AppTheme.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.black.opacity(0.04), lineWidth: 1)
        )
    }
}

private struct IncomingRequestCard: View {
    let request: Friendship
    let themeColor: Color
    var onAccept: () -> Void
    var onReject: () -> Void
    var onOpenProfile: () -> Void
    @EnvironmentObject var languageSettings: AppLanguageSettings

    private var displayName: String {
        request.nickname ?? request.email ?? L10n.raw("用户", "User", lang: languageSettings.current)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button(action: onOpenProfile) {
                HStack(spacing: 12) {
                    friendAvatar(url: request.avatar_url, name: displayName, size: 52, themeColor: themeColor)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(displayName)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.primary)
                        Text(L10n.raw("请求添加你为好友", "Wants to add you", lang: languageSettings.current))
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.secondary)
                }
            }
            .buttonStyle(.plain)

            HStack(spacing: 10) {
                Button(action: onReject) {
                    Text(L10n.raw("拒绝", "Reject", lang: languageSettings.current))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color(.secondarySystemFill))
                        )
                }
                .buttonStyle(.plain)

                Button(action: onAccept) {
                    Text(L10n.raw("接受", "Accept", lang: languageSettings.current))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(themeColor)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(AppTheme.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.black.opacity(0.04), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.04), radius: 10, x: 0, y: 4)
    }
}

private struct OutgoingRequestCard: View {
    let request: Friendship
    let themeColor: Color
    @EnvironmentObject var languageSettings: AppLanguageSettings

    private var displayName: String {
        request.nickname ?? request.email ?? L10n.raw("用户", "User", lang: languageSettings.current)
    }

    var body: some View {
        HStack(spacing: 12) {
            friendAvatar(url: request.avatar_url, name: displayName, size: 48, themeColor: themeColor)
            VStack(alignment: .leading, spacing: 4) {
                Text(displayName)
                    .font(.system(size: 15, weight: .semibold))
                Text(L10n.raw("等待对方通过", "Waiting for acceptance", lang: languageSettings.current))
                    .font(.system(size: 12))
                    .foregroundColor(.orange)
            }
            Spacer()
            Text(L10n.raw("待通过", "Pending", lang: languageSettings.current))
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.orange)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.orange.opacity(0.12))
                .clipShape(Capsule())
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(AppTheme.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.black.opacity(0.04), lineWidth: 1)
        )
    }
}

@ViewBuilder
private func friendAvatar(url: String?, name: String, size: CGFloat, themeColor: Color) -> some View {
    PreviewableAvatar(urlString: url, activation: .longPress) {
        ZStack {
            if let avatarUrl = url, !avatarUrl.isEmpty, let u = URL(string: avatarUrl) {
                SecureAsyncImage(url: u) { image in
                    image.resizable().aspectRatio(contentMode: .fill)
                } placeholder: {
                    Circle()
                        .fill(themeColor.opacity(0.12))
                        .overlay(
                            Text(name.prefix(1).uppercased())
                                .font(.system(size: size * 0.36, weight: .semibold))
                                .foregroundColor(themeColor)
                        )
                }
                .frame(width: size, height: size)
                .clipShape(Circle())
            } else {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [themeColor.opacity(0.85), themeColor.opacity(0.55)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: size, height: size)
                    .overlay(
                        Text(name.prefix(1).uppercased())
                            .font(.system(size: size * 0.36, weight: .bold))
                            .foregroundColor(.white)
                    )
            }
        }
        .overlay(
            Circle()
                .stroke(themeColor.opacity(0.18), lineWidth: 1.5)
        )
    }
}

// MARK: - Add Friend

struct AddFriendView: View {
    @ObservedObject var viewModel: FriendsViewModel
    @Environment(\.dismiss) var dismiss
    @State private var searchText = ""
    @State private var showQRScanner = false
    @State private var scannedUserId: Int?
    @EnvironmentObject var languageSettings: AppLanguageSettings

    private func isFriend(_ user: User) -> Bool {
        viewModel.friends.contains { ($0.friend_user_id ?? $0.friend_id) == user.id }
    }
    private func isOutgoingRequest(_ user: User) -> Bool {
        viewModel.outgoingRequests.contains { $0.friend_id == user.id }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Button {
                    showQRScanner = true
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "qrcode.viewfinder")
                        Text(L10n.raw("扫一扫添加好友", "Scan QR to add", lang: languageSettings.current))
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.secondary)
                    }
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(AppTheme.accentGreen)
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(AppTheme.accentGreen.opacity(0.1))
                    )
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)
                .padding(.top, 12)

                HStack(spacing: 12) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.secondary)
                    TextField(L10n.raw("搜索用户邮箱或昵称", "Search by email or nickname", lang: languageSettings.current), text: $searchText)
                        .textFieldStyle(.plain)
                        .font(.body)
                    if !searchText.isEmpty {
                        Button { searchText = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(.secondary) }
                    }
                    Button(L10n.raw("搜索", "Search", lang: languageSettings.current)) {
                        viewModel.searchUsers(query: searchText)
                    }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(AppTheme.accentGreen)
                    .disabled(searchText.count < 2)
                }
                .padding(12)
                .background(Color(.secondarySystemFill))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .onChange(of: searchText) { newValue in
                    if newValue.count >= 2 { viewModel.searchUsers(query: newValue) }
                    else if newValue.isEmpty { viewModel.searchResults = [] }
                }

                List {
                    if viewModel.searchResults.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "person.crop.circle.badge.questionmark")
                                .font(.system(size: 44))
                                .foregroundColor(.secondary.opacity(0.7))
                            Text(searchText.isEmpty
                                 ? L10n.raw("请输入关键字搜索", "Type to search", lang: languageSettings.current)
                                 : L10n.raw("未找到用户", "No users found", lang: languageSettings.current))
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 40)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    } else {
                        ForEach(viewModel.searchResults) { user in
                            HStack(spacing: 14) {
                                friendAvatar(
                                    url: user.avatar_url,
                                    name: user.nickname ?? user.email ?? "U",
                                    size: 48,
                                    themeColor: AppTheme.accentGreen
                                )
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(user.nickname ?? user.email ?? L10n.raw("用户", "User", lang: languageSettings.current))
                                        .font(.system(size: 16, weight: .semibold))
                                    if let email = user.email {
                                        Text(email)
                                            .font(.system(size: 13))
                                            .foregroundColor(.secondary)
                                    }
                                    if isFriend(user) {
                                        Text(L10n.raw("已是好友", "Already friends", lang: languageSettings.current))
                                            .font(.caption)
                                            .foregroundColor(AppTheme.accentGreen)
                                    } else if isOutgoingRequest(user) {
                                        Text(L10n.raw("已发送请求，待对方通过", "Request sent", lang: languageSettings.current))
                                            .font(.caption)
                                            .foregroundColor(.orange)
                                    }
                                }
                                Spacer()
                                if isFriend(user) {
                                    Text(L10n.raw("已是好友", "Friends", lang: languageSettings.current))
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundColor(.secondary)
                                } else if isOutgoingRequest(user) {
                                    Text(L10n.raw("待通过", "Pending", lang: languageSettings.current))
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundColor(.orange)
                                } else {
                                    Button(L10n.raw("添加", "Add", lang: languageSettings.current)) {
                                        viewModel.sendFriendRequest(friendId: user.id)
                                    }
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                                    .background(AppTheme.accentGreen)
                                    .clipShape(Capsule())
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 6)
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle(L10n.raw("添加好友", "Add Friend", lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(L10n.raw("关闭", "Close", lang: languageSettings.current)) { dismiss() }
                }
            }
            .fullScreenCover(isPresented: $showQRScanner) {
                QRCodeScannerView { userId in
                    scannedUserId = userId
                }
                .environmentObject(languageSettings)
            }
            .sheet(isPresented: Binding(
                get: { scannedUserId != nil },
                set: { if !$0 { scannedUserId = nil } }
            )) {
                if let userId = scannedUserId {
                    ScannedUserSheet(userId: userId, friendsViewModel: viewModel)
                        .environmentObject(languageSettings)
                }
            }
            .overlay(addFriendToastOverlay)
            .alert(L10n.raw("提示", "Notice", lang: languageSettings.current), isPresented: Binding(
                get: { viewModel.errorMessage != nil },
                set: { if !$0 { viewModel.errorMessage = nil } }
            )) {
                Button(L10n.raw("确定", "OK", lang: languageSettings.current)) { viewModel.errorMessage = nil }
            } message: {
                if let msg = viewModel.errorMessage { Text(msg) }
            }
            .onAppear {
                viewModel.loadFriends()
                viewModel.loadRequests()
            }
        }
    }

    @ViewBuilder
    private var addFriendToastOverlay: some View {
        if let msg = viewModel.successMessage {
            VStack {
                Text(msg)
                    .font(.subheadline)
                    .foregroundColor(.white)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(AppTheme.accentGreen)
                    .clipShape(Capsule())
                    .padding(.top, 8)
                Spacer()
            }
            .animation(.easeInOut(duration: 0.25), value: viewModel.successMessage)
        }
    }
}

#Preview {
    NavigationStack {
        FriendsView()
            .environmentObject(FriendsViewModel())
            .environmentObject(AuthViewModel())
            .environmentObject(AppLanguageSettings())
    }
}
