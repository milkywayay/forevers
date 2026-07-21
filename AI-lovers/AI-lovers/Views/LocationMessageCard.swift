import SwiftUI
import MapKit

struct ParsedLocationPayload: Equatable {
    let name: String
    let latitude: Double
    let longitude: Double

    /// 新格式：`📍|name|lat|lon`；兼容旧纯文本 `name (lat, lon)` / `lat, lon`
    static func parse(_ content: String) -> ParsedLocationPayload? {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("📍|") {
            let parts = trimmed.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            guard parts.count >= 4,
                  let lat = Double(parts[2]),
                  let lon = Double(parts[3]) else { return nil }
            let name = parts[1].isEmpty ? L10n.raw("位置", "Location", lang: L10n.lang) : parts[1]
            return ParsedLocationPayload(name: name, latitude: lat, longitude: lon)
        }
        // name (12.34567, 98.76543)
        if let open = trimmed.lastIndex(of: "("),
           let close = trimmed.lastIndex(of: ")"),
           open < close {
            let name = String(trimmed[..<open]).trimmingCharacters(in: .whitespaces)
            let coords = String(trimmed[trimmed.index(after: open)..<close])
            let nums = coords.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            if nums.count == 2, let lat = Double(nums[0]), let lon = Double(nums[1]) {
                return ParsedLocationPayload(
                    name: name.isEmpty ? L10n.raw("位置", "Location", lang: L10n.lang) : name,
                    latitude: lat,
                    longitude: lon
                )
            }
        }
        let nums = trimmed.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        if nums.count == 2, let lat = Double(nums[0]), let lon = Double(nums[1]) {
            return ParsedLocationPayload(
                name: L10n.raw("位置", "Location", lang: L10n.lang),
                latitude: lat,
                longitude: lon
            )
        }
        return nil
    }

    static func encode(name: String?, latitude: Double, longitude: Double) -> String {
        let n = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return "📍|\(n)|\(String(format: "%.6f", latitude))|\(String(format: "%.6f", longitude))"
    }
}

struct LocationMessageCard: View {
    let payload: ParsedLocationPayload
    var compact: Bool = false

    @EnvironmentObject var languageSettings: AppLanguageSettings
    @State private var showPreview = false

    private var region: MKCoordinateRegion {
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: payload.latitude, longitude: payload.longitude),
            span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
        )
    }

    var body: some View {
        Button {
            showPreview = true
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Map(coordinateRegion: .constant(region), annotationItems: [LocPin(payload)]) { pin in
                    MapMarker(coordinate: pin.coordinate)
                }
                .frame(height: compact ? 88 : 120)
                .allowsHitTesting(false)

                VStack(alignment: .leading, spacing: 4) {
                    Text(payload.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(2)
                    Text(String(format: "%.5f, %.5f", payload.latitude, payload.longitude))
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.systemBackground))
            }
            .frame(width: compact ? 200 : 240)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showPreview) {
            LocationPreviewSheet(payload: payload)
                .environmentObject(languageSettings)
        }
    }
}

private struct LocPin: Identifiable {
    let id = UUID()
    let coordinate: CLLocationCoordinate2D
    init(_ p: ParsedLocationPayload) {
        coordinate = CLLocationCoordinate2D(latitude: p.latitude, longitude: p.longitude)
    }
}

struct LocationPreviewSheet: View {
    let payload: ParsedLocationPayload
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var languageSettings: AppLanguageSettings

    private var region: MKCoordinateRegion {
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: payload.latitude, longitude: payload.longitude),
            span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)
        )
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Map(coordinateRegion: .constant(region), annotationItems: [LocPin(payload)]) { pin in
                    MapMarker(coordinate: pin.coordinate)
                }
                .ignoresSafeArea(edges: .bottom)

                VStack(alignment: .leading, spacing: 12) {
                    Text(payload.name)
                        .font(.headline)
                    Button {
                        openInMaps()
                    } label: {
                        Label(
                            L10n.raw("在地图中打开", "Open in Maps", lang: languageSettings.current),
                            systemImage: "map"
                        )
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 12).fill(AppTheme.accentGreen))
                        .foregroundColor(.white)
                    }
                    .buttonStyle(.plain)
                }
                .padding()
                .background(AppTheme.cardBackground)
            }
            .navigationTitle(L10n.raw("位置", "Location", lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.raw("关闭", "Close", lang: languageSettings.current)) { dismiss() }
                }
            }
        }
    }

    private func openInMaps() {
        let q = payload.name.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let urlStr = "http://maps.apple.com/?ll=\(payload.latitude),\(payload.longitude)&q=\(q)"
        if let url = URL(string: urlStr) {
            UIApplication.shared.open(url)
        }
    }
}

/// 朋友圈等场景的可点位置条
struct LocationChipButton: View {
    let text: String
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @State private var showPreview = false

    var body: some View {
        Button {
            if ParsedLocationPayload.parse(text) != nil || text.contains(",") {
                showPreview = true
            }
        } label: {
            Label(displayName, systemImage: "location.fill")
                .font(.system(size: 12))
                .foregroundColor(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.black.opacity(0.35))
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showPreview) {
            if let p = ParsedLocationPayload.parse(text) {
                LocationPreviewSheet(payload: p)
                    .environmentObject(languageSettings)
            } else {
                Text(text).padding()
            }
        }
    }

    private var displayName: String {
        if let p = ParsedLocationPayload.parse(text) { return p.name }
        if text.contains("(") {
            return String(text.split(separator: "(").first ?? Substring(text)).trimmingCharacters(in: .whitespaces)
        }
        return text
    }
}
