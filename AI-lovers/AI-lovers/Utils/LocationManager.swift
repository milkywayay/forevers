import Foundation
import CoreLocation
import Combine

@MainActor
final class LocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined
    @Published var currentLocation: CLLocation?
    @Published var currentPlaceText: String = ""
    @Published var lastError: String?

    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        authorizationStatus = manager.authorizationStatus
    }

    func requestOnce() {
        lastError = nil
        let status = manager.authorizationStatus
        authorizationStatus = status
        switch status {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .restricted, .denied:
            lastError = L10n.raw("定位权限未开启", "Location permission denied", lang: L10n.lang)
        case .authorizedAlways, .authorizedWhenInUse:
            manager.requestLocation()
        @unknown default:
            lastError = L10n.raw("定位状态未知", "Unknown location status", lang: L10n.lang)
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            self.authorizationStatus = manager.authorizationStatus
            if self.authorizationStatus == .authorizedAlways || self.authorizationStatus == .authorizedWhenInUse {
                manager.requestLocation()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        Task { @MainActor in
            self.currentLocation = loc
            await self.reverseGeocode(loc)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.lastError = error.localizedDescription
        }
    }

    private func reverseGeocode(_ loc: CLLocation) async {
        do {
            // 使用当前系统语言进行地理编码
            let locale = Locale.current
            let placemarks = try await geocoder.reverseGeocodeLocation(loc, preferredLocale: locale)
            guard let p = placemarks.first else {
                currentPlaceText = ""
                return
            }
            let parts = [
                p.locality,
                p.subLocality,
                p.thoroughfare
            ].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }

            currentPlaceText = parts.prefix(3).joined(separator: " ")
        } catch {
            currentPlaceText = ""
            lastError = L10n.raw("定位解析失败", "Failed to resolve location", lang: L10n.lang)
        }
    }
}

