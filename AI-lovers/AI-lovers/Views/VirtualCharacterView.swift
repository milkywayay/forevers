import SwiftUI

struct VirtualCharacterView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @StateObject private var viewModel = VirtualCharacterViewModel()
    @StateObject private var continueSessionsViewModel = AIContinueSessionsViewModel()
    @State private var showCreateOptions = false
    @State private var showCreateCharacter = false
    @State private var showCreateContinue = false
    @State private var sessionErrorMessage: String?
    @State private var characterToDelete: VirtualCharacter?
    /// iOS16: 用 NavigationStack(path:) + navigationDestination(for:)
    @State private var path: [ChatSession] = []

    private var themeColor: Color {
        Color(hex: authViewModel.currentUser?.theme_color ?? "#07C160")
    }
    
    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                Color(.systemGroupedBackground)
                    .ignoresSafeArea()
                
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        // 续聊会话列表：留在 AI 页面中，便于再次进入
                        if !continueSessionsViewModel.sessions.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(L10n.raw("续聊", "Continue", lang: languageSettings.current))
                                    .font(.headline)
                                    .foregroundColor(.primary)
                                    .padding(.horizontal, 16)

                                VStack(spacing: 8) {
                                    ForEach(continueSessionsViewModel.sessions) { s in
                                        Button {
                                            path.append(s)
                                        } label: {
                                            HStack(spacing: 12) {
                                                if let avatarUrl = s.displayAvatar, let url = URL(string: avatarUrl) {
                                                    SecureAsyncImage(url: url) { image in
                                                        image.resizable().aspectRatio(contentMode: .fill)
                                                    } placeholder: {
                                                        Circle().fill(Color.gray.opacity(0.3))
                                                    }
                                                    .frame(width: 42, height: 42)
                                                    .clipShape(Circle())
                                                } else {
                                                    Circle()
                                                        .fill(Color.gray.opacity(0.3))
                                                        .frame(width: 42, height: 42)
                                                        .overlay(
                                                            Text(s.displayTitle.prefix(1).uppercased())
                                                                .font(.caption)
                                                                .foregroundColor(.gray)
                                                        )
                                                }

                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(s.displayTitle)
                                                        .font(.headline)
                                                        .foregroundColor(.primary)
                                                        .lineLimit(1)
                                                    if let last = s.last_message, !last.isEmpty {
                                                        Text(last)
                                                            .font(.caption)
                                                            .foregroundColor(.secondary)
                                                            .lineLimit(1)
                                                    }
                                                }

                                                Spacer()
                                                Image(systemName: "chevron.right")
                                                    .font(.caption)
                                                    .foregroundColor(Color(.systemGray3))
                                            }
                                            .padding(.horizontal, AppTheme.padding)
                                            .padding(.vertical, 14)
                                            .background(Color(.systemBackground))
                                            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadiusL, style: .continuous))
                                            .shadow(color: Color.black.opacity(0.06), radius: 8, x: 0, y: 3)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal, 16)
                            }
                        }

                        // 虚拟角色区
                        if !viewModel.characters.isEmpty {
                            Text(L10n.raw("虚拟角色", "Virtual Characters", lang: languageSettings.current))
                                .font(.headline)
                                .foregroundColor(.primary)
                                .padding(.horizontal, 16)
                        }

                        if viewModel.isLoading && viewModel.characters.isEmpty {
                            ProgressView()
                                .frame(maxWidth: .infinity)
                                .padding(.top, 20)
                        } else if viewModel.characters.isEmpty {
                            EmptyCharacterView(onCreate: { showCreateOptions = true }, themeColor: themeColor)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 20)
                        } else {
                            LazyVGrid(columns: [
                                GridItem(.flexible()),
                                GridItem(.flexible())
                            ], spacing: 16) {
                                ForEach(viewModel.characters) { character in
                                    CharacterCard(
                                        character: character,
                                        themeColor: themeColor,
                                        onTap: {
                                            Task {
                                                do {
                                                    let resp = try await APIService.shared.createChatSessionAsync(
                                                        chatType: .virtual,
                                                        virtualCharacterId: character.id
                                                    )
                                                    await MainActor.run {
                                                        path.append(resp.session)
                                                    }
                                                } catch {
                                                    sessionErrorMessage = L10n.err("进入会话失败：", "Failed to open chat: ", error: error)
                                                }
                                            }
                                        },
                                        onDelete: {
                                            characterToDelete = character
                                        }
                                    )
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                    }
                    .padding(.vertical, 16)
                }
            }
            .navigationTitle(L10n.t(.titleAI, lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: ChatSession.self) { session in
                ChatDetailView(session: session)
                    .environmentObject(authViewModel)
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { showCreateOptions = true }) {
                        Image(systemName: "plus.circle.fill")
                            .foregroundColor(themeColor)
                    }
                }
            }
            .confirmationDialog(L10n.raw("创建 AI", "Create AI", lang: languageSettings.current), isPresented: $showCreateOptions, titleVisibility: .visible) {
                Button(L10n.raw("创建虚拟角色（空AI）", "Create Virtual Character (Empty AI)", lang: languageSettings.current)) { showCreateCharacter = true }
                Button(L10n.raw("创建续聊（模仿好友）", "Create Continue Chat (Imitate Friend)", lang: languageSettings.current)) { showCreateContinue = true }
                Button(L10n.raw("取消", "Cancel", lang: languageSettings.current), role: .cancel) {}
            }
            .sheet(isPresented: $showCreateCharacter) {
                CreateCharacterView(themeColor: themeColor)
                    .onDisappear {
                        Task { await viewModel.loadCharacters() }
                    }
            }
            .sheet(isPresented: $showCreateContinue) {
                CreateAIContinueSessionView { session in
                    path.append(session)
                    continueSessionsViewModel.upsert(session)
                }
            }
            .onAppear {
                Task {
                    await viewModel.loadCharacters()
                    await continueSessionsViewModel.loadSessions()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpenCreateCharacter"))) { _ in
                showCreateCharacter = true
            }
            .alert(L10n.raw("提示", "Notice", lang: languageSettings.current), isPresented: Binding(
                get: { sessionErrorMessage != nil || viewModel.errorMessage != nil },
                set: {
                    if !$0 {
                        sessionErrorMessage = nil
                        viewModel.errorMessage = nil
                    }
                }
            )) {
                Button(L10n.raw("确定", "OK", lang: languageSettings.current)) {
                    sessionErrorMessage = nil
                    viewModel.errorMessage = nil
                }
            } message: {
                Text(sessionErrorMessage ?? viewModel.errorMessage ?? "")
            }
            .alert(
                L10n.raw("删除虚拟角色", "Delete Character", lang: languageSettings.current),
                isPresented: Binding(
                    get: { characterToDelete != nil },
                    set: { if !$0 { characterToDelete = nil } }
                )
            ) {
                Button(L10n.raw("取消", "Cancel", lang: languageSettings.current), role: .cancel) {
                    characterToDelete = nil
                }
                Button(L10n.raw("删除", "Delete", lang: languageSettings.current), role: .destructive) {
                    guard let character = characterToDelete else { return }
                    characterToDelete = nil
                    Task {
                        let ok = await viewModel.deleteCharacter(id: character.id)
                        if !ok, let msg = viewModel.errorMessage {
                            sessionErrorMessage = msg
                        }
                    }
                }
            } message: {
                if let character = characterToDelete {
                    Text(L10n.raw(
                        "确定删除「\(character.name)」？删除后无法恢复。",
                        "Delete \"\(character.name)\"? This cannot be undone.",
                        lang: languageSettings.current
                    ))
                }
            }
        }
    }
}

