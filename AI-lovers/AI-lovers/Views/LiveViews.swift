import SwiftUI
import Combine

struct LiveFeedView: View {
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var rooms: [LiveRoom] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var showBroadcast = false
    @State private var selectedRoom: LiveRoom?

    private var themeColor: Color {
        Color(hex: authViewModel.currentUser?.theme_color ?? "#07C160")
    }

    var body: some View {
        List {
            if let errorMessage {
                Text(errorMessage).foregroundColor(.red)
            }
            ForEach(rooms) { room in
                Button {
                    selectedRoom = room
                } label: {
                    HStack(spacing: 12) {
                        Circle()
                            .fill(themeColor.opacity(0.2))
                            .frame(width: 48, height: 48)
                            .overlay(
                                Text((room.host_nickname ?? "?").prefix(1).uppercased())
                                    .font(.headline)
                                    .foregroundColor(themeColor)
                            )
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("LIVE")
                                    .font(.caption2.bold())
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.red))
                                Text(room.title).font(.headline).foregroundColor(AppTheme.primaryText)
                            }
                            Text(room.host_nickname ?? "")
                                .font(.caption)
                                .foregroundColor(AppTheme.secondaryText)
                        }
                        Spacer()
                        Text("\(room.viewer_count ?? 0)")
                            .font(.caption)
                            .foregroundColor(AppTheme.secondaryText)
                        Image(systemName: "play.circle.fill")
                            .foregroundColor(themeColor)
                    }
                }
            }
        }
        .navigationTitle(L10n.raw("直播", "Live", lang: languageSettings.current))
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    showBroadcast = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .foregroundColor(themeColor)
                }
            }
        }
        .refreshable { await load() }
        .task { await load() }
        .onReceive(SocketService.shared.$liveStartedEvent.compactMap { $0 }) { room in
            if !rooms.contains(where: { $0.id == room.id }) {
                rooms.insert(room, at: 0)
            }
        }
        .onReceive(SocketService.shared.$liveEndedEvent.compactMap { $0 }) { event in
            rooms.removeAll { $0.id == event.id }
        }
        .fullScreenCover(isPresented: $showBroadcast) {
            LiveBroadcastView()
                .environmentObject(languageSettings)
                .environmentObject(authViewModel)
        }
        .fullScreenCover(item: $selectedRoom) { room in
            LiveAudienceView(room: room)
                .environmentObject(languageSettings)
                .environmentObject(authViewModel)
        }
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            rooms = try await APIService.shared.getLiveFeedAsync().rooms
            errorMessage = nil
        } catch {
            errorMessage = L10n.err("加载失败：", "Load failed: ", error: error)
        }
    }
}

// MARK: - Shared live chrome

private struct LiveCommentsPanel: View {
    @Binding var comments: [LiveComment]
    @Binding var draft: String
    var onSend: () -> Void
    @EnvironmentObject var languageSettings: AppLanguageSettings

    var body: some View {
        VStack(spacing: 8) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(comments) { c in
                            Text("\(c.nickname ?? L10n.userFallback)：\(c.content)")
                                .font(.system(size: 13))
                                .foregroundColor(.white)
                                .shadow(radius: 1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(c.id)
                        }
                    }
                    .padding(.horizontal, 12)
                }
                .frame(maxHeight: 160)
                .onChange(of: comments.count) { _ in
                    if let last = comments.last {
                        withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }

            HStack(spacing: 8) {
                TextField(
                    L10n.raw("说点什么…", "Say something…", lang: languageSettings.current),
                    text: $draft
                )
                .textFieldStyle(.plain)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Capsule().fill(Color.white.opacity(0.2)))
                .foregroundColor(.white)

                Button(action: onSend) {
                    Image(systemName: "paperplane.fill")
                        .foregroundColor(.white)
                        .padding(10)
                        .background(Circle().fill(Color.red.opacity(0.9)))
                }
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.horizontal, 12)
        }
    }
}

// MARK: - Host

