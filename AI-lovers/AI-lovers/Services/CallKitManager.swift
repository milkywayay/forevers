import Foundation
import CallKit
import AVFoundation
import UIKit

/// Bridges CallKit (system incoming-call UI) with `CallCoordinator` / TRTC.
/// On Simulator, CallKit may be unavailable or behave inconsistently — all entry points are guarded.
@MainActor
final class CallKitManager: NSObject {
    static let shared = CallKitManager()

    private var provider: CXProvider?
    private let callController = CXCallController()
    private var uuidByCallId: [Int: UUID] = [:]
    private var callIdByUUID: [UUID: Int] = [:]
    private var isConfigured = false

    /// CallKit is unreliable on Simulator; skip reporting there.
    var isAvailable: Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        return true
        #endif
    }

    private override init() {
        super.init()
        configureIfNeeded()
    }

    private func configureIfNeeded() {
        guard isAvailable, !isConfigured else { return }
        let config = CXProviderConfiguration()
        config.supportsVideo = true
        config.maximumCallsPerCallGroup = 1
        config.supportedHandleTypes = [.generic]
        if let icon = UIImage(systemName: "phone.fill") {
            config.iconTemplateImageData = icon.pngData()
        }
        let provider = CXProvider(configuration: config)
        provider.setDelegate(self, queue: nil)
        self.provider = provider
        isConfigured = true
    }

    // MARK: - Report / sync

    func reportIncoming(event: CallSocketEvent) {
        guard isAvailable else { return }
        configureIfNeeded()
        guard let provider else { return }
        let callId = event.call_id
        if uuidByCallId[callId] != nil { return }

        let uuid = UUID()
        uuidByCallId[callId] = uuid
        callIdByUUID[uuid] = callId

        let update = CXCallUpdate()
        let name = event.caller_nickname?.trimmingCharacters(in: .whitespacesAndNewlines)
        update.localizedCallerName = (name?.isEmpty == false) ? name : "Incoming Call"
        update.hasVideo = (event.media_type == "video")
        update.supportsHolding = false
        update.supportsGrouping = false
        update.supportsUngrouping = false
        update.supportsDTMF = false

        provider.reportNewIncomingCall(with: uuid, update: update) { [weak self] error in
            guard let self else { return }
            if let error {
                print("⚠️ [CallKit] report incoming failed: \(error.localizedDescription)")
                Task { @MainActor in
                    self.forget(callId: callId)
                }
            }
        }
    }

    func reportEnded(callId: Int, reason: CXCallEndedReason = .remoteEnded) {
        guard isAvailable, let uuid = uuidByCallId[callId] else { return }
        provider?.reportCall(with: uuid, endedAt: Date(), reason: reason)
        forget(callId: callId)
    }

    /// Clear UUID mapping without reporting (CallKit already ended via CXEndCallAction).
    func clearMapping(callId: Int) {
        forget(callId: callId)
    }

    /// End CallKit UI when user hangs up / rejects from in-app overlay.
    func requestEnd(callId: Int) {
        guard isAvailable, let uuid = uuidByCallId[callId] else { return }
        let end = CXEndCallAction(call: uuid)
        let transaction = CXTransaction(action: end)
        callController.request(transaction) { [weak self] error in
            guard let self else { return }
            if let error {
                print("⚠️ [CallKit] end request: \(error.localizedDescription)")
                Task { @MainActor in self.forget(callId: callId) }
            }
        }
    }

    fileprivate func forget(callId: Int) {
        if let uuid = uuidByCallId.removeValue(forKey: callId) {
            callIdByUUID.removeValue(forKey: uuid)
        }
    }

    fileprivate func callId(for uuid: UUID) -> Int? {
        callIdByUUID[uuid]
    }
}

// MARK: - CXProviderDelegate

extension CallKitManager: CXProviderDelegate {
    nonisolated func providerDidReset(_ provider: CXProvider) {
        Task { @MainActor in
            self.uuidByCallId.removeAll()
            self.callIdByUUID.removeAll()
            await CallCoordinator.shared.hangup(fromCallKit: true)
        }
    }

    nonisolated func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
        Task { @MainActor in
            guard let callId = self.callId(for: action.callUUID) else {
                action.fail()
                return
            }
            let ok = await CallCoordinator.shared.acceptIncoming(fromCallKit: true)
            let phaseOk: Bool = {
                switch CallCoordinator.shared.phase {
                case .active(let id, _, _), .connecting(let id, _, _):
                    return id == callId
                default:
                    return false
                }
            }()
            if ok, phaseOk {
                action.fulfill()
            } else {
                action.fail()
                self.reportEnded(callId: callId, reason: .failed)
                self.clearMapping(callId: callId)
            }
        }
    }

    nonisolated func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
        Task { @MainActor in
            if let callId = self.callId(for: action.callUUID) {
                self.forget(callId: callId)
            }
            switch CallCoordinator.shared.phase {
            case .incoming:
                await CallCoordinator.shared.rejectIncoming(fromCallKit: true)
            case .outgoing, .connecting, .active:
                await CallCoordinator.shared.hangup(fromCallKit: true)
            case .idle:
                break
            }
            action.fulfill()
        }
    }

    nonisolated func provider(_ provider: CXProvider, perform action: CXStartCallAction) {
        action.fulfill()
    }

    nonisolated func provider(_ provider: CXProvider, didActivate audioSession: AVAudioSession) {
        _ = audioSession
    }
}
