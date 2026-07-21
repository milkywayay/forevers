import Foundation
import SwiftUI
import UIKit
import Combine
import AVFoundation
#if canImport(TXLiteAVSDK_TRTC)
import TXLiteAVSDK_TRTC
#endif

enum TRTCEngineError: LocalizedError {
    case sdkMissing
    case notConfigured
    case joinFailed(String)

    var errorDescription: String? {
        switch self {
        case .sdkMissing:
            return "未集成腾讯云 TRTC SDK，请在 Xcode 添加 TRTC_SwiftPM"
        case .notConfigured:
            return "音视频服务未配置（TRTC）"
        case .joinFailed(let msg):
            return msg
        }
    }
}

/// 腾讯云 TRTC 引擎封装（1v1 通话 + 直播共用）
@MainActor
final class TRTCCallEngine: NSObject, ObservableObject {
    static let shared = TRTCCallEngine()

    @Published var isJoined = false
    @Published var remoteUserId: String?
    /// 直播连麦等多远端
    @Published var remoteVideoUserIds: [String] = []
    @Published var isRemoteVideoAvailable = false
    @Published var isMuted = false
    @Published var isSpeakerOn = true
    @Published var isVideoEnabled = true
    @Published var isAnchorRole = false
    @Published var lastError: String?

#if canImport(TXLiteAVSDK_TRTC)
    private var trtc: TRTCCloud?
#endif
    /// SwiftUI 远端渲染视图，等 onUserVideoAvailable 后再绑
    private weak var remoteRenderView: UIView?
    private weak var localRenderView: UIView?

    private(set) var currentRoomId: UInt32 = 0
    private(set) var currentUserId: String = ""

    func join(
        credentials: TRTCCredentials,
        asAnchor: Bool,
        enableVideo: Bool,
        isLive: Bool = false
    ) throws {
#if canImport(TXLiteAVSDK_TRTC)
        try configureAudioSession()

        // 避免直播/通话串房：进房前先退出旧房间
        if isJoined {
            leave()
        }

        let cloud = TRTCCloud.sharedInstance()
        cloud.delegate = self
        trtc = cloud

        let params = TRTCParams()
        params.sdkAppId = UInt32(credentials.sdk_app_id)
        params.userId = credentials.user_id
        params.userSig = credentials.user_sig
        // roomId 与 strRoomId 互斥：通话用数字房号，直播优先字符串房号
        if isLive, let str = credentials.str_room_id, !str.isEmpty {
            params.roomId = 0
            params.strRoomId = str
        } else {
            params.roomId = UInt32(max(0, credentials.room_id))
            params.strRoomId = ""
        }
        params.role = asAnchor ? .anchor : .audience

        currentRoomId = params.roomId
        currentUserId = credentials.user_id
        isMuted = false
        isSpeakerOn = true
        isVideoEnabled = enableVideo
        isRemoteVideoAvailable = false
        remoteUserId = nil
        remoteVideoUserIds = []
        isAnchorRole = asAnchor

        // 自动接收远端音视频
        cloud.setDefaultStreamRecvMode(true, video: true)

        if asAnchor {
            if enableVideo {
                if let localRenderView {
                    cloud.startLocalPreview(true, view: localRenderView)
                } else {
                    cloud.startLocalPreview(true, view: nil)
                }
            } else {
                cloud.stopLocalPreview()
            }
            cloud.startLocalAudio(.speech)
        } else {
            cloud.stopLocalPreview()
            cloud.stopLocalAudio()
        }
        let scene: TRTCAppScene
        if isLive {
            scene = .LIVE
        } else {
            scene = enableVideo ? .videoCall : .audioCall
        }
        cloud.enterRoom(params, appScene: scene)
        cloud.setAudioRoute(.modeSpeakerphone)
        cloud.muteAllRemoteAudio(false)
#else
        _ = (credentials, asAnchor, enableVideo, isLive)
        throw TRTCEngineError.sdkMissing
#endif
    }