struct LiveBroadcastView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @EnvironmentObject var authViewModel: AuthViewModel
    @ObservedObject private var engine = TRTCCallEngine.shared
    @State private var title = ""
    @State private var roomId: Int?
    @State private var isLive = false
    @State private var errorMessage: String?
    @State private var isStarting = false
    @State private var comments: [LiveComment] = []
    @State private var draft = ""
    @State private var guestUserId: Int?
    @State private var pendingMic: LiveMicEvent?
    @State private var showMicAlert = false

    private var guestUidString: String? {
        guestUserId.map(String.init)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if isLive {
                ZStack(alignment: .topTrailing) {
                    TRTCVideoView(userId: nil, isLocal: true)
                        .ignoresSafeArea()
                    if let guestUidString {
                        TRTCVideoView(userId: guestUidString, isLocal: false)
                            .frame(width: 120, height: 160)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .padding()
                    }
                }
            }

            VStack {
                HStack {
                    Button {
                        Task { await endAndDismiss() }
                    } label: {
                        Image(systemName: "xmark")
                            .foregroundColor(.white)
                            .padding(10)
                            .background(Circle().fill(Color.black.opacity(0.35)))
                    }
                    Spacer()
                    if isLive {
                        Text(L10n.raw("直播中", "LIVE", lang: languageSettings.current))
                            .font(.caption.bold())
                            .foregroundColor(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Color.red))
                    }
                }
                .padding()

                Spacer()

                if !isLive {
                    VStack(spacing: 14) {
                        TextField(
                            L10n.raw("直播标题", "Live title", lang: languageSettings.current),
                            text: $title
                        )
                        .padding()
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
                        .padding(.horizontal)

                        if let errorMessage {
                            Text(errorMessage).foregroundColor(.red).font(.caption)
                        }

                        Button {
                            Task { await start() }
                        } label: {
                            if isStarting {
                                ProgressView().frame(maxWidth: .infinity).padding()
                            } else {
                                Text(L10n.raw("开始直播", "Go Live", lang: languageSettings.current))
                                    .font(.headline)
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding()
                                    .background(RoundedRectangle(cornerRadius: 14).fill(Color.red))
                            }
                        }
                        .disabled(isStarting)
                        .padding(.horizontal)
                    }
                    .padding(.bottom, 40)
                } else {
                    LiveCommentsPanel(comments: $comments, draft: $draft) {
                        Task { await sendComment() }
                    }
                    .environmentObject(languageSettings)

                    HStack(spacing: 12) {
                        if guestUserId != nil {
                            Button {
                                Task { await endMic() }
                            } label: {
                                Text(L10n.raw("结束连麦", "End Mic", lang: languageSettings.current))
                                    .font(.subheadline.bold())
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 10)
                                    .background(Capsule().fill(Color.orange))
                            }
                        }
                        Button {
                            Task { await endAndDismiss() }
                        } label: {
                            Text(L10n.raw("结束直播", "End Live", lang: languageSettings.current))
                                .font(.headline)
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(RoundedRectangle(cornerRadius: 14).fill(Color.red.opacity(0.9)))
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 24)
                }
            }
        }
        .alert(
            L10n.raw("连麦申请", "Mic request", lang: languageSettings.current),
            isPresented: $showMicAlert
        ) {
            Button(L10n.raw("同意", "Accept", lang: languageSettings.current)) {
                if let pendingMic, let uid = pendingMic.user_id {
                    Task { await acceptMic(userId: uid) }
                }
            }
            Button(L10n.raw("拒绝", "Reject", lang: languageSettings.current), role: .cancel) {
                if let pendingMic, let uid = pendingMic.user_id, let roomId {
                    Task { try? await APIService.shared.rejectLiveMicAsync(roomId: roomId, userId: uid) }
                }
            }
        } message: {
            Text(pendingMic?.nickname.map { "\($0) 申请连麦" } ?? L10n.raw("有人申请连麦", "Someone requested mic", lang: languageSettings.current))
        }
        .onReceive(SocketService.shared.$liveCommentEvent.compactMap { $0 }) { c in
            guard c.live_id == roomId else { return }
            if !comments.contains(where: { $0.id == c.id }) {
                comments.append(c)
            }
        }
        .onReceive(SocketService.shared.$liveMicRequestEvent.compactMap { $0 }) { ev in
            guard ev.live_id == roomId else { return }
            pendingMic = ev
            showMicAlert = true
        }
        .onReceive(SocketService.shared.$liveMicEndEvent.compactMap { $0 }) { ev in
            guard ev.live_id == roomId else { return }
            guestUserId = nil
        }
    }

    private func start() async {
        isStarting = true
        defer { isStarting = false }
        do {
            let name = title.trimmingCharacters(in: .whitespaces)
            let resp = try await APIService.shared.startLiveAsync(title: name.isEmpty ? "直播中" : name)
            roomId = resp.room.id
            try TRTCCallEngine.shared.join(
                credentials: resp.trtc,
                asAnchor: true,
                enableVideo: true,
                isLive: true
            )
            SocketService.shared.joinLive(resp.room.id)
            isLive = true
            errorMessage = nil
            comments = (try? await APIService.shared.getLiveCommentsAsync(roomId: resp.room.id).comments) ?? []
        } catch {
            errorMessage = L10n.err("开播失败：", "Failed to go live: ", error: error)
        }
    }

    private func sendComment() async {
        guard let roomId else { return }
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        do {
            let resp = try await APIService.shared.postLiveCommentAsync(roomId: roomId, content: text)
            if !comments.contains(where: { $0.id == resp.comment.id }) {
                comments.append(resp.comment)
            }
            draft = ""
        } catch {
            errorMessage = L10n.err("评论失败：", "Comment failed: ", error: error)
        }
    }

    private func acceptMic(userId: Int) async {
        guard let roomId else { return }
        do {
            let resp = try await APIService.shared.acceptLiveMicAsync(roomId: roomId, userId: userId)
            guestUserId = resp.room.guest_user_id ?? userId
        } catch {
            errorMessage = L10n.err("同意连麦失败：", "Accept mic failed: ", error: error)
        }
    }

    private func endMic() async {
        guard let roomId else { return }
        try? await APIService.shared.endLiveMicAsync(roomId: roomId)
        guestUserId = nil
    }

    private func endAndDismiss() async {
        if let roomId {
            if guestUserId != nil {
                try? await APIService.shared.endLiveMicAsync(roomId: roomId)
            }
            SocketService.shared.leaveLive(roomId)
            _ = try? await APIService.shared.endLiveAsync(roomId: roomId)
        }
        TRTCCallEngine.shared.leave()
        dismiss()
    }
}

