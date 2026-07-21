import Foundation
import AVFoundation
import AudioToolbox
import UIKit

enum CallRingtoneOption: String, CaseIterable, Identifiable {
    case classic
    case bright
    case soft
    case pulse

    var id: String { rawValue }

    var displayNameZH: String {
        switch self {
        case .classic: return "经典"
        case .bright: return "清亮"
        case .soft: return "柔和"
        case .pulse: return "律动"
        }
    }

    var displayNameEN: String {
        switch self {
        case .classic: return "Classic"
        case .bright: return "Bright"
        case .soft: return "Soft"
        case .pulse: return "Pulse"
        }
    }

    func title(langIsEnglish: Bool) -> String {
        langIsEnglish ? displayNameEN : displayNameZH
    }

    var resourceName: String {
        switch self {
        case .classic: return "ringtone_classic"
        case .bright: return "ringtone_bright"
        case .soft: return "ringtone_soft"
        case .pulse: return "ringtone_pulse"
        }
    }
}

/// 来电/呼叫持续铃声 + 震动
@MainActor
final class CallRingtonePlayer: NSObject {
    static let shared = CallRingtonePlayer()

    private static let preferenceKey = "call_ringtone_option"

    private var player: AVAudioPlayer?
    private var vibrateTimer: Timer?
    private var isPlaying = false

    var selectedRingtone: CallRingtoneOption {
        get {
            let raw = UserDefaults.standard.string(forKey: Self.preferenceKey) ?? CallRingtoneOption.classic.rawValue
            return CallRingtoneOption(rawValue: raw) ?? .classic
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: Self.preferenceKey)
        }
    }

    /// - Parameters:
    ///   - incoming: 来电用用户选择的铃声；呼出用回铃音
    ///   - vibrate: 是否震动（来电默认开）
    func start(incoming: Bool, vibrate: Bool = true) {
        stop()
        isPlaying = true
        configureSessionForRingtone()

        let name = incoming ? selectedRingtone.resourceName : "ringtone_ringback"
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav") else {
            // 资源缺失时仍保持震动提醒
            if vibrate { startVibrateLoop() }
            return
        }
        do {
            let p = try AVAudioPlayer(contentsOf: url)
            p.numberOfLoops = -1
            p.volume = incoming ? 1.0 : 0.55
            p.prepareToPlay()
            p.play()
            player = p
        } catch {
            print("🔔 [CallRingtone] play failed: \(error.localizedDescription)")
        }
        if vibrate {
            startVibrateLoop()
        }
    }

    func stop() {
        isPlaying = false
        player?.stop()
        player = nil
        vibrateTimer?.invalidate()
        vibrateTimer = nil
    }

    func preview(_ option: CallRingtoneOption) {
        stop()
        configureSessionForRingtone()
        guard let url = Bundle.main.url(forResource: option.resourceName, withExtension: "wav") else { return }
        do {
            let p = try AVAudioPlayer(contentsOf: url)
            p.numberOfLoops = 0
            p.volume = 1.0
            p.delegate = self
            p.prepareToPlay()
            p.play()
            player = p
        } catch {
            print("🔔 [CallRingtone] preview failed: \(error.localizedDescription)")
        }
    }

    private func configureSessionForRingtone() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [.duckOthers])
            try session.setActive(true)
        } catch {
            // 忽略：后续通话会重建 playAndRecord
        }
    }

    private func startVibrateLoop() {
        vibrateTimer?.invalidate()
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        vibrateTimer = Timer.scheduledTimer(withTimeInterval: 1.6, repeats: true) { _ in
            AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        }
    }
}

extension CallRingtonePlayer: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            if self.player === player {
                self.player = nil
            }
        }
    }
}