struct CharacterCard: View {
    let character: VirtualCharacter
    let themeColor: Color
    var onTap: (() -> Void)? = nil
    var onDelete: (() -> Void)? = nil
    @EnvironmentObject var languageSettings: AppLanguageSettings
    
    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 12) {
                SecureAsyncImage(url: URL(string: character.avatar_url ?? "")) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Circle()
                        .fill(
                            LinearGradient(
                                gradient: Gradient(colors: [
                                    themeColor,
                                    themeColor.opacity(0.85)
                                ]),
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay(
                            Text(character.name.prefix(1).uppercased())
                                .font(.title)
                                .foregroundColor(.white)
                        )
                }
                .frame(width: 80, height: 80)
                .clipShape(Circle())
                
                Text(character.name)
                    .font(.headline)
                    .foregroundColor(.primary)
                
                if let personality = character.personality {
                    Text(personality)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }
            }
            .padding()
            .frame(maxWidth: .infinity)
            .background(Color(.systemBackground))
            .cornerRadius(16)
            .shadow(color: Color.black.opacity(0.1), radius: 5, x: 0, y: 2)
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .onTapGesture { onTap?() }

            if let onDelete {
                Button(action: onDelete) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 22))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, Color.red.opacity(0.92))
                        .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
                }
                .buttonStyle(.plain)
                .padding(8)
                .accessibilityLabel(L10n.raw("删除", "Delete", lang: languageSettings.current))
            }
        }
    }
}

