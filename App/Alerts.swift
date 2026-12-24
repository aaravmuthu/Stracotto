import AppKit
import Observation
import UserNotifications

enum AlertPrefs {
    static let enabled = "alerts.enabled"
    static let limitReached = "alerts.limitReached"
    static let low = "alerts.low"
    static let lowLevel = "alerts.lowLevel"
    static let hot = "alerts.hot"
    static let hotLevel = "alerts.hotLevel"
    static let weakCharger = "alerts.weakCharger"
}

/// Posts `AlertRules`' alerts as macOS notifications. Off until switched on, which is also when macOS asks permission.
@MainActor @Observable
final class AlertCenter: NSObject, UNUserNotificationCenterDelegate {
    /// True when Stracotto's switch is on but macOS is set to block its notifications.
    private(set) var isBlocked = false

    var isEnabled: Bool {
        didSet {
            guard isEnabled != oldValue else { return }
            UserDefaults.standard.set(isEnabled, forKey: AlertPrefs.enabled)
            if isEnabled { requestPermission() } else { isBlocked = false }
        }
    }

    @ObservationIgnored private var rules = AlertRules()
    @ObservationIgnored private let isLive: Bool

    /// `live: false` for previews: never asks for permission or posts.
    init(live: Bool = true) {
        isLive = live
        isEnabled = live && UserDefaults.standard.bool(forKey: AlertPrefs.enabled)
        super.init()
        guard live else { return }
        UNUserNotificationCenter.current().delegate = self
        refreshPermission()
    }

    func batteryChanged(_ snapshot: BatterySnapshot, target: Int) {
        // Rules keep running while alerts are off, so switching them on doesn't announce old news.
        let alerts = rules.evaluate(snapshot, target: target, settings: Self.settings, now: Date())
        guard isEnabled, isLive else { return }
        alerts.forEach(post)
    }

    func refreshPermission() {
        guard isLive, isEnabled else { return }
        Task {
            let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
            isBlocked = status == .denied
        }
    }

    func openSystemSettings() {
        let id = Bundle.main.bundleIdentifier ?? ""
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)")!)
    }

    private func requestPermission() {
        guard isLive else { return }
        Task {
            let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
            isBlocked = !granted
        }
    }

    private static var settings: AlertRules.Settings {
        let d = UserDefaults.standard, base = AlertRules.Settings()
        return .init(limitReached: d.object(forKey: AlertPrefs.limitReached) as? Bool ?? base.limitReached,
                     low: d.object(forKey: AlertPrefs.low) as? Bool ?? base.low,
                     lowLevel: (d.object(forKey: AlertPrefs.lowLevel) as? Double).map { Int($0) } ?? base.lowLevel,
                     hot: d.object(forKey: AlertPrefs.hot) as? Bool ?? base.hot,
                     hotLevel: d.object(forKey: AlertPrefs.hotLevel) as? Double ?? base.hotLevel,
                     weakCharger: d.object(forKey: AlertPrefs.weakCharger) as? Bool ?? base.weakCharger)
    }

    private func post(_ alert: AlertRules.Alert) {
        let content = UNMutableNotificationContent()
        switch alert {
        case .limitReached(let percent):
            content.title = "Charged to \(percent)%"
            content.body = percent >= 100 ? "Your battery is full. You can unplug." : "Your battery reached its limit. You can unplug."
        case .low(let percent, let minutes):
            content.title = "Battery at \(percent)%"
            content.body = minutes.map { "About \(SpecsList.shortDuration($0)) left." } ?? "Plug in soon."
            content.sound = .default
        case .hot(let celsius):
            let t = Measurement(value: celsius, unit: UnitTemperature.celsius)
                .formatted(.measurement(width: .abbreviated, usage: .weather, numberFormatStyle: .number.precision(.fractionLength(0))))
            content.title = "Battery is hot (\(t))"
            content.body = "Heat wears batteries out. Move your Mac somewhere cooler or close heavy apps."
        case .weakCharger(let watts):
            content.title = "Charger can't keep up"
            content.body = (watts.map { "This \($0) W charger is" } ?? "This charger is") + " giving less power than your Mac is using, so the battery is draining."
        }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: alert.id, content: content, trigger: nil))
    }

    /// Show banners even while the dashboard is the front window.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
