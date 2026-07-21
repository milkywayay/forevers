import SwiftUI

private struct FriendAudienceGroup: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    var userIds: [Int]
    var createdAt: Date
}

private enum FriendAudienceGroupStore {
    private static let key = "moment_friend_audience_groups"

    private static func scopedKey(userId: Int?) -> String {
        guard let userId, userId > 0 else { return "guest" }
        return String(userId)
    }

    private static func loadAll() -> [String: [FriendAudienceGroup]] {
        guard
            let data = UserDefaults.standard.data(forKey: key),
            let decoded = try? JSONDecoder().decode([String: [FriendAudienceGroup]].self, from: data)
        else {
            return [:]
        }
        return decoded
    }

    private static func saveAll(_ value: [String: [FriendAudienceGroup]]) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    static func groups(for userId: Int?) -> [FriendAudienceGroup] {
        loadAll()[scopedKey(userId: userId)] ?? []
    }

    static func saveGroup(name: String, userIds: [Int], for userId: Int?) {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedIds = Array(Set(userIds)).sorted()
        guard !trimmedName.isEmpty, !normalizedIds.isEmpty else { return }

        var all = loadAll()
        let key = scopedKey(userId: userId)
        var groups = all[key] ?? []

        if let index = groups.firstIndex(where: { $0.name == trimmedName }) {
            groups[index].userIds = normalizedIds
        } else {
            groups.insert(
                FriendAudienceGroup(id: UUID(), name: trimmedName, userIds: normalizedIds, createdAt: Date()),
                at: 0
            )
        }

        all[key] = groups
        saveAll(all)
    }

    static func deleteGroup(id: UUID, for userId: Int?) {
        var all = loadAll()
        let key = scopedKey(userId: userId)
        all[key] = (all[key] ?? []).filter { $0.id != id }
        saveAll(all)
    }
}

