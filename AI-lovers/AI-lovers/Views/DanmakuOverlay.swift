import SwiftUI

private struct DanmakuItem: Identifiable {
    let id = UUID()
    let text: String
    let lane: Int
    let duration: Double
}

struct DanmakuOverlay: View {
    let texts: [String]
    let enabled: Bool

    @State private var items: [DanmakuItem] = []

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(items) { item in
                    DanmakuText(
                        text: item.text,
                        lane: item.lane,
                        duration: item.duration,
                        width: geo.size.width,
                        onDone: { remove(item) }
                    )
                }
            }
        }
        .allowsHitTesting(false)
        .task(id: enabled) {
            items.removeAll()
            guard enabled else { return }
            while !Task.isCancelled {
                let sample = texts.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                if !sample.isEmpty {
                    let item = DanmakuItem(
                        text: sample.randomElement() ?? "",
                        lane: Int.random(in: 0..<8),
                        duration: Double.random(in: 4.8...7.6)
                    )
                    await MainActor.run {
                        items.append(item)
                        if items.count > 50 {
                            items.removeFirst()
                        }
                    }
                }
                try? await Task.sleep(nanoseconds: 900_000_000)
            }
        }
    }

    private func remove(_ item: DanmakuItem) {
        items.removeAll { $0.id == item.id }
    }
}

private struct DanmakuText: View {
    let text: String
    let lane: Int
    let duration: Double
    let width: CGFloat
    let onDone: () -> Void

    @State private var offsetX: CGFloat = 0

    var body: some View {
        Text(text)
            .font(.system(size: 14, weight: .medium))
            .foregroundColor(.white)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.black.opacity(0.35))
            .clipShape(Capsule())
            .offset(x: offsetX, y: CGFloat(120 + lane * 34))
            .onAppear {
                offsetX = width + 40
                withAnimation(.linear(duration: duration)) {
                    offsetX = -width - 120
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
                    onDone()
                }
            }
    }
}
