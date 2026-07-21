import SwiftUI

struct ChatUserInfoView: View {
    let session: ChatSession

    private var fallbackUser: User? {
        guard let targetUserId = session.target_user_id else { return nil }
        guard session.target_nickname != nil || session.target_avatar != nil else { return nil }
        return User(
            id: targetUserId,
            email: nil,
            nickname: session.target_nickname,
            avatar_url: session.target_avatar,
            theme_color: nil,
            chat_background: nil,
            chat_background_opacity: nil,
            created_at: nil
        )
    }

    var body: some View {
        Group {
            if session.chatType == .virtual {
                VirtualCharacterProfileSheet(session: session)
            } else if let userId = session.target_user_id {
                OtherUserProfileSheet(userId: userId, fallbackUser: fallbackUser)
            } else {
                OtherUserProfileUnavailableView()
            }
        }
    }
}

/// 虚拟角色资料：布局与真人 `OtherUserProfileContent` 对齐（渐变 Hero + 信息卡片）
struct VirtualCharacterProfileSheet: View {
    let session: ChatSession
    var characterIdOverride: Int? = nil

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var authViewModel: AuthViewModel
    @EnvironmentObject private var languageSettings: AppLanguageSettings
    @State private var character: VirtualCharacter?
    @State private var isLoading = true
    @State private var showEdit = false
    @State private var memories: [CharacterMemory] = []
    @State private var proactive = ProactiveSettings()
    @State private var affinity: AffinityInfo?
    @State private var autoSpeak = false
    @State private var settingsError: String?

    private var characterId: Int? {
        characterIdOverride ?? session.virtual_character_id ?? character?.id
    }

    private var accentColor: Color {
        Color(hex: authViewModel.currentUser?.theme_color ?? "#07C160")
    }

    private var displayName: String {
        character?.name
            ?? session.virtual_character_name
            ?? session.title
            ?? L10n.raw("聊天对象", "Contact", lang: languageSettings.current)
    }

