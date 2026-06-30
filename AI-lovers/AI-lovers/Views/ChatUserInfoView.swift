import SwiftUI

struct ChatUserInfoView: View {
    let session: ChatSession
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @State private var targetUser: User?
    @State private var isLoading = true

    private var themeColor: Color {
        Color(hex: authViewModel.currentUser?.theme_color ?? "#07C160")
    }
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 20) {
                    if isLoading {
                        ProgressView()
                            .padding()
                    } else if let user = targetUser {
                        // 头像
                        if let avatarUrl = user.avatar_url, !avatarUrl.isEmpty, let url = URL(string: avatarUrl) {
                            SecureAsyncImage(url: url) { image in
                                image
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                            } placeholder: {
                                Circle()
                                    .fill(Color.gray.opacity(0.3))
                                    .frame(width: 80, height: 80)
                            }
                            .frame(width: 80, height: 80)
                            .clipShape(Circle())
                        } else {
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
                                .frame(width: 80, height: 80)
                                .overlay(
                                    Text(user.displayName.prefix(1).uppercased())
                                        .font(.title)
                                        .foregroundColor(.white)
                                )
                        }
                        
                        // 昵称
                        Text(user.displayName)
                            .font(.title2)
                            .fontWeight(.semibold)
                        
                        // 邮箱（隐私保护：只在有 email 时显示）
                        if let email = user.email, !email.isEmpty {
                            Text(email)
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                        
                        Divider()
                            .padding(.vertical)
                        
                        // 信息列表
                        VStack(spacing: 0) {
                            // 账号（隐私保护：只在有 email 时显示）
                            if let email = user.email, !email.isEmpty {
                                HStack {
                                    Text(L10n.raw("账号", "Account", lang: languageSettings.current))
                                        .foregroundColor(.secondary)
                                    Spacer()
                                    Text(email)
                                }
                                .padding()
                                .background(Color(.systemBackground))
                                
                                Divider()
                                    .padding(.leading)
                            }
                            
                            Divider()
                                .padding(.leading)
                            
                            HStack {
                                Text(L10n.raw("昵称", "Nickname", lang: languageSettings.current))
                                    .foregroundColor(.secondary)
                                Spacer()
                                Text(user.nickname ?? L10n.raw("未设置", "Not set", lang: languageSettings.current))
                            }
                            .padding()
                            .background(Color(.systemBackground))
                        }
                        .cornerRadius(12)

                        // 查看朋友圈（好友/本人权限由后端控制）
                        if let uid = Optional(user.id) {
                            NavigationLink {
                                MomentsListView(
                                    title: L10n.raw("TA的朋友圈", "Their Moments", lang: languageSettings.current),
                                    source: .user(userId: uid)
                                )
                            } label: {
                                HStack {
                                    Text(L10n.raw("TA的朋友圈", "Their Moments", lang: languageSettings.current))
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .foregroundColor(Color(.systemGray3))
                                }
                                .padding()
                                .background(Color(.systemBackground))
                                .cornerRadius(12)
                            }
                            .padding(.top, 12)
                            .buttonStyle(.plain)
                        }
                    } else {
                        Text(L10n.raw("无法加载用户信息", "Unable to load user info", lang: languageSettings.current))
                            .foregroundColor(.gray)
                    }
                }
                .padding()
            }
            .navigationTitle(L10n.raw("个人资料", "Profile", lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L10n.raw("完成", "Done", lang: languageSettings.current)) {
                        dismiss()
                    }
                }
            }
            .onAppear {
                loadUserInfo()
            }
        }
    }
    
    private func loadUserInfo() {
        guard let targetUserId = session.target_user_id else {
            isLoading = false
            return
        }
        
        Task {
            do {
                // 调用API获取用户详细信息
                let response = try await APIService.shared.getUserByIdAsync(userId: targetUserId)
                targetUser = response.user
            } catch {
                print("❌ 加载用户信息失败: \(error.localizedDescription)")
                // 如果API调用失败，使用session中的信息作为后备
                if let nickname = session.target_nickname {
                    // 隐私保护：不再使用 session.target_email（后端已不返回）
                    targetUser = User(
                        id: targetUserId,
                        email: nil,  // 后端不再返回 email，保持为 nil
                        nickname: nickname,
                        avatar_url: session.target_avatar,
                        theme_color: nil,
                        chat_background: nil,
                        chat_background_opacity: nil,
                        created_at: nil
                    )
                }
            }
            isLoading = false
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
                // 加载当前备注
                remark = session.title ?? ""
            }
        }
    }
    
    private func saveRemark() {
        Task {
            do {
                let response = try await APIService.shared.updateSessionTitleAsync(sessionId: session.id, title: remark.isEmpty ? nil : remark)
                // 更新会话信息
                print("✅ 备注保存成功: \(response.session.title ?? "无")")
                dismiss()
            } catch {
                print("❌ 保存备注失败: \(error.localizedDescription)")
            }
        }
    }
}
