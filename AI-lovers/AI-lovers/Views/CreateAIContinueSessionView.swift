import SwiftUI

/// 选择一个好友，创建/进入「AI续聊（模仿好友聊天风格）」会话
struct CreateAIContinueSessionView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @StateObject private var friendsViewModel = FriendsViewModel()

    let onCreated: (ChatSession) -> Void

    @State private var isCreating = false
    @State private var creatingFriendId: Int?
    @State private var localError: String?

    var body: some View {
        NavigationView {
            Group {
                if friendsViewModel.friends.isEmpty && friendsViewModel.isLoading {
                    ProgressView(L10n.raw("加载好友中...", "Loading friends...", lang: languageSettings.current))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if friendsViewModel.friends.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "person.2")
                            .font(.system(size: 44))
                            .foregroundColor(.gray.opacity(0.6))
                        Text(L10n.raw("暂无好友", "No friends yet", lang: languageSettings.current))
                            .foregroundColor(.gray)
                        Text(L10n.raw("请先在「我的-好友管理」添加好友", "Please add friends in \"Me - Friends\" first", lang: languageSettings.current))
                            .font(.caption)
                            .foregroundColor(.gray.opacity(0.8))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(friendsViewModel.friends) { f in
                            Button {
                                let friendId = f.friend_user_id ?? f.friend_id
                                Task { await createContinueSession(friendId: friendId) }
                            } label: {
                                HStack(spacing: 12) {
                                    if let avatar = f.avatar_url, !avatar.isEmpty, let url = URL(string: avatar) {
                                        SecureAsyncImage(url: url) { image in
                                            image.resizable()
                                        } placeholder: {
                                            Image(systemName: "person.circle.fill")
                                                .foregroundColor(.gray)
                                        }
                                        .frame(width: 40, height: 40)
                                        .clipShape(Circle())
                                    } else {
                                        Image(systemName: "person.circle.fill")
                                            .font(.system(size: 40))
                                            .foregroundColor(.gray)
                                    }

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(f.nickname ?? f.email ?? L10n.raw("用户", "User", lang: languageSettings.current))
                                            .font(.headline)
                                        if let email = f.email {
                                            Text(email)
                                                .font(.caption)
                                                .foregroundColor(.secondary)
                                        }
                                    }

                                    Spacer()

                                    if isCreating && creatingFriendId == (f.friend_user_id ?? f.friend_id) {
                                        ProgressView()
                                    } else {
                                        Image(systemName: "chevron.right")
                                            .font(.caption)
                                            .foregroundColor(Color(.systemGray3))
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(isCreating)
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle(L10n.raw("选择好友（续聊）", "Select Friend (Continue)", lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(L10n.raw("关闭", "Close", lang: languageSettings.current)) { dismiss() }
                }
            }
            .onAppear {
                friendsViewModel.loadFriends()
            }
            .alert(L10n.raw("创建失败", "Creation Failed", lang: languageSettings.current), isPresented: Binding(get: { localError != nil }, set: { _ in localError = nil })) {
                Button(L10n.raw("知道了", "OK", lang: languageSettings.current), role: .cancel) {}
            } message: {
                Text(localError ?? "")
            }
        }
    }

    private func createContinueSession(friendId: Int) async {
        isCreating = true
        creatingFriendId = friendId
        localError = nil
        defer {
            isCreating = false
            creatingFriendId = nil
        }

        do {
            let resp = try await APIService.shared.createChatSessionAsync(chatType: .aiContinue, targetUserId: friendId)
            onCreated(resp.session)
            dismiss()
        } catch {
            localError = error.localizedDescription
        }
    }
}

