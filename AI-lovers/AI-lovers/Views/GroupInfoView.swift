import SwiftUI

struct GroupInfoView: View {
    let session: ChatSession
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @State private var groupInfo: GroupInfoResponse?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var showLeaveAlert = false
    @State private var isLeaving = false
    @State private var memberToRemove: GroupMemberInfo?
    @State private var showRemoveAlert = false
    @State private var isRemoving = false
    @State private var showInviteSheet = false

    private var themeColor: Color {
        Color(hex: authViewModel.currentUser?.theme_color ?? "#07C160")
    }

    var body: some View {
        Group {
            if isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let info = groupInfo {
                List {
                    Section {
                        HStack(spacing: 16) {
                            if let url = info.group.avatar_url, !url.isEmpty, let u = URL(string: url) {
                                SecureAsyncImage(url: u) { img in
                                    img.resizable().aspectRatio(contentMode: .fill)
                                } placeholder: {
                                    groupPlaceholder
                                }
                                .frame(width: 64, height: 64)
                                .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius, style: .continuous))
                            } else {
                                groupPlaceholder
                                    .frame(width: 64, height: 64)
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text(info.group.name)
                                    .font(AppTheme.Typography.title3)
                                Text(L10n.raw("\(info.members.count) 人", "\(info.members.count) members", lang: languageSettings.current))
                                    .font(AppTheme.Typography.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 8)
                    }

                    Section(L10n.raw("群成员", "Members", lang: languageSettings.current)) {
                        if canInviteMembers(in: info) {
                            Button {
                                showInviteSheet = true
                            } label: {
                                Label(L10n.raw("邀请成员", "Invite members", lang: languageSettings.current), systemImage: "person.badge.plus")
                            }
                        }
                        ForEach(info.members, id: \.user_id) { m in
                            HStack(spacing: 12) {
                                if let url = m.avatar_url, !url.isEmpty, let u = URL(string: url) {
                                    SecureAsyncImage(url: u) { img in
                                        img.resizable().aspectRatio(contentMode: .fill)
                                    } placeholder: {
                                        Circle().fill(Color.gray.opacity(0.2))
                                    }
                                    .frame(width: 40, height: 40)
                                    .clipShape(Circle())
                                } else {
                                    Image(systemName: "person.circle.fill")
                                        .font(.system(size: 40))
                                        .foregroundColor(.gray)
                                }
                                Text(m.nickname ?? "\(m.user_id)")
                                    .font(.body)
                                if m.user_id == authViewModel.currentUser?.id {
                                    Text(L10n.raw("我", "Me", lang: languageSettings.current))
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                Text(roleLabel(m.role))
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                if canRemove(member: m, in: info) {
                                    Button(role: .destructive) {
                                        memberToRemove = m
                                        showRemoveAlert = true
                                    } label: {
                                        Text(L10n.raw("移出", "Remove", lang: languageSettings.current))
                                            .font(.caption)
                                    }
                                    .buttonStyle(.borderless)
                                }
                            }
                        }
                    }

                    Section {
                        Button(role: .destructive) {
                            showLeaveAlert = true
                        } label: {
                            HStack {
                                Spacer()
                                Text(L10n.raw("退出群聊", "Leave group", lang: languageSettings.current))
                                Spacer()
                            }
                            .padding(.vertical, 8)
                        }
                        .disabled(isLeaving)
                    }
                }
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 48))
                        .foregroundColor(.secondary)
                    Text(L10n.raw("加载失败", "Load failed", lang: languageSettings.current))
                        .font(.headline)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle(L10n.raw("群聊信息", "Group info", lang: languageSettings.current))
        .navigationBarTitleDisplayMode(.inline)
        .alert(L10n.raw("退出群聊", "Leave group", lang: languageSettings.current), isPresented: $showLeaveAlert) {
            Button(L10n.t(.cancel, lang: languageSettings.current), role: .cancel) {}
            Button(L10n.raw("退出", "Leave", lang: languageSettings.current), role: .destructive) {
                leaveGroup()
            }
        } message: {
            Text(L10n.raw("确定退出该群聊？", "Leave this group?", lang: languageSettings.current))
        }
        .alert(L10n.raw("移出成员", "Remove member", lang: languageSettings.current), isPresented: $showRemoveAlert) {
            Button(L10n.t(.cancel, lang: languageSettings.current), role: .cancel) {}
            Button(L10n.raw("移出", "Remove", lang: languageSettings.current), role: .destructive) {
                removeMember()
            }
        } message: {
            if let m = memberToRemove {
                Text(L10n.raw("确定将 \(m.nickname ?? "\(m.user_id)") 移出群聊？", "Remove \(m.nickname ?? "\(m.user_id)") from the group?", lang: languageSettings.current))
            }
        }
        .onAppear {
            loadGroup()
        }
        .sheet(isPresented: $showInviteSheet) {
            if let gid = session.group_id, let info = groupInfo {
                InviteGroupMembersView(
                    groupId: gid,
                    existingMemberIds: Set(info.members.map(\.user_id))
                ) {
                    loadGroup()
                    NotificationCenter.default.post(name: NSNotification.Name("SessionUpdated"), object: nil)
                }
                .environmentObject(languageSettings)
            }
        }
        .alert(L10n.raw("提示", "Notice", lang: languageSettings.current), isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button(L10n.raw("确定", "OK", lang: languageSettings.current)) { errorMessage = nil }
        } message: {
            if let msg = errorMessage { Text(msg) }
        }
    }

    private var groupPlaceholder: some View {
        RoundedRectangle(cornerRadius: AppTheme.cornerRadius, style: .continuous)
            .fill(themeColor.opacity(0.2))
            .overlay(
                Image(systemName: "person.3.fill")
                    .font(.title)
                    .foregroundColor(themeColor)
            )
    }

    private func roleLabel(_ role: String) -> String {
        switch role {
        case "owner": return L10n.raw("群主", "Owner", lang: languageSettings.current)
        case "admin": return L10n.raw("管理员", "Admin", lang: languageSettings.current)
        default: return ""
        }
    }

    private func canInviteMembers(in info: GroupInfoResponse) -> Bool {
        guard let myId = authViewModel.currentUser?.id else { return false }
        guard let myMember = info.members.first(where: { $0.user_id == myId }) else { return false }
        return myMember.role == "owner" || myMember.role == "admin"
    }

    private func canRemove(member: GroupMemberInfo, in info: GroupInfoResponse) -> Bool {
        guard let myId = authViewModel.currentUser?.id else { return false }
        guard member.user_id != myId, member.role != "owner" else { return false }
        guard let myMember = info.members.first(where: { $0.user_id == myId }) else { return false }
        if myMember.role == "owner" { return true }
        if myMember.role == "admin" && member.role == "member" { return true }
        return false
    }

    private func loadGroup() {
        guard let gid = session.group_id else { return }
        Task {
            do {
                groupInfo = try await APIService.shared.getGroupAsync(groupId: gid)
            } catch {
                errorMessage = error.localizedDescription
            }
            isLoading = false
        }
    }

    private func leaveGroup() {
        guard let gid = session.group_id, let uid = authViewModel.currentUser?.id else { return }
        isLeaving = true
        Task {
            do {
                _ = try await APIService.shared.leaveGroupAsync(groupId: gid, userId: uid)
                NotificationCenter.default.post(name: NSNotification.Name("SessionUpdated"), object: nil)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
            isLeaving = false
        }
    }

    private func removeMember() {
        guard let gid = session.group_id, let target = memberToRemove else { return }
        isRemoving = true
        Task {
            do {
                _ = try await APIService.shared.leaveGroupAsync(groupId: gid, userId: target.user_id)
                memberToRemove = nil
                loadGroup()
            } catch {
                errorMessage = error.localizedDescription
            }
            isRemoving = false
        }
    }
}
