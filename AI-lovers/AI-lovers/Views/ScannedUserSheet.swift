import SwiftUI

struct ScannedUserSheet: View {
    let userId: Int
    @ObservedObject var friendsViewModel: FriendsViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @Environment(\.dismiss) private var dismiss

    @State private var user: User?
    @State private var isLoading = true
    @State private var errorMessage: String?

    private var isSelf: Bool {
        authViewModel.currentUser?.id == userId
    }

    private func isFriend(_ user: User) -> Bool {
        friendsViewModel.friends.contains { ($0.friend_user_id ?? $0.friend_id) == user.id }
    }

    private func isOutgoingRequest(_ user: User) -> Bool {
        friendsViewModel.outgoingRequests.contains { $0.friend_id == user.id }
    }

    var body: some View {
        NavigationView {
            Group {
                if isSelf {
                    VStack(spacing: 16) {
                        Image(systemName: "qrcode")
                            .font(.system(size: 52))
                            .foregroundColor(.secondary)
                        Text(L10n.raw("这是你自己的二维码", "This is your own QR code", lang: languageSettings.current))
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if isLoading {
                    ProgressView(L10n.t(.loading, lang: languageSettings.current))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let user {
                    VStack(spacing: 24) {
                        if let avatarUrl = user.avatar_url, !avatarUrl.isEmpty, let url = URL(string: avatarUrl) {
                            SecureAsyncImage(url: url) { image in
                                image.resizable().aspectRatio(contentMode: .fill)
                            } placeholder: {
                                Circle().fill(Color.gray.opacity(0.2))
                            }
                            .frame(width: 88, height: 88)
                            .clipShape(Circle())
                        } else {
                            Circle()
                                .fill(AppTheme.accentGreen.opacity(0.2))
                                .frame(width: 88, height: 88)
                                .overlay(
                                    Text(user.displayName.prefix(1).uppercased())
                                        .font(.title.bold())
                                        .foregroundColor(AppTheme.accentGreen)
                                )
                        }

                        VStack(spacing: 6) {
                            Text(user.displayName)
                                .font(.title3.bold())
                            Text("ID: \(user.id)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }

                        if isFriend(user) {
                            Label(
                                L10n.raw("已是好友", "Already friends", lang: languageSettings.current),
                                systemImage: "checkmark.circle.fill"
                            )
                            .foregroundColor(AppTheme.accentGreen)
                        } else if isOutgoingRequest(user) {
                            Label(
                                L10n.raw("已发送请求，待对方通过", "Request sent", lang: languageSettings.current),
                                systemImage: "clock.fill"
                            )
                            .foregroundColor(.orange)
                        } else {
                            Button {
                                friendsViewModel.sendFriendRequest(friendId: user.id)
                            } label: {
                                Text(L10n.raw("添加好友", "Add Friend", lang: languageSettings.current))
                                    .font(.headline)
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(AppTheme.accentGreen)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .padding(.horizontal, 24)
                        }

                        Spacer()
                    }
                    .padding(.top, 32)
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "person.crop.circle.badge.questionmark")
                            .font(.system(size: 48))
                            .foregroundColor(.secondary)
                        Text(errorMessage ?? L10n.raw("用户不存在", "User not found", lang: languageSettings.current))
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .navigationTitle(L10n.raw("扫码结果", "Scan Result", lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L10n.raw("完成", "Done", lang: languageSettings.current)) {
                        dismiss()
                    }
                }
            }
            .task {
                await loadUser()
            }
        }
    }

    @MainActor
    private func loadUser() async {
        guard !isSelf else {
            isLoading = false
            return
        }
        isLoading = true
        errorMessage = nil
        do {
            let response = try await APIService.shared.getUserByIdAsync(userId: userId)
            user = response.user
        } catch {
            errorMessage = L10n.err("加载失败：", "Failed to load: ", error: error)
        }
        isLoading = false
    }
}
