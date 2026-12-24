import Foundation

/// Decides when something is worth interrupting for. Pure state in, alerts out, so it can be tested without a battery.
struct AlertRules {
    struct Settings: Equatable {
        var limitReached = true
        var low = true
        var lowLevel = 20
        var hot = true
        var hotLevel = 40.0   // °C
        var weakCharger = true
    }

    enum Alert: Equatable {
        case limitReached(percent: Int)
        case low(percent: Int, minutes: Int?)
        case hot(celsius: Double)
        case weakCharger(watts: Int?)

        /// Stable per kind, so a newer alert replaces the older one instead of stacking up.
        var id: String {
            switch self {
            case .limitReached: "limitReached"
            case .low: "low"
            case .hot: "hot"
            case .weakCharger: "weakCharger"
            }
        }
    }

    /// How long the battery has to drain while plugged in before it's the charger's fault and not a momentary spike.
    static let weakChargerDelay: TimeInterval = 300

    private var chargedThisSession = false
    private var saidLimit = false, saidLow = false, saidHot = false, saidWeak = false
    private var weakSince: Date?

    mutating func evaluate(_ s: BatterySnapshot, target: Int, settings: Settings, now: Date) -> [Alert] {
        var alerts: [Alert] = []

        if !s.isPluggedIn {
            (chargedThisSession, saidLimit, saidWeak, weakSince) = (false, false, false, nil)
        }
        // Only after actually charging: plugging in above the limit isn't news.
        if s.state == .charging, s.percent < target { (chargedThisSession, saidLimit) = (true, false) }
        if chargedThisSession, !saidLimit, s.isPluggedIn, s.percent >= target {
            saidLimit = true
            if settings.limitReached { alerts.append(.limitReached(percent: s.percent)) }
        }

        if s.isPluggedIn || s.percent > settings.lowLevel + 2 {
            saidLow = false
        } else if s.percent <= settings.lowLevel, s.percent > 0, !saidLow, settings.low {
            saidLow = true
            alerts.append(.low(percent: s.percent, minutes: s.minutesRemaining))
        }

        if let t = s.temperature {
            // Has to cool by 3° before it can warn again, so hovering at the threshold doesn't nag.
            if t < settings.hotLevel - 3 {
                saidHot = false
            } else if t >= settings.hotLevel, !saidHot, settings.hot {
                saidHot = true
                alerts.append(.hot(celsius: t))
            }
        }

        if s.state == .pluggedDraining {
            let since = weakSince ?? now
            weakSince = since
            if !saidWeak, settings.weakCharger, now.timeIntervalSince(since) >= Self.weakChargerDelay {
                saidWeak = true
                alerts.append(.weakCharger(watts: s.adapterWatts))
            }
        } else {
            weakSince = nil
        }
        return alerts
    }
}
