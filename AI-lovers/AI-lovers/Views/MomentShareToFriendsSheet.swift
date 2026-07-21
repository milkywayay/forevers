import SwiftUI

struct MomentSharePayload: Identifiable {
    let id = UUID()
    let moment: Moment
    var quotedComment: MomentComment? = nil
}

struct MomentShareToFriendsSheet: View {
    let payload: MomentSharePayload
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @StateObject private var listVM = ChatListViewModel()
    @State private var isSending = false
    @State private var errorMessage: String?
    @State private var sentToast = false

    var body: some View {
        NavigationStack {
            List {
                if let quote = payload.quotedComment {
                    Section(L10n.raw("引用评论", "Quoted comment", lang: languageSettings.current)) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("@\(quote.nickname ?? L10n.userFallback)")
                                .font(.caption.weight(.semibold))
                            Text(quote.content)
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                Section(L10n.raw("分享到会话", "Share to chat", lang: languageSettings.current)) {
                    ForEach(shareableSessions) { session in
                        Button {
                            Task { await send(to: session) }
                        } label: {
                            HStack {
                                Text(sessionTitle(session))
                                    .foregroundColor(.primary)
                                Spacer()
                                if isSending {
                                    ProgressView()
                                }
                            }
                        }
                        .disabled(isSending)
                    }
                }
            }
            .navigationTitle(L10n.raw("分享动态", "Share moment", lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.raw("取消", "Cancel", lang: languageSettings.current)) { dismiss() }
                }
            }
            .task { await listVM.loadSessions() }
            .alert(
                L10n.raw("分享失败", "Share failed", lang: languageSettings.current),
                isPresented: Binding(
                    get: { errorMessage != nil },
                    set: { if !$0 { errorMessage = nil } }
                )
            ) {
                Button(L10n.raw("好的", "OK", lang: languageSettings.current)) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
            .overlay {
                if sentToast {
                    Text(L10n.raw("已分享", "Shared", lang: languageSettings.current))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Color.black.opacity(0.75)))
                        .foregroundColor(.white)
                }
            }
        }
    }

    private var shareableSessions: [ChatSession] {
        listVM.sessions.filter { $0.chatType == .real || $0.chatType == .group }
    }

    private func sessionTitle(_ session: ChatSession) -> String {
        session.title ?? session.target_nickname ?? "Chat \(session.id)"
    }

    private func buildShareText() -> String {
        let moment = payload.moment
        var lines: [String] = []
        lines.append(L10n.raw("【动态分享】", "[Moment]", lang: languageSettings.current))
        if let nick = moment.nickname, !nick.isEmpty {
            lines.append("@\(nick)")
        }
        if let content = moment.content, !content.isEmpty {
            lines.append(content)
        }
        if let video = moment.video_url, !video.isEmpty {
            lines.append(L10n.raw("视频：", "Video: ", lang: languageSettings.current) + video)
        } else if let cover = moment.gridCoverURL {
            lines.append(L10n.raw("图片：", "Image: ", lang: languageSettings.current) + cover)
        }
        if let quote = payload.quotedComment {
            let name = quote.nickname ?? L10n.userFallback
            lines.append(L10n.raw(
                "[引用评论] @\(name)：\(quote.content)",
                "[Quoted] @\(name): \(quote.content)",
                lang: languageSettings.current
            ))
        }
        return lines.joined(separator: "\n")
    }

    private func send(to session: ChatSession) async {
        isSending = true
        defer { isSending = false }
        do {
            let receiverId = session.chatType == .real ? session.target_user_id : nil
            _ = try await APIService.shared.sendMessageAsync(
                sessionId: session.id,
                content: buildShareText(),
                receiverId: receiverId
            )
            sentToast = true
            try? await Task.sleep(nanoseconds: 800_000_000)
            dismiss()
        } catch {
            errorMessage = L10n.err("分享失败：", "Share failed: ", error: error)
        }
    }
}