    private var avatarURL: String? {
        let raw = character?.avatar_url ?? session.virtual_character_avatar ?? session.displayAvatar
        guard let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return raw
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                if isLoading && character == nil && avatarURL == nil {
                    ProgressView(L10n.t(.loading, lang: languageSettings.current))
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 0) {
                            profileHero
                            mainCard
                                .padding(.horizontal, AppTheme.padding)
                                .padding(.top, -36)
                            settingsSections
                                .padding(.horizontal, AppTheme.padding)
                                .padding(.top, 16)
                            memoriesSection
                                .padding(.horizontal, AppTheme.padding)
                                .padding(.top, 16)
                            Spacer(minLength: 28)
                        }
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(L10n.raw("个人资料", "Profile", lang: languageSettings.current))
                        .font(AppTheme.Typography.headline)
                }
                ToolbarItem(placement: .topBarLeading) {
                    if characterId != nil {
                        Button {
                            showEdit = true
                        } label: {
                            Text(L10n.raw("编辑", "Edit", lang: languageSettings.current))
                        }
                        .foregroundColor(accentColor)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.raw("完成", "Done", lang: languageSettings.current)) {
                        dismiss()
                    }
                    .font(AppTheme.Typography.headline)
                    .foregroundColor(accentColor)
                }
            }
            .sheet(isPresented: $showEdit) {
                if let id = characterId {
                    EditVirtualCharacterView(
                        characterId: id,
                        initialName: character?.name ?? displayName,
                        initialPersonality: character?.personality ?? "",
                        initialBackground: character?.background_story ?? "",
                        initialAvatarURL: character?.avatar_url ?? "",
                        themeColor: accentColor
                    ) { updated in
                        character = updated
                    }
                    .environmentObject(languageSettings)
                }
            }
            .alert(
                L10n.raw("提示", "Notice", lang: languageSettings.current),
                isPresented: Binding(
                    get: { settingsError != nil },
                    set: { if !$0 { settingsError = nil } }
                )
            ) {
                Button(L10n.raw("好的", "OK", lang: languageSettings.current)) { settingsError = nil }
            } message: {
                Text(settingsError ?? "")
            }
            .task { await loadAll() }
        }
    }

    private var profileHero: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(
                colors: [
                    accentColor.opacity(0.92),
                    accentColor.opacity(0.55),
                    AppTheme.background.opacity(0.1)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .frame(height: 210)
            .overlay {
                Circle()
                    .fill(Color.white.opacity(0.12))
                    .frame(width: 180, height: 180)
                    .offset(x: 120, y: -30)
                Circle()
                    .fill(Color.white.opacity(0.08))
                    .frame(width: 120, height: 120)
                    .offset(x: -110, y: 20)
            }

            VStack(spacing: 14) {
                PreviewableAvatar(urlString: avatarURL) {
                    Group {
                        if let urlString = avatarURL, let url = URL(string: urlString) {
                            SecureAsyncImage(url: url) { image in
                                image.resizable().scaledToFill()
                            } placeholder: {
                                avatarPlaceholder
                            }
                        } else {
                            avatarPlaceholder
                        }
                    }
                    .frame(width: 96, height: 96)
                    .clipShape(Circle())
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.95), lineWidth: 3))
                    .shadow(color: .black.opacity(0.18), radius: 16, y: 8)
                }

                Text(displayName)
                    .font(AppTheme.Typography.title2)
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.12), radius: 4, y: 2)

                if let affinity {
                    Text(L10n.raw("亲密度 Lv.\(affinity.level)", "Affinity Lv.\(affinity.level)", lang: languageSettings.current))
                        .font(AppTheme.Typography.caption)
                        .foregroundColor(.white.opacity(0.92))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.white.opacity(0.2)))
                }
            }
            .padding(.bottom, 52)
        }
    }

    private var avatarPlaceholder: some View {
        Circle()
            .fill(
                LinearGradient(
                    colors: [accentColor, accentColor.opacity(0.75)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay {
                Text(displayName.prefix(1).uppercased())
                    .font(.system(size: 36, weight: .bold))
                    .foregroundColor(.white)
            }
    }

    private var mainCard: some View {
        VStack(spacing: AppTheme.spacingS) {
            Button {
                dismiss()
            } label: {
                Text(L10n.raw("发消息", "Message", lang: languageSettings.current))
                    .font(AppTheme.Typography.headline)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(
                        RoundedRectangle(cornerRadius: AppTheme.cornerRadiusL, style: .continuous)
                            .fill(accentColor)
                    )
            }
            .buttonStyle(.plain)

            VStack(spacing: 0) {
                profileInfoRow(
                    icon: "textformat",
                    title: L10n.raw("昵称", "Nickname", lang: languageSettings.current),
                    value: displayName
                )

                if let personality = nonEmpty(character?.personality) {
                    rowDivider
                    profileInfoRow(
                        icon: "sparkles",
                        title: L10n.raw("个性签名", "Bio", lang: languageSettings.current),
                        value: personality
                    )
                }

                if let story = nonEmpty(character?.background_story) {
                    rowDivider
                    profileInfoRow(
                        icon: "book",
                        title: L10n.raw("简介", "About", lang: languageSettings.current),
                        value: story
                    )
                }
            }
            .background(AppTheme.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadiusL, style: .continuous))
            .shadow(
                color: AppTheme.cardShadow.color,
                radius: AppTheme.cardShadow.radius,
                x: AppTheme.cardShadow.x,
                y: AppTheme.cardShadow.y
            )
        }
    }

    private var settingsSections: some View {
        VStack(spacing: 12) {
            VStack(spacing: 0) {
                Toggle(
                    L10n.raw("主动问候", "Proactive greetings", lang: languageSettings.current),
                    isOn: Binding(
                        get: { proactive.enabled },
                        set: { newValue in
                            proactive.enabled = newValue
                            Task { await saveProactive(enabled: newValue) }
                        }
                    )
                )
                .padding(AppTheme.spacingS)
                .tint(accentColor)

                if proactive.enabled {
                    rowDivider
                    Toggle(
                        L10n.raw("早安问候", "Morning greeting", lang: languageSettings.current),
                        isOn: Binding(
                            get: { proactive.morning_enabled },
                            set: { newValue in
                                proactive.morning_enabled = newValue
                                Task { await saveProactive(morning: newValue) }
                            }
                        )
                    )
                    .padding(AppTheme.spacingS)
                    .tint(accentColor)

                    rowDivider
                    Toggle(
                        L10n.raw("晚安问候", "Evening greeting", lang: languageSettings.current),
                        isOn: Binding(
                            get: { proactive.evening_enabled },
                            set: { newValue in
                                proactive.evening_enabled = newValue
                                Task { await saveProactive(evening: newValue) }
                            }
                        )
                    )
                    .padding(AppTheme.spacingS)
                    .tint(accentColor)
                }
            }
            .background(AppTheme.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadiusL, style: .continuous))

            VStack(spacing: 0) {
                Toggle(
                    L10n.raw("自动朗读 AI 回复", "Auto-speak AI replies", lang: languageSettings.current),
                    isOn: Binding(
                        get: { autoSpeak },
                        set: { newValue in
                            autoSpeak = newValue
                            if let id = characterId {
                                AICharacterSpeechPrefs.setAutoSpeakEnabled(newValue, characterId: id)
                            }
                        }
                    )
                )
                .padding(AppTheme.spacingS)
                .tint(accentColor)
            }
            .background(AppTheme.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadiusL, style: .continuous))
        }
    }

    private var memoriesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.raw("长期记忆", "Memories", lang: languageSettings.current))
                .font(AppTheme.Typography.headline)
                .foregroundColor(AppTheme.primaryText)
                .padding(.leading, 4)

            if memories.isEmpty {
                Text(L10n.raw("暂无记忆", "No memories yet", lang: languageSettings.current))
                    .font(AppTheme.Typography.callout)
                    .foregroundColor(AppTheme.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(AppTheme.spacingS)
                    .background(AppTheme.cardBackground)
                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadiusL, style: .continuous))
            } else {
                List {
                    ForEach(memories) { memory in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "brain.head.profile")
                                .foregroundColor(accentColor)
                                .padding(.top, 2)
                            Text(memory.content)
                                .font(AppTheme.Typography.callout)
                                .foregroundColor(AppTheme.primaryText)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
                        .listRowBackground(AppTheme.cardBackground)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                Task { await deleteMemory(memory) }
                            } label: {
                                Label(L10n.raw("删除", "Delete", lang: languageSettings.current), systemImage: "trash")
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollDisabled(true)
                .frame(height: CGFloat(min(memories.count, 8)) * 72)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadiusL, style: .continuous))
            }
        }
    }

    private var rowDivider: some View {
        Divider()
            .padding(.leading, 54)
    }

    private func profileInfoRow(icon: String, title: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(accentColor.opacity(0.14))
                    .frame(width: 44, height: 44)
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(accentColor)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(AppTheme.Typography.caption)
                    .foregroundColor(AppTheme.secondaryText)
                Text(value)
                    .font(AppTheme.Typography.body)
                    .foregroundColor(AppTheme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(AppTheme.spacingS)
    }

    private func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func loadAll() async {
        isLoading = true
        defer { isLoading = false }
        guard let characterId else { return }
        autoSpeak = AICharacterSpeechPrefs.isAutoSpeakEnabled(characterId: characterId)

        async let characterTask: Void = loadCharacter(characterId: characterId)
        async let memoriesTask: Void = loadMemories(characterId: characterId)
        async let proactiveTask: Void = loadProactive(characterId: characterId)
        async let affinityTask: Void = loadAffinity(characterId: characterId)
        _ = await (characterTask, memoriesTask, proactiveTask, affinityTask)
    }

    private func loadCharacter(characterId: Int) async {
        do {
            let resp = try await APIService.shared.getVirtualCharacterAsync(characterId: characterId)
            character = resp.character
        } catch {
            do {
                let resp = try await APIService.shared.getVirtualCharactersAsync()
                character = resp.characters.first(where: { $0.id == characterId })
            } catch {
                character = nil
            }
        }
    }

    private func loadMemories(characterId: Int) async {
        do {
            let resp = try await APIService.shared.getCharacterMemoriesAsync(characterId: characterId)
            memories = resp.memories
        } catch {
            memories = []
        }
    }

    private func loadProactive(characterId: Int) async {
        do {
            let resp = try await APIService.shared.getProactiveSettingsAsync(characterId: characterId)
            proactive = resp.settings
        } catch {
            // keep defaults
        }
    }

    private func loadAffinity(characterId: Int) async {
        do {
            let info = try await APIService.shared.getCharacterAffinityAsync(characterId: characterId)
            affinity = info
            WidgetSharedStore.writeAffinity(
                level: info.level,
                label: info.label,
                characterName: character?.name ?? session.virtual_character_name
            )
        } catch {
            affinity = nil
        }
    }

    private func saveProactive(enabled: Bool? = nil, morning: Bool? = nil, evening: Bool? = nil) async {
        guard let characterId else { return }
        do {
            let resp = try await APIService.shared.updateProactiveSettingsAsync(
                characterId: characterId,
                enabled: enabled,
                morningEnabled: morning,
                eveningEnabled: evening
            )
            proactive = resp.settings
        } catch {
            settingsError = L10n.err("更新设置失败：", "Failed to update settings: ", error: error)
            await loadProactive(characterId: characterId)
        }
    }

    private func deleteMemory(_ memory: CharacterMemory) async {
        guard let characterId else { return }
        do {
            _ = try await APIService.shared.deleteCharacterMemoryAsync(characterId: characterId, memoryId: memory.id)
            memories.removeAll { $0.id == memory.id }
        } catch {
            settingsError = L10n.err("删除记忆失败：", "Failed to delete memory: ", error: error)
        }
    }
}

