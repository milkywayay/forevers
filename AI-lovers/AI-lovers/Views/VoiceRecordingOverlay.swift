import SwiftUI

struct VoiceRecordingOverlay: View {
    let duration: TimeInterval
    let isCancelled: Bool
    let audioLevels: [CGFloat]
    let themeColor: Color
    let lang: AppLanguage

    @State private var pulse = false

    private var accent: Color { isCancelled ? .red : themeColor }

    private var timeText: String {
        let sec = Int(duration)
        return String(format: "%d:%02d", sec / 60, sec % 60)
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()

            VStack(spacing: 20) {
                ZStack {
                    Circle()
                        .stroke(accent.opacity(0.25), lineWidth: 2)
                        .frame(width: pulse ? 96 : 72, height: pulse ? 96 : 72)
                        .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: pulse)

                    Circle()
                        .fill(accent.opacity(0.15))
                        .frame(width: 64, height: 64)

                    Image(systemName: isCancelled ? "xmark" : "mic.fill")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundColor(accent)
                        .scaleEffect(pulse ? 1.08 : 0.94)
                        .animation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true), value: pulse)
                }

                Text(timeText)
                    .font(.system(size: 36, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(.white)

                VoiceWaveformView(levels: audioLevels, color: accent)

                Text(isCancelled
                     ? L10n.raw("松开手指，取消发送", "Release to cancel", lang: lang)
                     : L10n.raw("松开发送 · 上滑取消", "Release to send · Swipe up to cancel", lang: lang))
                    .font(.subheadline)
                    .foregroundColor(isCancelled ? .red : .white.opacity(0.9))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }
            .padding(.vertical, 32)
            .padding(.horizontal, 28)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(accent.opacity(0.35), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.25), radius: 24, y: 8)
            .padding(.horizontal, 32)
        }
        .onAppear { pulse = true }
        .onDisappear { pulse = false }
        .transition(.opacity.combined(with: .scale(scale: 0.92)))
    }
}

struct VoiceWaveformView: View {
    let levels: [CGFloat]
    let color: Color

    var body: some View {
        HStack(alignment: .center, spacing: 4) {
            ForEach(Array(levels.enumerated()), id: \.offset) { _, level in
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(color)
                    .frame(width: 4, height: max(8, 44 * level))
                    .animation(.easeOut(duration: 0.08), value: level)
            }
        }
        .frame(height: 48)
    }
}
