import SwiftUI

struct InviteGroupMembersView: View {
    let groupId: Int
    let existingMemberIds: Set<Int>
    var onSuccess: () -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @StateObject private var friendsVM = FriendsViewModel()
    @State private var selectedUserIds: Set<Int> = []
    @State private var isInviting = false
    @State private var errorMessage: String?

    private var inviteableFriends: [Friendship] {
        friendsVM.friends.filter { friend in
            let fid = friend.friend_user_id ?? friend.friend_id
            return !existingMemberIds.contains(fid)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if inviteableFriends.isEmpty {
                    Text(L10n.raw("没有可邀请的好友", "No friends to invite", lang: languageSettings.current))
                        .foregroundColor(.secondary)
                } else {
                    ForEach(inviteableFriends) { friend in
                        let fid = friend.friend_user_id ?? friend.friend_id
                        Button {
                            if selectedUserIds.contains(fid) {
                                selectedUserIds.remove(fid)
                            } else {
                                selectedUserIds.insert(fid)
                            }
                        } label: {
                            HStack {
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

                if let err = errorMessage {
                    Text(err)
                        .font(.caption)
                        .foregroundColor(.red)
                }
            }
            .navigationTitle(L10n.raw("邀请成员", "Invite members", lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.t(.cancel, lang: languageSettings.current)) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.raw("邀请", "Invite", lang: languageSettings.current)) {
                        invite()
                    }
                    .disabled(selectedUserIds.isEmpty || isInviting)
                }
            }
            .onAppear { friendsVM.loadFriends() }
        }
    }

    private func invite() {
        guard !selectedUserIds.isEmpty else { return }
        isInviting = true
        errorMessage = nil
        Task {
            do {
                _ = try await APIService.shared.inviteGroupMembersAsync(
                    groupId: groupId,
                    memberIds: Array(selectedUserIds)
                )
                onSuccess()
                dismiss()
            } catch {
                errorMessage = L10n.err("邀请失败：", "Invite failed: ", error: error)
            }
            isInviting = false
        }
    }
}