    private func configureAudioSession() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(
            .playAndRecord,
            mode: .voiceChat,
            options: [.defaultToSpeaker, .allowBluetooth, .allowBluetoothA2DP]
        )
        try session.setActive(true, options: [])
    }

    func leave() {
#if canImport(TXLiteAVSDK_TRTC)
        for uid in remoteVideoUserIds {
            trtc?.stopRemoteView(uid, streamType: .big)
        }
        if let uid = remoteUserId {
            trtc?.stopRemoteView(uid, streamType: .big)
        }
        trtc?.stopLocalAudio()
        trtc?.stopLocalPreview()
        trtc?.exitRoom()
        remoteUserId = nil
        remoteVideoUserIds = []
        isRemoteVideoAvailable = false
        remoteRenderView = nil
        isJoined = false
        isAnchorRole = false
#endif
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// 直播连麦：升为主播（开麦+预览）
    func switchToAnchor(enableVideo: Bool = true) {
#if canImport(TXLiteAVSDK_TRTC)
        trtc?.switch(.anchor)
        isAnchorRole = true
        isVideoEnabled = enableVideo
        if enableVideo {
            if let localRenderView {
                trtc?.startLocalPreview(true, view: localRenderView)
            } else {
                trtc?.startLocalPreview(true, view: nil)
            }
        }
        trtc?.startLocalAudio(.speech)
#endif
    }

    /// 结束连麦：降为观众
    func switchToAudience() {
#if canImport(TXLiteAVSDK_TRTC)
        trtc?.stopLocalAudio()
        trtc?.stopLocalPreview()
        trtc?.switch(.audience)
        isAnchorRole = false
        isVideoEnabled = false
#endif
    }

    func toggleMute() {
        isMuted.toggle()
#if canImport(TXLiteAVSDK_TRTC)
        trtc?.muteLocalAudio(isMuted)
#endif
    }

    func toggleSpeaker() {
        isSpeakerOn.toggle()
#if canImport(TXLiteAVSDK_TRTC)
        trtc?.setAudioRoute(isSpeakerOn ? .modeSpeakerphone : .modeEarpiece)
#endif
    }

    func switchCamera() {
#if canImport(TXLiteAVSDK_TRTC)
        trtc?.getDeviceManager().switchCamera(!((trtc?.getDeviceManager().isFrontCamera()) ?? true))
#endif
    }

    func bindLocalVideo(to view: UIView) {
        localRenderView = view
#if canImport(TXLiteAVSDK_TRTC)
        trtc?.startLocalPreview(true, view: view)
#endif
    }

    func bindRemoteVideo(userId: String, to view: UIView) {
        remoteRenderView = view
#if canImport(TXLiteAVSDK_TRTC)
        trtc?.startRemoteView(userId, streamType: .big, view: view)
        trtc?.muteRemoteAudio(userId, mute: false)
#endif
    }

    func destroy() {
        leave()
#if canImport(TXLiteAVSDK_TRTC)
        TRTCCloud.destroySharedInstance()
        trtc = nil
#endif
    }
}

#if canImport(TXLiteAVSDK_TRTC)
extension TRTCCallEngine: TRTCCloudDelegate {
    nonisolated func onEnterRoom(_ result: Int) {
        Task { @MainActor in
            self.isJoined = result >= 0
            if result < 0 {
                self.lastError = "进入房间失败(\(result))"
            }
        }
    }

    nonisolated func onRemoteUserEnterRoom(_ userId: String) {
        Task { @MainActor in
            self.remoteUserId = userId
            if !self.remoteVideoUserIds.contains(userId) {
                self.remoteVideoUserIds.append(userId)
            }
#if canImport(TXLiteAVSDK_TRTC)
            self.trtc?.muteRemoteAudio(userId, mute: false)
#endif
        }
    }

    nonisolated func onRemoteUserLeaveRoom(_ userId: String, reason: Int) {
        Task { @MainActor in
            if self.remoteUserId == userId {
                self.remoteUserId = nil
                self.isRemoteVideoAvailable = false
            }
            self.remoteVideoUserIds.removeAll { $0 == userId }
        }
    }

    nonisolated func onUserVideoAvailable(_ userId: String, available: Bool) {
        Task { @MainActor in
            self.remoteUserId = userId
            self.isRemoteVideoAvailable = available
            if available {
                if !self.remoteVideoUserIds.contains(userId) {
                    self.remoteVideoUserIds.append(userId)
                }
            } else {
                self.remoteVideoUserIds.removeAll { $0 == userId }
            }
#if canImport(TXLiteAVSDK_TRTC)
            if available {
                if let view = self.remoteRenderView {
                    self.trtc?.startRemoteView(userId, streamType: .big, view: view)
                }
                self.trtc?.muteRemoteAudio(userId, mute: false)
            } else {
                self.trtc?.stopRemoteView(userId, streamType: .big)
            }
#endif
        }
    }

    nonisolated func onUserAudioAvailable(_ userId: String, available: Bool) {
        Task { @MainActor in
            if self.remoteUserId == nil {
                self.remoteUserId = userId
            }
#if canImport(TXLiteAVSDK_TRTC)
            if available {
                self.trtc?.muteRemoteAudio(userId, mute: false)
            }
#endif
        }
    }

    nonisolated func onError(_ errCode: TXLiteAVError, errMsg: String?, extInfo: [AnyHashable: Any]?) {
        Task { @MainActor in
            self.lastError = errMsg ?? "TRTC error \(errCode.rawValue)"
        }
    }
}
#endif

struct TRTCVideoView: UIViewRepresentable {
    var userId: String?
    var isLocal: Bool

    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.backgroundColor = .black
        v.isUserInteractionEnabled = false
        return v
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        if isLocal {
            TRTCCallEngine.shared.bindLocalVideo(to: uiView)
        } else if let userId, !userId.isEmpty {
            TRTCCallEngine.shared.bindRemoteVideo(userId: userId, to: uiView)
        }
    }
}

/// 兼容旧命名，避免散落引用遗漏
typealias AgoraCallEngine = TRTCCallEngine
typealias AgoraVideoView = TRTCVideoView
typealias AgoraEngineError = TRTCEngineError
typealias AgoraTokenInfo = TRTCCredentials
