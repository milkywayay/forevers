import Foundation
import SwiftUI
import Combine
import AVFoundation
import CallKit

enum CallPhase: Equatable {
    case idle
    case outgoing(callId: Int, mediaType: String, peerName: String)
    case incoming(CallSocketEvent)
    case connecting(callId: Int, mediaType: String, peerName: String)
    case active(callId: Int, mediaType: String, peerName: String)
}

@MainActor
final class CallCoordinator: ObservableObject {
    static let shared = CallCoordinator()

    @Published var phase: CallPhase = .idle
    @Published var errorMessage: String?
    @Published var callSeconds: Int = 0

    private var credentials: TRTCCredentials?
    private var timer: Timer?
    private var cancellables = Set<AnyCancellable>()

    private init() {
        SocketService.shared.$callInviteEvent
            .compactMap { $0 }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] event in
                self?.handleIncoming(event)
            }
            .store(in: &cancellables)

        SocketService.shared.$callAcceptedEvent
            .compactMap { $0 }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] event in
                Task { await self?.handleAccepted(event) }
            }
            .store(in: &cancellables)

        SocketService.shared.$callRejectedEvent
            .compactMap { $0 }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] event in
                guard let self else { return }
                guard self.matchesCurrentCall(event.call_id) else { return }
                CallKitManager.shared.reportEnded(callId: event.call_id, reason: .declinedElsewhere)
                self.finishLocal(message: L10n.raw("对方已拒绝", "Call declined", lang: L10n.lang))
            }
            .store(in: &cancellables)

        SocketService.shared.$callEndedEvent
            .compactMap { $0 }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] event in
                guard let self else { return }
                guard self.matchesCurrentCall(event.call_id) else { return }
                CallKitManager.shared.reportEnded(callId: event.call_id, reason: .remoteEnded)
                self.finishLocal(message: nil)
            }
            .store(in: &cancellables)

        // Warm up CallKit provider early (no-op on Simulator).
        _ = CallKitManager.shared
    }

    private func matchesCurrentCall(_ callId: Int?) -> Bool {
        guard let callId else { return false }
        switch phase {
        case .outgoing(let id, _, _), .connecting(let id, _, _), .active(let id, _, _):
            return id == callId
        case .incoming(let event):
            return event.call_id == callId
        case .idle:
            return false
        }
    }

    var isInCall: Bool {
        if case .idle = phase { return false }
        return true
    }

    func startOutgoing(sessionId: Int, mediaType: String, peerName: String) async {
        guard !isInCall else {
            errorMessage = L10n.raw("当前已在通话中", "Already in a call", lang: L10n.lang)
            return
        }
        errorMessage = nil
        do {
            try await requestAVPermissions(video: mediaType == "video")
            let resp = try await APIService.shared.inviteCallAsync(sessionId: sessionId, mediaType: mediaType)
            credentials = resp.trtc
            phase = .outgoing(callId: resp.call.id, mediaType: mediaType, peerName: peerName)
            CallRingtonePlayer.shared.start(incoming: false, vibrate: false)
        } catch {
            errorMessage = L10n.err("发起通话失败：", "Failed to start call: ", error: error)
            phase = .idle
        }
    }

    private func handleIncoming(_ event: CallSocketEvent) {
        // 已在响铃中收到更新的邀请：替换为最新一通（避免旧 UI 卡住、新邀请被丢弃）
        if case .incoming(let existing) = phase {
            if existing.call_id == event.call_id { return }
            CallRingtonePlayer.shared.stop()
            CallKitManager.shared.reportEnded(callId: existing.call_id, reason: .unanswered)
            phase = .incoming(event)
            CallRingtonePlayer.shared.start(incoming: true, vibrate: true)
            CallKitManager.shared.reportIncoming(event: event)
            return
        }
        if isInCall { return }
        phase = .incoming(event)
        CallRingtonePlayer.shared.start(incoming: true, vibrate: true)
        CallKitManager.shared.reportIncoming(event: event)
    }

    @discardableResult
    func acceptIncoming(fromCallKit: Bool = false) async -> Bool {
        guard case .incoming(let event) = phase else { return false }
        let callId = event.call_id
        CallRingtonePlayer.shared.stop()
        let mediaType = event.media_type ?? "audio"
        let peerName = event.caller_nickname ?? L10n.raw("对方", "Peer", lang: L10n.lang)
        do {
            try await requestAVPermissions(video: mediaType == "video")
            // Permission sheet / race: call may have been cancelled while waiting.
            guard case .incoming(let still) = phase, still.call_id == callId else { return false }
            phase = .connecting(callId: callId, mediaType: mediaType, peerName: peerName)
            let resp = try await APIService.shared.acceptCallAsync(callId: callId)
            guard case .connecting(let id, _, _) = phase, id == callId else {
                TRTCCallEngine.shared.leave()
                return false
            }
            guard let token = resp.trtc else {
                throw TRTCEngineError.notConfigured
            }
            credentials = token
            try joinTRTC(token: token, video: mediaType == "video", asAnchor: true)
            guard case .connecting(let id2, _, _) = phase, id2 == callId else {
                TRTCCallEngine.shared.leave()
                return false
            }
            phase = .active(callId: callId, mediaType: mediaType, peerName: peerName)
            startTimer()
            // In-app answer while CallKit is also ringing: dismiss system UI without hanging up.
            if !fromCallKit {
                CallKitManager.shared.reportEnded(callId: callId, reason: .answeredElsewhere)
            }
            return true
        } catch {
            guard matchesCurrentCall(callId) else {
                errorMessage = L10n.err("接听失败：", "Failed to answer: ", error: error)
                return false
            }
            errorMessage = L10n.err("接听失败：", "Failed to answer: ", error: error)
            await hangup(fromCallKit: fromCallKit)
            return false
        }
    }

    func rejectIncoming(fromCallKit: Bool = false) async {
        guard case .incoming(let event) = phase else { return }
        CallRingtonePlayer.shared.stop()
        _ = try? await APIService.shared.rejectCallAsync(callId: event.call_id)
        if !fromCallKit {
            CallKitManager.shared.reportEnded(callId: event.call_id, reason: .declinedElsewhere)
        } else {
            CallKitManager.shared.clearMapping(callId: event.call_id)
        }
        phase = .idle
    }

    private func handleAccepted(_ event: CallSocketEvent) async {
        guard case .outgoing(let callId, let mediaType, let peerName) = phase,
              event.call_id == callId else { return }
        CallRingtonePlayer.shared.stop()
        do {
            phase = .connecting(callId: callId, mediaType: mediaType, peerName: peerName)
            let token: TRTCCredentials
            if let credentials {
                token = credentials
            } else {
                token = try await APIService.shared.getCallTokenAsync(callId: callId).trtc
                credentials = token
            }
            guard case .connecting(let id, _, _) = phase, id == callId else {
                TRTCCallEngine.shared.leave()
                return
            }
            try joinTRTC(token: token, video: mediaType == "video", asAnchor: true)
            guard case .connecting(let id2, _, _) = phase, id2 == callId else {
                TRTCCallEngine.shared.leave()
                return
            }
            phase = .active(callId: callId, mediaType: mediaType, peerName: peerName)
            startTimer()
        } catch {
            guard matchesCurrentCall(callId) else { return }
            errorMessage = L10n.err("接通失败：", "Failed to connect: ", error: error)
            await hangup()
        }
    }

    func cancelOutgoing() async {
        guard case .outgoing(let callId, _, _) = phase else { return }
        CallRingtonePlayer.shared.stop()
        _ = try? await APIService.shared.cancelCallAsync(callId: callId)
        CallKitManager.shared.reportEnded(callId: callId, reason: .unanswered)
        finishLocal(message: nil)
    }

    func hangup(fromCallKit: Bool = false) async {
        let callId: Int?
        switch phase {
        case .outgoing(let id, _, _), .connecting(let id, _, _), .active(let id, _, _):
            callId = id
        case .incoming(let e):
            callId = e.call_id
        case .idle:
            callId = nil
        }
        if let callId {
            _ = try? await APIService.shared.hangupCallAsync(callId: callId)
            if !fromCallKit {
                CallKitManager.shared.requestEnd(callId: callId)
            } else {
                CallKitManager.shared.clearMapping(callId: callId)
            }
        }
        finishLocal(message: nil)
    }

    private func joinTRTC(token: TRTCCredentials, video: Bool, asAnchor: Bool) throws {
        // 进房前强制重建通话音频会话（避免录音等场景 deactivate 后听不到远端）
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(
            .playAndRecord,
            mode: .voiceChat,
            options: [.defaultToSpeaker, .allowBluetooth, .allowBluetoothA2DP]
        )
        try session.setActive(true)
        try TRTCCallEngine.shared.join(credentials: token, asAnchor: asAnchor, enableVideo: video)
    }

    private func finishLocal(message: String?) {
        CallRingtonePlayer.shared.stop()
        stopTimer()
        TRTCCallEngine.shared.leave()
        credentials = nil
        phase = .idle
        if let message {
            errorMessage = message
        }
    }

    private func startTimer() {
        stopTimer()
        callSeconds = 0
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.callSeconds += 1
            }
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
        callSeconds = 0
    }

    private func requestAVPermissions(video: Bool) async throws {
        let micGranted = await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
            AVAudioSession.sharedInstance().requestRecordPermission { cont.resume(returning: $0) }
        }
        guard micGranted else {
            throw TRTCEngineError.joinFailed(L10n.raw("需要麦克风权限", "Microphone permission required", lang: L10n.lang))
        }
        if video {
            let camGranted = await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
                AVCaptureDevice.requestAccess(for: .video) { cont.resume(returning: $0) }
            }
            guard camGranted else {
                throw TRTCEngineError.joinFailed(L10n.raw("需要摄像头权限", "Camera permission required", lang: L10n.lang))
            }
        }
    }
}