// MARK: - Audience

struct LiveAudienceView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @EnvironmentObject var authViewModel: AuthViewModel
    let room: LiveRoom
    @ObservedObject private var engine = TRTCCallEngine.shared
    @State private var errorMessage: String?
    @State private var hostUid: String?
    @State private var comments: [LiveComment] = []
    @State private var draft = ""
    @State private var isGuest = false
    @State private var micPending = false
    @State private var guestUserId: Int?

    private var myId: Int { authViewModel.currentUser?.id ?? 0 }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            ZStack(alignment: .topTrailing) {
                if let hostUid {
                    TRTCVideoView(userId: hostUid, isLocal: false)
                        .ignoresSafeArea()
                } else {
                    ProgressView().tint(.white)
                }
                if isGuest {
                    TRTCVideoView(userId: nil, isLocal: true)
                        .frame(width: 110, height: 150)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .padding()
                } else if let gid = guestUserId, gid != myId {
                    TRTCVideoView(userId: String(gid), isLocal: false)
                        .frame(width: 110, height: 150)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .padding()
                }
            }

            VStack {
                HStack {
                    VStack(alignment: .leading) {
                        HStack(spacing: 6) {
                            Text("LIVE")
                                .font(.caption2.bold())
                                .foregroundColor(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.red))
                            Text(room.title).font(.headline).foregroundColor(.white)
                        }
                        Text(room.host_nickname ?? "")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.8))
                    }
                    Spacer()
                    Button {
                        Task { await leaveAndDismiss() }
                    } label: {
                        Image(systemName: "xmark")
                            .foregroundColor(.white)
                            .padding(10)
                            .background(Circle().fill(Color.black.opacity(0.35)))
                    }
                }
                .padding()
                Spacer()

                LiveCommentsPanel(comments: $comments, draft: $draft) {
                    Task { await sendComment() }
                }
                .environmentObject(languageSettings)

                HStack(spacing: 12) {
                    if isGuest {
                        Button {
                            Task { await endMic() }
                        } label: {
                            Text(L10n.raw("断开连麦", "Hang up mic", lang: languageSettings.current))
                                .font(.subheadline.bold())
                                .foregroundColor(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .background(Capsule().fill(Color.orange))
                        }
                    } else {
                        Button {
                            Task { await requestMic() }
                        } label: {
                            Text(micPending
                                  ? L10n.raw("等待同意…", "Waiting…", lang: languageSettings.current)
                                  : L10n.raw("申请连麦", "Request mic", lang: languageSettings.current))
                                .font(.subheadline.bold())
                                .foregroundColor(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .background(Capsule().fill(Color.white.opacity(0.25)))
                        }
                        .disabled(micPending || guestUserId != nil)
                    }
                }
                .padding(.bottom, 24)

                if let errorMessage {
                    Text(errorMessage).foregroundColor(.red).padding(.bottom, 8)
                }
            }
        }
        .task { await join() }
        .onReceive(engine.$remoteUserId.compactMap { $0 }) { uid in
            if hostUid == nil { hostUid = uid }
        }
        .onReceive(SocketService.shared.$liveEndedEvent.compactMap { $0 }) { event in
            if event.id == room.id {
                Task { await leaveAndDismiss() }
            }
        }
        .onReceive(SocketService.shared.$liveCommentEvent.compactMap { $0 }) { c in
            guard c.live_id == room.id else { return }
            if !comments.contains(where: { $0.id == c.id }) {
                comments.append(c)
            }
        }
        .onReceive(SocketService.shared.$liveMicAcceptEvent.compactMap { $0 }) { ev in
            guard ev.live_id == room.id else { return }
            guestUserId = ev.guest_user_id
            if ev.guest_user_id == myId {
                isGuest = true
                micPending = false
                TRTCCallEngine.shared.switchToAnchor(enableVideo: true)
            }
        }
        .onReceive(SocketService.shared.$liveMicRejectEvent.compactMap { $0 }) { ev in
            guard ev.live_id == room.id, ev.user_id == myId else { return }
            micPending = false
            errorMessage = L10n.raw("连麦被拒绝", "Mic request rejected", lang: languageSettings.current)
        }
        .onReceive(SocketService.shared.$liveMicEndEvent.compactMap { $0 }) { ev in
            guard ev.live_id == room.id else { return }
            if isGuest {
                TRTCCallEngine.shared.switchToAudience()
                isGuest = false
            }
            guestUserId = nil
            micPending = false
        }
    }

    private func join() async {
        do {
            let resp = try await APIService.shared.joinLiveAsync(roomId: room.id)
            try TRTCCallEngine.shared.join(
                credentials: resp.trtc,
                asAnchor: false,
                enableVideo: false,
                isLive: true
            )
            hostUid = String(room.host_user_id)
            guestUserId = resp.room.guest_user_id
            SocketService.shared.joinLive(room.id)
            comments = try await APIService.shared.getLiveCommentsAsync(roomId: room.id).comments
            errorMessage = nil
        } catch {
            errorMessage = L10n.err("加入失败：", "Join failed: ", error: error)
        }
    }

    private func sendComment() async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        do {
            let resp = try await APIService.shared.postLiveCommentAsync(roomId: room.id, content: text)
            if !comments.contains(where: { $0.id == resp.comment.id }) {
                comments.append(resp.comment)
            }
            draft = ""
        } catch {
            errorMessage = L10n.err("评论失败：", "Comment failed: ", error: error)
        }
    }

    private func requestMic() async {
        micPending = true
        do {
            try await APIService.shared.requestLiveMicAsync(roomId: room.id)
            SocketService.shared.emitLiveMicRequest(liveId: room.id)
        } catch {
            micPending = false
            errorMessage = L10n.err("申请失败：", "Request failed: ", error: error)
        }
    }

    private func endMic() async {
        try? await APIService.shared.endLiveMicAsync(roomId: room.id)
        TRTCCallEngine.shared.switchToAudience()
        isGuest = false
        guestUserId = nil
    }

    private func leaveAndDismiss() async {
        if isGuest {
            try? await APIService.shared.endLiveMicAsync(roomId: room.id)
        }
        SocketService.shared.leaveLive(room.id)
        try? await APIService.shared.leaveLiveAsync(roomId: room.id)
        TRTCCallEngine.shared.leave()
        dismiss()
    }
}