private struct OtherUserProfileUnavailableView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var languageSettings: AppLanguageSettings

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Image(systemName: "person.crop.circle.badge.questionmark")
                    .font(.system(size: 48))
                    .foregroundColor(AppTheme.tertiaryText)
                Text(L10n.raw("无法加载用户信息", "Unable to load user info", lang: languageSettings.current))
                    .font(AppTheme.Typography.body)
                    .foregroundColor(AppTheme.secondaryText)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(AppTheme.background)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.raw("完成", "Done", lang: languageSettings.current)) {
                        dismiss()
                    }
                }
            }
        }
    }
}

struct SetRemarkView: View {
    let session: ChatSession
    @ObservedObject var viewModel: ChatDetailViewModel
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @State private var remark = ""
    
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text(L10n.raw("备注名", "Remark", lang: languageSettings.current))) {
                    TextField(L10n.raw("输入备注名", "Enter remark", lang: languageSettings.current), text: $remark)
                        .foregroundColor(.primary)
                        .font(.body)
                }
                
                Section {
                    Text(L10n.raw("备注名仅自己可见，用于区分不同的联系人", "Only you can see this remark.", lang: languageSettings.current))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .navigationTitle(L10n.raw("设置备注", "Set Remark", lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(L10n.raw("取消", "Cancel", lang: languageSettings.current)) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L10n.raw("保存", "Save", lang: languageSettings.current)) {
                        saveRemark()
                    }
                }
            }
            .onAppear {
                remark = session.title ?? ""
            }
        }
    }
    
    private func saveRemark() {
        Task {
            do {
                let response = try await APIService.shared.updateSessionTitleAsync(sessionId: session.id, title: remark.isEmpty ? nil : remark)
                print("✅ 备注保存成功: \(response.session.title ?? "无")")
                dismiss()
            } catch {
                print("❌ 保存备注失败: \(error.localizedDescription)")
            }
        }
    }
}
