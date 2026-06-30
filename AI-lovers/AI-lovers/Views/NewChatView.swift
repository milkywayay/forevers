import SwiftUI

struct NewChatView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @StateObject private var viewModel = NewChatViewModel()
    @StateObject private var friendsViewModel = FriendsViewModel()
    @State private var searchText = ""
    @State private var selectedChatType: ChatType = .real
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                Picker(L10n.raw("聊天类型", "Chat Type", lang: languageSettings.current), selection: $selectedChatType) {
                    Text(L10n.raw("单聊", "Chat", lang: languageSettings.current)).tag(ChatType.real)
                    Text(L10n.raw("群聊", "Group", lang: languageSettings.current)).tag(ChatType.group)
                    Text(L10n.raw("AI续聊", "AI", lang: languageSettings.current)).tag(ChatType.aiContinue)
                    Text(L10n.raw("虚拟角色", "Virtual", lang: languageSettings.current)).tag(ChatType.virtual)
                }
                .pickerStyle(.segmented)
                .padding()
                
                if selectedChatType == .real {
                    UserSearchView(searchText: $searchText, viewModel: viewModel, friendsViewModel: friendsViewModel)
                } else if selectedChatType == .group {
                    NavigationLink {
                        CreateGroupView(onSuccess: { dismiss() })
                    } label: {
                        HStack {
                            Image(systemName: "person.3.fill")
                                .foregroundColor(AppTheme.accentGreen)
                            Text(L10n.raw("创建群聊", "Create group", lang: languageSettings.current))
                            Spacer()
                            Image(systemName: "chevron.right")
                                .foregroundColor(.secondary)
                        }
                        .padding()
                    }
                    Spacer()
                } else if selectedChatType == .aiContinue {
                    AIContinueChatView(viewModel: viewModel)
                } else {
                    VirtualCharacterListView(viewModel: viewModel)
                }
            }
            .navigationTitle(L10n.raw("新对话", "New Chat", lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(L10n.raw("取消", "Cancel", lang: languageSettings.current)) {
                        dismiss()
                    }
                }
            }
            .onChange(of: viewModel.sessionCreated) { created in
                if created {
                    dismiss()
                }
            }
            .onChange(of: selectedChatType) { newValue in
                if newValue == .real {
                    friendsViewModel.loadFriends()
                    friendsViewModel.loadRequests()
                }
            }
            .onAppear {
                if selectedChatType == .real {
                    friendsViewModel.loadFriends()
                    friendsViewModel.loadRequests()
                }
            }
        }
    }
}

struct UserSearchView: View {
    @Binding var searchText: String
    @ObservedObject var viewModel: NewChatViewModel
    @ObservedObject var friendsViewModel: FriendsViewModel
    @State private var showAddFriendAlert = false
    @State private var selectedUserId: Int? = nil
    @EnvironmentObject var languageSettings: AppLanguageSettings

    private func isFriend(_ user: User) -> Bool {
        friendsViewModel.friends.contains { ($0.friend_user_id ?? $0.friend_id) == user.id }
    }

    private func isOutgoingRequest(_ user: User) -> Bool {
        friendsViewModel.outgoingRequests.contains { $0.friend_id == user.id }
    }