/// 通用好友多选：用于「不给谁看」等场景
struct FriendMultiSelectView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var languageSettings: AppLanguageSettings
    @ObservedObject var friendsViewModel: FriendsViewModel

    @Binding var selectedUserIds: Set<Int>
    var title: String? = nil
    var confirmTitle: String? = nil
    var allowsEmpty: Bool = false

    @State private var searchText = ""
    @State private var savedGroups: [FriendAudienceGroup] = []
    @State private var showSaveGroupSheet = false
    @State private var newGroupName = ""

    var body: some View {
        List {
            Section {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.secondary)
                    TextField(
                        L10n.raw("搜索好友昵称或邮箱", "Search friends by name or email", lang: languageSettings.current),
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
            }

            if !savedGroups.isEmpty {
                Section(L10n.raw("已保存分组", "Saved groups", lang: languageSettings.current)) {
                    ForEach(savedGroups) { group in
                        Button {
                            selectedUserIds = Set(group.userIds)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "person.3.sequence.fill")
                                    .foregroundColor(AppTheme.accentGreen)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(group.name)
                                        .foregroundColor(.primary)
                                    Text(
                                        L10n.raw(
                                            "\(group.userIds.count) 位好友",
                                            "\(group.userIds.count) friends",
                                            lang: languageSettings.current
                                        )
                                    )
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                }
                                Spacer()
                                if Set(group.userIds) == selectedUserIds {
                                    Image(systemName: "checkmark")
                                        .foregroundColor(AppTheme.accentGreen)
                                }
                            }
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                FriendAudienceGroupStore.deleteGroup(
                                    id: group.id,
                                    for: CurrentUserManager.shared.currentUserId
                                )
                                reloadGroups()
                            } label: {
                                Label(L10n.raw("删除", "Delete", lang: languageSettings.current), systemImage: "trash")
                            }
                        }
                    }
                }
            }

            Section {
                Button {
                    newGroupName = ""
                    showSaveGroupSheet = true
                } label: {
                    Label(
                        L10n.raw("将当前选择保存为分组", "Save current selection as group", lang: languageSettings.current),
                        systemImage: "square.and.arrow.down"
                    )
                }
                .disabled(selectedUserIds.isEmpty)
            }

            Section {
                if filteredFriends.isEmpty {
                    Text(
                        friendsViewModel.friends.isEmpty
                        ? L10n.raw("暂无好友", "No friends yet", lang: languageSettings.current)
                        : L10n.raw("没有匹配的好友", "No matching friends", lang: languageSettings.current)
                    )
                    .foregroundColor(.secondary)
                } else {
                    ForEach(filteredFriends) { friend in
                        let fid = friend.peerUserId
                        Button {
                            if selectedUserIds.contains(fid) {
                                selectedUserIds.remove(fid)
                            } else {
                                selectedUserIds.insert(fid)
                            }
                        } label: {
                            HStack(spacing: 12) {
                                avatar(for: friend)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(friend.nickname ?? friend.email ?? L10n.userFallback)
                                        .foregroundColor(.primary)
                                    if let email = friend.email, !(friend.nickname ?? "").isEmpty {
                                        Text(email)
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                }
                                Spacer()
                                Image(systemName: selectedUserIds.contains(fid) ? "checkmark.circle.fill" : "circle")
                                    .foregroundColor(selectedUserIds.contains(fid) ? AppTheme.accentGreen : .secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(title ?? L10n.raw("选择好友", "Select friends", lang: languageSettings.current))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(L10n.raw("取消", "Cancel", lang: languageSettings.current)) { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(confirmTitle ?? L10n.raw("完成", "Done", lang: languageSettings.current)) {
                    dismiss()
                }
                .disabled(!allowsEmpty && selectedUserIds.isEmpty)
            }
        }
        .onAppear {
            if friendsViewModel.friends.isEmpty {
                friendsViewModel.loadFriends()
            }
            reloadGroups()
        }
        .sheet(isPresented: $showSaveGroupSheet) {
            NavigationStack {
                Form {
                    Section {
                        TextField(
                            L10n.raw("分组名称", "Group name", lang: languageSettings.current),
                            text: $newGroupName
                        )
                    } footer: {
                        Text(
                            L10n.raw(
                                "同名分组会直接更新为当前选中的好友。",
                                "If a group with the same name exists, it will be updated with the current selection.",
                                lang: languageSettings.current
                            )
                        )
                    }
                }
                .navigationTitle(L10n.raw("保存分组", "Save group", lang: languageSettings.current))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(L10n.raw("取消", "Cancel", lang: languageSettings.current)) {
                            showSaveGroupSheet = false
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(L10n.raw("保存", "Save", lang: languageSettings.current)) {
                            FriendAudienceGroupStore.saveGroup(
                                name: newGroupName,
                                userIds: Array(selectedUserIds),
                                for: CurrentUserManager.shared.currentUserId
                            )
                            reloadGroups()
                            showSaveGroupSheet = false
                        }
                        .disabled(newGroupName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selectedUserIds.isEmpty)
                    }
                }
            }
        }
    }

    private var filteredFriends: [Friendship] {
        let keyword = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !keyword.isEmpty else { return friendsViewModel.friends }
        return friendsViewModel.friends.filter { friend in
            let nickname = (friend.nickname ?? "").lowercased()
            let email = (friend.email ?? "").lowercased()
            return nickname.contains(keyword) || email.contains(keyword)
        }
    }

    private func reloadGroups() {
        savedGroups = FriendAudienceGroupStore.groups(for: CurrentUserManager.shared.currentUserId)
    }

    @ViewBuilder
    private func avatar(for friend: Friendship) -> some View {
        if let url = friend.avatar_url, !url.isEmpty, let u = URL(string: url) {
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
    }
}

/// 可见范围选择列表（微信式）
struct MomentPrivacyPickerView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var languageSettings: AppLanguageSettings
    @ObservedObject var friendsViewModel: FriendsViewModel

    @Binding var visibility: MomentVisibility
    @Binding var exceptedUserIds: Set<Int>
    var onConfirm: (() -> Void)? = nil

    @State private var showFriendPicker = false

    var body: some View {
        List {
            Section {
                ForEach(MomentVisibility.selectableCases) { option in
                    Button {
                        visibility = option
                        if option == .friendsExcept {
                            showFriendPicker = true
                        } else {
                            exceptedUserIds.removeAll()
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: option.systemImage)
                                .frame(width: 24)
                                .foregroundColor(AppTheme.accentGreen)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(option.label(lang: languageSettings.current))
                                    .foregroundColor(.primary)
                                if option == .friendsExcept && !exceptedUserIds.isEmpty {
                                    Text(L10n.raw(
                                        "已选择 \(exceptedUserIds.count) 位好友",
                                        "\(exceptedUserIds.count) friends selected",
                                        lang: languageSettings.current
                                    ))
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                }
                            }
                            Spacer()
                            if visibility == option {
                                Image(systemName: "checkmark")
                                    .foregroundColor(AppTheme.accentGreen)
                            }
                        }
                    }
                }
            } footer: {
                Text(footerText)
                    .font(.caption)
            }

            if visibility == .friendsExcept {
                Section {
                    Button {
                        showFriendPicker = true
                    } label: {
                        HStack {
                            Text(L10n.raw("选择不给看的好友", "Choose friends to hide from", lang: languageSettings.current))
                            Spacer()
                            Text("\(exceptedUserIds.count)")
                                .foregroundColor(.secondary)
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle(L10n.raw("谁可以看", "Who can see", lang: languageSettings.current))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(L10n.raw("完成", "Done", lang: languageSettings.current)) {
                    onConfirm?()
                    dismiss()
                }
                .disabled(visibility == .friendsExcept && exceptedUserIds.isEmpty)
            }
        }
        .sheet(isPresented: $showFriendPicker) {
            NavigationStack {
                FriendMultiSelectView(
                    friendsViewModel: friendsViewModel,
                    selectedUserIds: $exceptedUserIds,
                    title: L10n.raw("不给谁看", "Hide from", lang: languageSettings.current)
                )
                .environmentObject(languageSettings)
            }
        }
    }

    private var footerText: String {
        switch visibility {
        case .public:
            return L10n.raw("所有人可见（已拉黑除外）", "Visible to everyone except blocked users", lang: languageSettings.current)
        case .friends:
            return L10n.raw("仅互相为好友的人可见", "Only mutual friends can see", lang: languageSettings.current)
        case .private:
            return L10n.raw("仅自己可见", "Only you can see this", lang: languageSettings.current)
        case .friendsExcept:
            return L10n.raw("好友可见，但排除所选好友", "Friends can see, except selected ones", lang: languageSettings.current)
        }
    }
}

/// 已发布动态的隐私编辑 + 删除
struct MomentManageSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var languageSettings: AppLanguageSettings
    @ObservedObject var friendsViewModel: FriendsViewModel
    @ObservedObject var momentsViewModel: MomentsViewModel

    let moment: Moment
    var onDeleted: (() -> Void)? = nil

    @State private var visibility: MomentVisibility
    @State private var exceptedUserIds: Set<Int>
    @State private var showPrivacyPicker = false
    @State private var showDeleteConfirm = false
    @State private var isSaving = false

    init(
        moment: Moment,
        friendsViewModel: FriendsViewModel,
        momentsViewModel: MomentsViewModel,
        onDeleted: (() -> Void)? = nil
    ) {
        self.moment = moment
        self.friendsViewModel = friendsViewModel
        self.momentsViewModel = momentsViewModel
        self.onDeleted = onDeleted
        _visibility = State(initialValue: moment.resolvedVisibility)
        _exceptedUserIds = State(initialValue: Set(moment.excepted_user_ids ?? []))
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        showPrivacyPicker = true
                    } label: {
                        HStack {
                            Label(
                                L10n.raw("可见范围", "Visibility", lang: languageSettings.current),
                                systemImage: visibility.systemImage
                            )
                            Spacer()
                            Text(visibilitySummary)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }

                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Label(
                            L10n.raw("删除动态", "Delete post", lang: languageSettings.current),
                            systemImage: "trash"
                        )
                    }
                }

                if let err = momentsViewModel.errorMessage {
                    Section {
                        Text(err)
                            .font(.caption)
                            .foregroundColor(.red)
                    }
                }
            }
            .navigationTitle(L10n.raw("管理动态", "Manage post", lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.raw("关闭", "Close", lang: languageSettings.current)) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button(L10n.raw("保存", "Save", lang: languageSettings.current)) {
                            Task { await savePrivacy() }
                        }
                        .disabled(visibility == .friendsExcept && exceptedUserIds.isEmpty)
                    }
                }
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
            .alert(
                L10n.raw("确认删除？", "Delete this post?", lang: languageSettings.current),
                isPresented: $showDeleteConfirm
            ) {
                Button(L10n.raw("取消", "Cancel", lang: languageSettings.current), role: .cancel) {}
                Button(L10n.raw("删除", "Delete", lang: languageSettings.current), role: .destructive) {
                    Task {
                        let ok = await momentsViewModel.deleteMoment(momentId: moment.id)
                        if ok {
                            onDeleted?()
                            dismiss()
                        }
                    }
                }
            } message: {
                Text(L10n.raw("删除后不可恢复", "This cannot be undone", lang: languageSettings.current))
            }
        }
    }

    private var visibilitySummary: String {
        if visibility == .friendsExcept {
            return L10n.raw(
                "不给 \(exceptedUserIds.count) 人看",
                "Hidden from \(exceptedUserIds.count)",
                lang: languageSettings.current
            )
        }
        return visibility.label(lang: languageSettings.current)
    }

    private func savePrivacy() async {
        isSaving = true
        let ok = await momentsViewModel.updateMomentPrivacy(
            momentId: moment.id,
            visibility: visibility,
            exceptedUserIds: Array(exceptedUserIds)
        )
        isSaving = false
        if ok { dismiss() }
    }
}
