import SwiftUI

extension Theme {
    /// The one colour that says what the battery is doing; the hero, the bar and the glow behind them all use it.
    static func accent(for s: BatterySnapshot, toppingUp: Bool = false) -> Color {
        if toppingUp { return charging }
        switch s.state {
        case .charging: return charging
        case .paused: return paused
        case .pluggedDraining: return draining
        case .onBattery: return s.percent <= 20 ? low : flowBlue
        }
    }
}

/// The two answers people open Stracotto for, large: how full, and how long.
struct BatteryHero: View {
    let snapshot: BatterySnapshot
    let limit: Int
    var toppingUp = false
    var waiting = false

    var body: some View {
        let s = snapshot, accent = Theme.accent(for: s, toppingUp: toppingUp && !waiting)
        HStack(alignment: .center, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text("\(s.percent)")
                    .font(.system(size: 46, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(s.percent)))
                Text("%").font(.system(size: 22, weight: .semibold, design: .rounded)).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Circle().fill(accent).frame(width: 8, height: 8).shadow(color: accent.opacity(0.8), radius: 4)
                    Text(title).font(.system(size: 14, weight: .semibold)).contentTransition(.interpolate)
                }
                Text(detail)
                    .font(.system(size: 12.5)).monospacedDigit().foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }
            .lineLimit(1)
        }
        .animation(.smooth(duration: 0.5), value: s.percent)
        .animation(.smooth(duration: 0.4), value: detail)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(s.percent) percent, \(title), \(detail)")
    }

    private var title: String {
        switch snapshot.state {
        case .charging: toppingUp ? "Topping Up" : "Charging"
        case .paused: snapshot.percent >= limit ? "Holding at Limit" : "Not Charging"
        case .pluggedDraining, .onBattery: snapshot.state.title
        }
    }

    private var detail: String {
        let time = snapshot.minutesRemaining.map(SpecsList.shortDuration)
        switch snapshot.state {
        case .charging: return time.map { "\($0) until \(toppingUp ? 100 : limit)%" } ?? "Estimating time…"
        case .paused: return "Running on the charger"
        case .pluggedDraining, .onBattery:
            if waiting { return "Tops up when you plug in" }
            return time.map { "\($0) left" } ?? "Estimating time…"
        }
    }
}

/// A still wash of the state colour behind the top of a surface. A plain gradient, so it costs nothing to leave on.
struct StateGlow: View {
    let color: Color
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        EllipticalGradient(stops: [
            .init(color: color.opacity(scheme == .dark ? 0.34 : 0.26), location: 0),
            .init(color: color.opacity(scheme == .dark ? 0.12 : 0.10), location: 0.45),
            .init(color: color.opacity(0), location: 1),
        ], center: UnitPoint(x: 0.22, y: 0), startRadiusFraction: 0, endRadiusFraction: 1)
        .animation(.smooth(duration: 0.8), value: color)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A small ring gauge with its reading underneath.
struct RingTile: View {
    let icon: String
    let title: String
    let value: String
    let detail: String
    let fraction: Double
    let color: Color

    var body: some View {
        VStack(spacing: 7) {
            ZStack {
                Circle().stroke(color.opacity(0.18), lineWidth: 5)
                Circle().trim(from: 0, to: min(max(fraction, 0.02), 1))
                    .stroke(color.gradient, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(color)
            }
            .frame(width: 44, height: 44)
            VStack(spacing: 1) {
                Text(value).font(.system(size: 15, weight: .semibold, design: .rounded)).monospacedDigit().contentTransition(.numericText())
                Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                Text(detail).font(.system(size: 10.5)).foregroundStyle(.secondary).opacity(0.8)
            }
            .lineLimit(1).minimumScaleFactor(0.85)
        }
        .padding(.vertical, 12).padding(.horizontal, 6)
        .frame(maxWidth: .infinity)
        .glassCard(radius: 18)
        .animation(.smooth(duration: 0.5), value: fraction)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): \(value), \(detail)")
    }
}
