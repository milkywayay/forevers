import SwiftUI

struct FriendsView: View {
    @EnvironmentObject var viewModel: FriendsViewModel
    @StateObject private var unreadManager = FriendRequestUnreadManager.shared
    @State private var selectedTab = 0
    @State private var showAddFriend = false
    @EnvironmentObject var languageSettings: AppLanguageSettings

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    tabButton(title: L10n.raw("好友", "Friends", lang: languageSettings.current), tag: 0)
                    tabButton(title: L10n.raw("请求", "Requests", lang: languageSettings.current), tag: 1, badge: unreadManager.unreadCount)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color(.systemBackground))

                if selectedTab == 0 {
                    friendsList
                } else {
                    requestsList
                        .onAppear { unreadManager.markAsSeen() }
                }
            }
            .onChange(of: selectedTab) { newTab in
                // 切换标签时以服务器为准刷新，清除可能残留的幽灵数据
                if newTab == 0 {
                    viewModel.loadFriends()
                    viewModel.loadDeletedFriends()
                } else {
                    viewModel.loadRequests()
                }
            }
            .navigationTitle(L10n.raw("好友", "Friends", lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { showAddFriend = true }) {
                        Image(systemName: "person.badge.plus")
                            .font(.system(size: 18, weight: .medium))
                    }
                }
            }
            .sheet(isPresented: $showAddFriend) {
                AddFriendView(viewModel: viewModel)
            }
            .overlay(friendsToastOverlay)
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
    }

    private func tabButton(title: String, tag: Int, badge: Int = 0) -> some View {
        Button {
            selectedTab = tag
        } label: {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 16, weight: selectedTab == tag ? .semibold : .regular))
                    .foregroundColor(selectedTab == tag ? AppTheme.accentGreen : .secondary)
                if badge > 0 && tag == 1 {
                    Text("\(badge)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.red)
                        .clipShape(Capsule())
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var friendsToastOverlay: some View {
        if let msg = viewModel.successMessage {
            VStack {
                Text(msg)
                    .font(.subheadline)
                    .foregroundColor(.white)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(Color.green)
                    .cornerRadius(10)
                    .padding(.top, 8)
                Spacer()
            }
            .animation(.easeInOut(duration: 0.25), value: viewModel.successMessage)
        }
    }

    private var friendsList: some View {
        List {
            if viewModel.friends.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "person.2")
                        .font(.system(size: 44))
                        .foregroundColor(.secondary.opacity(0.6))
                    Text(L10n.raw("暂无好友", "No friends yet", lang: languageSettings.current))
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            } else {
                Section {
                    ForEach(viewModel.friends) { friend in
                        FriendRow(
                            friend: friend,
                            onDelete: {
                                viewModel.deleteFriend(friendId: friend.friend_user_id ?? friend.friend_id)
                            }
                        )
                    }
                    .onDelete { offsets in
                        for index in offsets {
                            let friend = viewModel.friends[index]
                            viewModel.deleteFriend(friendId: friend.friend_user_id ?? friend.friend_id)
                        }
                    }
                } header: {
                    Text(L10n.raw("好友列表", "Friends", lang: languageSettings.current))
                        .font(.subheadline.weight(.medium))
                        .foregroundColor(.secondary)
                } footer: {
                    Text(L10n.raw("左滑可删除好友", "Swipe left to delete", lang: languageSettings.current))
                        .font(.caption2)
                }
                if !viewModel.deletedFriends.isEmpty {
                    Section {
                        ForEach(viewModel.deletedFriends) { friend in
                            DeletedFriendRow(friend: friend, viewModel: viewModel)
                        }
                    } header: {
                        Text(L10n.raw("已删除的好友", "Deleted friends", lang: languageSettings.current))
                            .font(.subheadline.weight(.medium))
                            .foregroundColor(.secondary)
                    } footer: {
                        Text(L10n.raw("开启「AI 续聊」后，可在发动态、AI 模拟评论等场景下由 AI 模拟该好友的说话风格。", "Enable \"AI continue\" to let AI mimic this friend in moments and comments.", lang: languageSettings.current))
                            .font(.caption2)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable {
            viewModel.loadFriends()
            viewModel.loadDeletedFriends()
        }
    }

    private var requestsList: some View {
        List {
            if viewModel.incomingRequests.isEmpty && viewModel.outgoingRequests.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "person.2.slash")
                        .font(.system(size: 44))
                        .foregroundColor(.secondary.opacity(0.6))
                    Text(L10n.raw("暂无好友请求", "No requests", lang: languageSettings.current))
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            } else {
                if !viewModel.incomingRequests.isEmpty {
                    Section {
                        ForEach(viewModel.incomingRequests) { request in
                            FriendRequestRow(
                                request: request,
                                direction: .incoming,
                                onAccept: {
                                    viewModel.acceptFriendRequest(friendId: request.requesterUserId)
                                },
                                onReject: {
                                    viewModel.rejectFriendRequest(friendId: request.requesterUserId)
                                }
                            )
                        }
                    } header: {
                        Text(L10n.raw("对方发来的请求", "Received", lang: languageSettings.current))
                            .font(.subheadline.weight(.medium))
                            .foregroundColor(.secondary)
                    }
                }
                if !viewModel.outgoingRequests.isEmpty {
                    Section {
                        ForEach(viewModel.outgoingRequests) { request in
                            FriendRequestOutgoingRow(request: request)
                        }
                    } header: {
                        Text(L10n.raw("我发出的请求", "Sent by me", lang: languageSettings.current))
                            .font(.subheadline.weight(.medium))
                            .foregroundColor(.secondary)
                    } footer: {
                        Text(L10n.raw("对方未同意或拒绝前会显示在此。", "Shown here until they accept or decline.", lang: languageSettings.current))
                            .font(.caption2)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable {
            viewModel.loadRequests()
        }
    }
}

struct FriendRow: View {
    let friend: Friendship
    var onDelete: (() -> Void)?
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @State private var showDeleteConfirm = false

    var body: some View {
        HStack(spacing: 14) {
            avatarView(url: friend.avatar_url, fallbackName: friend.nickname ?? friend.email ?? "?")
            VStack(alignment: .leading, spacing: 4) {
                Text(friend.nickname ?? friend.email ?? L10n.raw("用户", "User", lang: languageSettings.current))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)
                if let email = friend.email {
                    Text(email)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            Spacer()
        }
        .padding(.vertical, 8)
        .contextMenu {
            Button(role: .destructive, action: { showDeleteConfirm = true }) {
                Label(L10n.raw("删除好友", "Delete friend", lang: languageSettings.current), systemImage: "person.badge.minus")
            }
        }
        .alert(L10n.raw("删除好友", "Delete friend", lang: languageSettings.current), isPresented: $showDeleteConfirm) {
            Button(L10n.raw("取消", "Cancel", lang: languageSettings.current), role: .cancel) {}
            Button(L10n.raw("删除", "Delete", lang: languageSettings.current), role: .destructive) {
                onDelete?()
            }
        } message: {
            Text(L10n.raw("确定删除该好友？删除后可在下方「已删除的好友」中开启 AI 续聊。", "Delete this friend? You can enable AI continue for them under \"Deleted friends\".", lang: languageSettings.current))
        }
    }
}

struct DeletedFriendRow: View {
    let friend: Friendship
    @ObservedObject var viewModel: FriendsViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings

    private var isAIEnabled: Bool {
        friend.ai_comment_enabled == true
    }

    var body: some View {
        HStack(spacing: 14) {
            avatarView(url: friend.avatar_url, fallbackName: friend.nickname ?? friend.email ?? "?")
            VStack(alignment: .leading, spacing: 4) {
                Text(friend.nickname ?? friend.email ?? L10n.raw("用户", "User", lang: languageSettings.current))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)
                Text(isAIEnabled
                     ? L10n.raw("已开启 AI 续聊", "AI continue on", lang: languageSettings.current)
                     : L10n.raw("已关闭 AI 续聊", "AI continue off", lang: languageSettings.current))
                    .font(.caption)
                    .foregroundColor(isAIEnabled ? AppTheme.accentGreen : .secondary)
            }
            Spacer()
            Toggle("", isOn: Binding(
                get: { isAIEnabled },
                set: { viewModel.setAICommentEnabled(friendId: friend.friend_id, enabled: $0) }
            ))
            .labelsHidden()
        }
        .padding(.vertical, 8)
    }
}

enum FriendRequestDirection {
    case incoming
}

struct FriendRequestRow: View {
    let request: Friendship
    let direction: FriendRequestDirection
    let onAccept: () -> Void
    let onReject: () -> Void
    @EnvironmentObject var languageSettings: AppLanguageSettings

    var body: some View {
        HStack(spacing: 14) {
            avatarView(url: request.avatar_url, fallbackName: request.nickname ?? request.email ?? "?")
            VStack(alignment: .leading, spacing: 4) {
                Text(request.nickname ?? request.email ?? L10n.raw("用户", "User", lang: languageSettings.current))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)
                Text(L10n.raw("请求添加你为好友", "Wants to add you as friend", lang: languageSettings.current))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()
            HStack(spacing: 8) {
                Button(L10n.raw("拒绝", "Reject", lang: languageSettings.current)) { onReject() }
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color(.secondarySystemFill))
                    .cornerRadius(8)
                    // List 行内多个 Button 必须用 plain，否则点任一按钮会同时触发所有按钮（且保留自定义文字色）
                    .buttonStyle(.plain)
                Button(L10n.raw("接受", "Accept", lang: languageSettings.current)) { onAccept() }
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(AppTheme.accentGreen)
                    .cornerRadius(8)
                    .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 4)
    }
}

struct FriendRequestOutgoingRow: View {
    let request: Friendship
    @EnvironmentObject var languageSettings: AppLanguageSettings

    var body: some View {
        HStack(spacing: 14) {
            avatarView(url: request.avatar_url, fallbackName: request.nickname ?? request.email ?? "?")
            VStack(alignment: .leading, spacing: 4) {
                Text(request.nickname ?? request.email ?? L10n.raw("用户", "User", lang: languageSettings.current))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)
                Text(L10n.raw("待对方通过", "Waiting for acceptance", lang: languageSettings.current))
                    .font(.caption)
                    .foregroundColor(.orange)
            }
            Spacer()
            Image(systemName: "clock.arrow.circlepath")
                .font(.system(size: 18))
                .foregroundColor(.secondary)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 4)
    }
}

@ViewBuilder
private func avatarView(url: String?, fallbackName: String) -> some View {
    if let avatarUrl = url, !avatarUrl.isEmpty, let u = URL(string: avatarUrl) {
        SecureAsyncImage(url: u) { image in
            image.resizable().aspectRatio(contentMode: .fill)
        } placeholder: {
            Circle()
                .fill(AppTheme.tertiaryBackground)
                .overlay(Text(fallbackName.prefix(1).uppercased()).font(.system(size: 18, weight: .semibold)).foregroundColor(.secondary))
        }
        .frame(width: 48, height: 48)
        .clipShape(Circle())
    } else {
        Circle()
            .fill(AppTheme.tertiaryBackground)
            .frame(width: 48, height: 48)
            .overlay(Text(fallbackName.prefix(1).uppercased()).font(.system(size: 18, weight: .semibold)).foregroundColor(.secondary))
    }
}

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
        NavigationView {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Button {
                        showQRScanner = true
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "qrcode.viewfinder")
                            Text(L10n.raw("扫一扫", "Scan QR", lang: languageSettings.current))
                        }
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(AppTheme.accentGreen)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color(.secondarySystemFill))
                        .cornerRadius(10)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 4)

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
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(AppTheme.accentGreen)
                    .disabled(searchText.count < 2)
                }
                .padding(12)
                .background(Color(.secondarySystemFill))
                .cornerRadius(10)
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
                                if let avatarUrl = user.avatar_url, !avatarUrl.isEmpty, let url = URL(string: avatarUrl) {
                                    SecureAsyncImage(url: url) { image in
                                        image.resizable().aspectRatio(contentMode: .fill)
                                    } placeholder: {
                                        Circle()
                                            .fill(AppTheme.tertiaryBackground)
                                            .overlay(Text((user.nickname ?? user.email ?? "U").prefix(1).uppercased()).font(.system(size: 18, weight: .semibold)).foregroundColor(.secondary))
                                    }
                                    .frame(width: 52, height: 52)
                                    .clipShape(Circle())
                                } else {
                                    Circle()
                                        .fill(AppTheme.tertiaryBackground)
                                        .frame(width: 52, height: 52)
                                        .overlay(Text((user.nickname ?? user.email ?? "U").prefix(1).uppercased()).font(.system(size: 18, weight: .semibold)).foregroundColor(.secondary))
                                }
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(user.nickname ?? user.email ?? L10n.raw("用户", "User", lang: languageSettings.current))
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundColor(.primary)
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
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                                    .background(AppTheme.accentGreen)
                                    .cornerRadius(10)
                                }
                            }
                            .padding(.vertical, 10)
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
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
                    .background(Color.green)
                    .cornerRadius(10)
                    .padding(.top, 8)
                Spacer()
            }
            .animation(.easeInOut(duration: 0.25), value: viewModel.successMessage)
        }
    }
}

#Preview {
    FriendsView()
        .environmentObject(FriendsViewModel())
        .environmentObject(AppLanguageSettings())
}