struct EmptyCharacterView: View {
    let onCreate: () -> Void
    let themeColor: Color
    @EnvironmentObject var languageSettings: AppLanguageSettings
    
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "sparkles")
                .font(.system(size: 60))
                .foregroundColor(.gray.opacity(0.5))
            
            Text(L10n.raw("还没有虚拟角色", "No virtual characters yet", lang: languageSettings.current))
                .font(.headline)
                .foregroundColor(.gray)
            
            Button(action: onCreate) {
                Text(L10n.raw("创建虚拟角色", "Create Character", lang: languageSettings.current))
                    .font(.headline)
                    .foregroundColor(.white)
                    .padding()
                    .background(
                        LinearGradient(
                            gradient: Gradient(colors: [
                                themeColor,
                                themeColor.opacity(0.85)
                            ]),
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .cornerRadius(12)
            }
        }
    }
}

struct CreateCharacterView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @StateObject private var viewModel = CreateCharacterViewModel()
    @State private var name = ""
    @State private var personality = ""
    @State private var backgroundStory = ""
    let themeColor: Color
    
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text(L10n.raw("快速模板", "Quick templates", lang: languageSettings.current))) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            templateChip(L10n.raw("治愈系", "Healing", lang: languageSettings.current), personality: L10n.raw("温柔体贴，善于倾听", "Warm and caring listener", lang: languageSettings.current))
                            templateChip(L10n.raw("霸道总裁", "CEO", lang: languageSettings.current), personality: L10n.raw("自信果断，外冷内热", "Confident, cool outside warm inside", lang: languageSettings.current))
                            templateChip(L10n.raw("学霸同桌", "Study buddy", lang: languageSettings.current), personality: L10n.raw("聪明幽默，爱分享知识", "Smart, witty, loves sharing knowledge", lang: languageSettings.current))
                        }
                        .padding(.vertical, 4)
                    }
                }
                Section(header: Text(L10n.raw("基本信息", "Basic Info", lang: languageSettings.current))) {
                    TextField(L10n.raw("角色名称", "Character name", lang: languageSettings.current), text: $name)
                        .foregroundColor(.primary)
                        .font(.body)
                    TextField(L10n.raw("性格特点", "Personality", lang: languageSettings.current), text: $personality, axis: .vertical)
                        .lineLimit(3...6)
                        .foregroundColor(.primary)
                        .font(.body)
                    TextField(L10n.raw("背景故事", "Background story", lang: languageSettings.current), text: $backgroundStory, axis: .vertical)
                        .lineLimit(5...10)
                        .foregroundColor(.primary)
                        .font(.body)
                }
            }
            .navigationTitle(L10n.raw("创建虚拟角色", "Create Character", lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(L10n.raw("取消", "Cancel", lang: languageSettings.current)) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L10n.raw("创建", "Create", lang: languageSettings.current)) {
                        Task {
                            await viewModel.createCharacter(
                                name: name,
                                personality: personality.isEmpty ? nil : personality,
                                backgroundStory: backgroundStory.isEmpty ? nil : backgroundStory
                            )
                            if viewModel.errorMessage == nil {
                                dismiss()
                            }
                        }
                    }
                    .disabled(name.isEmpty)
                    .tint(themeColor)
                }
            }
        }
    }

    private func templateChip(_ title: String, personality preset: String) -> some View {
        Button {
            if name.isEmpty { name = title }
            personality = preset
        } label: {
            Text(title)
                .font(.subheadline)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color(.systemGray6))
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    VirtualCharacterView()
        .environmentObject(AuthViewModel())
}
