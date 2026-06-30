import SwiftUI

struct CreateGroupView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @EnvironmentObject var authViewModel: AuthViewModel
    var onSuccess: (() -> Void)? = nil
    @StateObject private var friendsVM = FriendsViewModel()
    @State private var groupName = ""
    @State private var selectedUserIds: Set<Int> = []
    @State private var isCreating = false
    @State private var errorMessage: String?

    var body: some View {
        List {
            Section {
                TextField(L10n.raw("群名称", "Group name", lang: languageSettings.current), text: $groupName)
                    .font(.body)
            } header: {
                Text(L10n.raw("群名称", "Group name", lang: languageSettings.current))
            }

            Section {
                if friendsVM.friends.isEmpty {
                    Text(L10n.raw("暂无好友，请先添加好友", "No friends yet", lang: languageSettings.current))
                        .foregroundColor(.secondary)
                } else {
                    ForEach(friendsVM.friends) { friend in
                        let fid = friend.friend_user_id ?? friend.friend_id
                        Button {
                            if selectedUserIds.contains(fid) {
                                selectedUserIds.remove(fid)
                            } else {
                                selectedUserIds.insert(fid)
                            }
                        } label: {
                            HStack {
                                if let url = friend.avatar_url, !url.isEmpty, let u = URL(string: url) {
                                    SecureAsyncImage(url: u) { img in
                                        img.resizable().aspectRatio(contentMode: .fill)
                                    } placeholder: {
                                        Circle().fill(Color.gray.opacity(0.2))
                                    }
                                        .frame(width: 44, height: 44)
                                        .clipShape(Circle())
                                } else {
                                    Image(systemName: "person.circle.fill")
                                        .font(.system(size: 44))
                                        .foregroundColor(.gray)
                                }
                                Text(friend.nickname ?? friend.email ?? "")
                                    .foregroundColor(.primary)
                                Spacer()
                                if selectedUserIds.contains(fid) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundColor(AppTheme.accentGreen)
                                }
                            }
                        }
                    }
                }
            } header: {
                Text(L10n.raw("选择成员", "Select members", lang: languageSettings.current))
            }

            if let err = errorMessage {
                Section {
                    Text(err)
                        .foregroundColor(.red)
                        .font(.caption)
                }
            }

            Section {
                Button {
                    createGroup()
                } label: {
                    HStack {
                        Spacer()
                        if isCreating {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Text(L10n.raw("创建群聊", "Create group", lang: languageSettings.current))
                                .fontWeight(.semibold)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 12)
                    .foregroundColor(.white)
                    .background(canCreate ? AppTheme.accentGreen : Color.gray)
                    .cornerRadius(AppTheme.cornerRadius)
                }
                .disabled(!canCreate || isCreating)
            }
        }
        .navigationTitle(L10n.raw("创建群聊", "Create group", lang: languageSettings.current))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            friendsVM.loadFriends()
        }
    }

    private var canCreate: Bool {
        groupName.trimmingCharacters(in: .whitespaces).count >= 1
    }

    private func createGroup() {
        let name = groupName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        isCreating = true
        errorMessage = nil
        Task {
            do {
                let res = try await APIService.shared.createGroupAsync(name: name, memberIds: Array(selectedUserIds))
                NotificationCenter.default.post(name: NSNotification.Name("SessionUpdated"), object: nil)
                NotificationCenter.default.post(
                    name: NSNotification.Name("OpenChatSession"),
                    object: nil,
                    userInfo: ["sessionId": res.session.id]
                )
                onSuccess?()
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
            isCreating = false
        }
    }
}
