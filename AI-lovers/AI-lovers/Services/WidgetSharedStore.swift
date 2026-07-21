import Foundation

/*
 WidgetSharedStore — shared unread + affinity snapshot for a future Widget Extension.

 How to add a Widget target later:
 1. Xcode → File → New → Target → Widget Extension
 2. Enable App Group capability on BOTH the main app and the widget:
    - group.com.milkyway.forevers
    (matches PRODUCT_BUNDLE_IDENTIFIER prefix com.milkyway.forevers)
 3. In the widget, read via:
    UserDefaults(suiteName: WidgetSharedStore.appGroupId)
 4. Keys: see `Keys` below. Refresh timeline when app writes (BG / timeline policy).

 This file intentionally does NOT create a .appex — pbxproj surgery for Widget
 Extension is fragile; shipping the shared store + in-app "今日概览" is enough for polish.
 */

enum WidgetSharedStore {
    /// App Group suite — must match entitlements when Widget target is added.
    static let appGroupId = "group.com.milkyway.forevers"

    enum Keys {
        static let unreadCount = "widget_unread_count"
        static let affinityLevel = "widget_affinity_level"
        static let affinityLabel = "widget_affinity_label"
        static let affinityCharacterName = "widget_affinity_character"
        static let updatedAt = "widget_updated_at"
    }

    private static var didWarnSuiteFailure = false

    private static var defaults: UserDefaults {
        if let suite = UserDefaults(suiteName: appGroupId) {
            return suite
        }
        if !didWarnSuiteFailure {
            didWarnSuiteFailure = true
            print("⚠️ [WidgetSharedStore] UserDefaults(suiteName: \(appGroupId)) failed; falling back to .standard. Enable App Group entitlements when adding a Widget Extension.")
        }
        return .standard
    }

    static func writeUnreadCount(_ count: Int) {
        let d = defaults
        d.set(max(0, count), forKey: Keys.unreadCount)
        d.set(Date().timeIntervalSince1970, forKey: Keys.updatedAt)
    }

    static func writeAffinity(level: Int, label: String?, characterName: String?) {
        let d = defaults
        d.set(level, forKey: Keys.affinityLevel)
        d.set(label ?? "", forKey: Keys.affinityLabel)
        d.set(characterName ?? "", forKey: Keys.affinityCharacterName)
        d.set(Date().timeIntervalSince1970, forKey: Keys.updatedAt)
    }

    static func snapshot() -> (unread: Int, affinityLevel: Int, affinityLabel: String, characterName: String) {
        let d = defaults
        return (
            d.integer(forKey: Keys.unreadCount),
            d.integer(forKey: Keys.affinityLevel),
            d.string(forKey: Keys.affinityLabel) ?? "",
            d.string(forKey: Keys.affinityCharacterName) ?? ""
        )
    }
}