    private func userStatusLabel(_ user: User) -> (text: String, color: Color) {
        if isFriend(user) {
            return (L10n.raw("已是好友，可直接发消息", "Already friends, tap to chat", lang: languageSettings.current), AppTheme.accentGreen)
        }
        if isOutgoingRequest(user) {
            return (L10n.raw("已发送请求，待对方通过", "Request sent, waiting", lang: languageSettings.current), .orange)
        }
        return (L10n.raw("请先添加好友才能开始聊天", "Add friend to chat", lang: languageSettings.current), .secondary)
    }
    
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                TextField(L10n.raw("搜索用户邮箱或昵称", "Search by email or nickname", lang: languageSettings.current), text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.body)
                if !searchText.isEmpty {
                    Button { searchText = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(.secondary) }
                }
            }
            .padding(12)
            .background(Color(.secondarySystemFill))
            .cornerRadius(10)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
                .onChange(of: searchText) { newValue in
                    if newValue.count >= 2 {
                        Task { await viewModel.searchUsers(query: newValue) }
                    } else if newValue.isEmpty {
                        viewModel.users = []
                    }
                }
            
            Group {
                if viewModel.isLoading {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                } else if viewModel.users.isEmpty && !searchText.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "person.crop.circle.badge.questionmark")
                            .font(.system(size: 44))
                            .foregroundColor(.secondary.opacity(0.7))
                        Text(L10n.raw("未找到用户", "No users found", lang: languageSettings.current))
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 40)
                } else {
                    List(viewModel.users) { user in
                        HStack(spacing: 14) {
                            if let avatarUrl = user.avatar_url, !avatarUrl.isEmpty, let url = URL(string: avatarUrl) {
                                SecureAsyncImage(url: url) { image in
                                    image.resizable().aspectRatio(contentMode: .fill)
                                } placeholder: {
                                    Circle()
                                        .fill(AppTheme.tertiaryBackground)
                                        .overlay(Text(user.displayName.prefix(1).uppercased()).font(.system(size: 18, weight: .semibold)).foregroundColor(.secondary))
                                }
                                .frame(width: 52, height: 52)
                                .clipShape(Circle())
                            } else {
                                Circle()
                                    .fill(AppTheme.tertiaryBackground)
                                    .frame(width: 52, height: 52)
                                    .overlay(Text(user.displayName.prefix(1).uppercased()).font(.system(size: 18, weight: .semibold)).foregroundColor(.secondary))
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text(user.displayName)
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(.primary)
                                if let email = user.email {
                                    Text(email)
                                        .font(.system(size: 13))
                                        .foregroundColor(.secondary)
                                }
                                Text(userStatusLabel(user).text)
                                    .font(.system(size: 12))
                                    .foregroundColor(userStatusLabel(user).color)
                            }
                            Spacer()
                            if isFriend(user) {
                                Button(action: {
                                    Task { await viewModel.startChat(with: user.id, type: .real) }
                                }) {
                                    Text(L10n.raw("发消息", "Chat", lang: languageSettings.current))
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 8)
                                        .background(AppTheme.accentGreen)
                                        .cornerRadius(10)
                                }
                                .buttonStyle(.plain)
                                .disabled(viewModel.creatingChatUserId == user.id)
                            } else if isOutgoingRequest(user) {
                                Text(L10n.raw("待通过", "Pending", lang: languageSettings.current))
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(.orange)
                            } else {
                                Button(action: {
                                    selectedUserId = user.id
                                    showAddFriendAlert = true
                                }) {
                                    Text(L10n.raw("添加好友", "Add Friend", lang: languageSettings.current))
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 8)
                                        .background(AppTheme.accentBlue)
                                        .cornerRadius(10)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 10)
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .alert(L10n.raw("提示", "Notice", lang: languageSettings.current), isPresented: $showAddFriendAlert) {
                Button(L10n.raw("发送好友请求", "Send Request", lang: languageSettings.current)) {
                    if let userId = selectedUserId {
                        friendsViewModel.sendFriendRequest(friendId: userId)
                    }
                    showAddFriendAlert = false
                    selectedUserId = nil
                }
                Button(L10n.raw("取消", "Cancel", lang: languageSettings.current), role: .cancel) { selectedUserId = nil }
            } message: {
                Text(L10n.raw("向该用户发送好友请求？", "Send friend request to this user?", lang: languageSettings.current))
            }
            .onAppear {
                friendsViewModel.loadFriends()
                friendsViewModel.loadRequests()
            }
            .overlay(userSearchToastOverlay)
            .alert(L10n.raw("提示", "Notice", lang: languageSettings.current), isPresented: Binding(
                get: { friendsViewModel.errorMessage != nil },
                set: { if !$0 { friendsViewModel.errorMessage = nil } }
            )) {
                Button(L10n.raw("确定", "OK", lang: languageSettings.current)) { friendsViewModel.errorMessage = nil }
            } message: {
                if let msg = friendsViewModel.errorMessage { Text(msg) }
            }
        }
    }

    @ViewBuilder
    private var userSearchToastOverlay: some View {
        if let msg = friendsViewModel.successMessage {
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
            .animation(.easeInOut(duration: 0.25), value: friendsViewModel.successMessage)
        } else {
            EmptyView()
        }
    }
}

struct AIContinueChatView: View {
    @ObservedObject var viewModel: NewChatViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    
    var body: some View {
        Text(L10n.raw("选择要续聊的会话", "Select session to continue", lang: languageSettings.current))
            .foregroundColor(.gray)
            .padding()
    }
}

struct VirtualCharacterListView: View {
    @ObservedObject var viewModel: NewChatViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    
    var body: some View {
        Text(L10n.raw("选择虚拟角色", "Select virtual character", lang: languageSettings.current))
            .foregroundColor(.gray)
            .padding()
    }
}

#Preview {
    NewChatView()
}
