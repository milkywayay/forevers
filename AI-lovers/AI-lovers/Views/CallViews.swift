import SwiftUI

struct CallOverlayHost: View {
    @ObservedObject var coordinator = CallCoordinator.shared
    @ObservedObject var engine = TRTCCallEngine.shared
    @EnvironmentObject var languageSettings: AppLanguageSettings

    var body: some View {
        Group {
            switch coordinator.phase {
            case .idle:
                EmptyView()
            case .outgoing(_, let mediaType, let peerName):
                CallRingingView(
                    title: peerName,
                    subtitle: mediaType == "video"
                        ? L10n.raw("正在等待对方接听（视频）…", "Calling (video)…", lang: languageSettings.current)
                        : L10n.raw("正在等待对方接听…", "Calling…", lang: languageSettings.current),
                    isIncoming: false,
                    onAccept: {},
                    onDecline: { Task { await coordinator.cancelOutgoing() } }
                )
            case .incoming(let event):
                CallRingingView(
                    title: event.caller_nickname ?? L10n.raw("来电", "Incoming call", lang: languageSettings.current),
                    subtitle: (event.media_type == "video")
                        ? L10n.raw("邀请你视频通话", "Video call", lang: languageSettings.current)
                        : L10n.raw("邀请你语音通话", "Voice call", lang: languageSettings.current),
                    isIncoming: true,
                    onAccept: { Task { await coordinator.acceptIncoming() } },
                    onDecline: { Task { await coordinator.rejectIncoming() } }
                )
            case .connecting(_, let mediaType, let peerName):
                ActiveCallView(
                    peerName: peerName,
                    mediaType: mediaType,
                    statusText: L10n.raw("连接中…", "Connecting…", lang: languageSettings.current),
                    seconds: coordinator.callSeconds,
                    engine: engine,
                    onHangup: { Task { await coordinator.hangup() } }
                )
            case .active(_, let mediaType, let peerName):
                ActiveCallView(
                    peerName: peerName,
                    mediaType: mediaType,
                    statusText: formatDuration(coordinator.callSeconds),
                    seconds: coordinator.callSeconds,
                    engine: engine,
                    onHangup: { Task { await coordinator.hangup() } }
                )
            }
        }
        .animation(.easeInOut(duration: 0.2), value: coordinator.isInCall)
    }

    private func formatDuration(_ s: Int) -> String {
        let m = s / 60
        let r = s % 60
        return String(format: "%d:%02d", m, r)
    }
}

struct CallRingingView: View {
    var title: String
    var subtitle: String
    var isIncoming: Bool
    var onAccept: () -> Void
    var onDecline: () -> Void
    @State private var pulse = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.92).ignoresSafeArea()
            VStack(spacing: 28) {
                Spacer()
                ZStack {
                    Circle()
                        .stroke(Color.green.opacity(0.35), lineWidth: 2)
                        .frame(width: 140, height: 140)
                        .scaleEffect(pulse ? 1.25 : 0.92)
                        .opacity(pulse ? 0.15 : 0.55)
                    Circle()
                        .stroke(Color.teal.opacity(0.4), lineWidth: 2)
                        .frame(width: 120, height: 120)
                        .scaleEffect(pulse ? 1.15 : 0.95)
                        .opacity(pulse ? 0.2 : 0.6)
                    Circle()
                        .fill(LinearGradient(colors: [.green, .teal], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 96, height: 96)
                        .overlay(
                            Text(title.prefix(1).uppercased())
                                .font(.system(size: 40, weight: .bold))
                                .foregroundColor(.white)
                        )
                        .shadow(color: .green.opacity(0.45), radius: pulse ? 18 : 8)
                }
                .animation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true), value: pulse)
                Text(title)
                    .font(.title2.bold())
                    .foregroundColor(.white)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(0.75))
                if isIncoming {
                    HStack(spacing: 6) {
                        Image(systemName: "bell.fill")
                            .foregroundColor(.white.opacity(0.7))
                        Text(CallRingtonePlayer.shared.selectedRingtone.title(langIsEnglish: false) + " · 持续响铃中")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.55))
                    }
                }
                Spacer()
                HStack(spacing: 48) {
                    callCircleButton(systemName: "phone.down.fill", color: .red, action: onDecline)
                    if isIncoming {
                        callCircleButton(systemName: "phone.fill", color: .green, action: onAccept)
                    }
                }
                .padding(.bottom, 48)
            }
        }
        .onAppear { pulse = true }
    }

    private func callCircleButton(systemName: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 28, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 68, height: 68)
                .background(Circle().fill(color))
        }
        .buttonStyle(.plain)
    }
}

struct ActiveCallView: View {
    var peerName: String
    var mediaType: String
    var statusText: String
    var seconds: Int
    @ObservedObject var engine: TRTCCallEngine
    var onHangup: () -> Void

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if mediaType == "video" {
                if let uid = engine.remoteUserId, engine.isRemoteVideoAvailable || engine.isJoined {
                    TRTCVideoView(userId: uid, isLocal: false)
                        .ignoresSafeArea()
                        .id("remote-\(uid)-\(engine.isRemoteVideoAvailable)")
                } else {
                    Color.black.ignoresSafeArea()
                        .overlay(
                            Text("等待对方画面…")
                                .foregroundColor(.white.opacity(0.7))
                        )
                }
                VStack {
                    HStack {
                        Spacer()
                        TRTCVideoView(userId: nil, isLocal: true)
                            .frame(width: 110, height: 160)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .padding()
                    }
                    Spacer()
                }
            } else {
                VStack(spacing: 16) {
                    Spacer()
                    Circle()
                        .fill(Color.green.opacity(0.85))
                        .frame(width: 100, height: 100)
                        .overlay(
                            Text(peerName.prefix(1).uppercased())
                                .font(.largeTitle.bold())
                                .foregroundColor(.white)
                        )
                    Text(peerName).font(.title2.bold()).foregroundColor(.white)
                    Text(statusText).foregroundColor(.white.opacity(0.7))
                    Spacer()
                }
            }

            VStack {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(peerName).font(.headline).foregroundColor(.white)
                        Text(statusText).font(.caption).foregroundColor(.white.opacity(0.75))
                    }
                    Spacer()
                }
                .padding()
                Spacer()
                HStack(spacing: 28) {
                    controlButton(engine.isMuted ? "mic.slash.fill" : "mic.fill") {
                        engine.toggleMute()
                    }
                    controlButton(engine.isSpeakerOn ? "speaker.wave.2.fill" : "speaker.fill") {
                        engine.toggleSpeaker()
                    }
                    if mediaType == "video" {
                        controlButton("camera.rotate.fill") {
                            engine.switchCamera()
                        }
                    }
                    Button(action: onHangup) {
                        Image(systemName: "phone.down.fill")
                            .font(.system(size: 26, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 64, height: 64)
                            .background(Circle().fill(Color.red))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.bottom, 40)
            }
        }
    }

    private func controlButton(_ systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 52, height: 52)
                .background(Circle().fill(Color.white.opacity(0.18)))
        }
        .buttonStyle(.plain)
    }
}
