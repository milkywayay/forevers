import SwiftUI
import Combine

struct NotificationsView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @StateObject private var viewModel = NotificationsViewModel()

    private var themeColor: Color {
        Color(hex: authViewModel.currentUser?.theme_color ?? "#07C160")
    }

    var body: some View {
        List {
            if let err = viewModel.errorMessage {
                Text(err)
                    .font(.caption)
                    .foregroundColor(.red)
            }

            ForEach(viewModel.notifications) { n in
                Button {
                    Task {
                        await viewModel.markRead(id: n.id)
                        let momentTypes: Set<String> = [
                            "moment_like", "moment_comment", "moment_ai_comment",
                            "moment_comment_reply", "new_moment"
                        ]
                        if n.type == "friend_live", let liveId = n.live_id {
                            NotificationCenter.default.post(
                                name: NSNotification.Name("OpenLive"),
                                object: nil,
                                userInfo: ["liveId": liveId]
                            )
                        } else if let momentId = n.moment_id, momentTypes.contains(n.type) {
                            NotificationCenter.default.post(
                                name: NSNotification.Name("OpenMoment"),
                                object: nil,
                                userInfo: ["momentId": momentId]
                            )
                        }
                    }
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        if let avatar = n.actor_avatar, let url = URL(string: avatar) {
                            SecureAsyncImage(url: url) { image in
                                image.resizable().aspectRatio(contentMode: .fill)
                            } placeholder: {
                                Circle().fill(Color.gray.opacity(0.3))
                            }
                            .frame(width: 40, height: 40)
                            .clipShape(Circle())
                        } else {
                            Circle().fill(Color.gray.opacity(0.3))
                                .frame(width: 40, height: 40)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text(titleText(for: n))
                                .font(.headline)
                                .foregroundColor(.primary)
                                .lineLimit(2)

                            if let preview = n.comment_preview, !preview.isEmpty {
                                Text(preview)
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                                    .lineLimit(2)
                            } else if let mc = n.moment_content, !mc.isEmpty {
                                Text(mc)
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                                    .lineLimit(2)
                            }

                            if let ts = n.timestamp {
                                Text(ts, style: .relative)
                                    .font(.caption2)
                                    .foregroundColor(.gray)
                            }
                        }

                        Spacer()

                        if (n.is_read ?? false) == false {
                            Circle()
                                .fill(themeColor)
                                .frame(width: 8, height: 8)
                                .padding(.top, 6)
                        }
                    }
                    .contentShape(Rectangle())
                }
            }
            .onDelete { indexSet in
                for index in indexSet {
                    let id = viewModel.notifications[index].id
                    viewModel.removeLocally(id: id)
                }
            }

            if viewModel.hasMorePages {
                HStack {
                    Spacer()
                    ProgressView()
                    Spacer()
                }
                .onAppear {
                    Task { await viewModel.load(page: viewModel.currentPage + 1) }
                }
            }
        }
        .navigationTitle(L10n.raw("消息通知", "Notifications", lang: languageSettings.current))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(L10n.raw("全部已读", "Mark all read", lang: languageSettings.current)) {
                    Task { await viewModel.markAllRead() }
                }
            }
        }
        .onAppear {
            Task { 
                await viewModel.load(page: 1)
                // 更新角标
                await viewModel.refreshUnreadCount()
            }
        }
        .onReceive(SocketService.shared.$receivedNotification.compactMap { $0 }) { _ in
            Task { 
                await viewModel.load(page: 1)
                // 更新角标
                await viewModel.refreshUnreadCount()
            }
        }
    }

    private func titleText(for n: AppNotification) -> String {
        let name = n.actor_nickname ?? (L10n.effectiveLanguage(from: languageSettings.current) == .en ? "Someone" : "有人")
        switch n.type {
        case "moment_like":
            return L10n.toastMomentLike(lang: languageSettings.current, name: name)
        case "moment_comment":
            return L10n.toastMomentComment(lang: languageSettings.current, name: name)
        case "moment_ai_comment":
            return L10n.raw("\(name) 发表了 AI 评论", "\(name) left an AI comment", lang: languageSettings.current)
        case "moment_comment_reply":
            return L10n.raw("\(name) 回复了你的评论", "\(name) replied to your comment", lang: languageSettings.current)
        case "new_moment":
            return L10n.raw("\(name) 发布了新动态", "\(name) posted a new moment", lang: languageSettings.current)
        case "friend_live":
            return L10n.raw("\(name) 开播了", "\(name) is live", lang: languageSettings.current)
        default:
            return L10n.raw("\(name) 发送了通知", "\(name) sent a notification", lang: languageSettings.current)
        }
    }
}

