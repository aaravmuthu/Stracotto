import AppKit
import SwiftUI

/// AlDente's charge bar: track, fill with the state glyph centred in it, the percentage just past the end of the
/// fill, the limit marker and (with Sailing Mode) a dashed floor. Read-only: the limit is chosen from the Limit chip.
///
/// Top Up: green stripes roll through the fill, a pulsing ghost fill reaches toward 100 %, and the marker glides to
/// 100 % with a green glow. Plug-in: halo bloom, light sweep and a small bounce.
struct BatteryBar: View {
    let percent: Int
    let state: PowerState
    var plugEvents = 0
    var height: CGFloat = 24
    var limit: Int? = nil
    var sailingFloor: Int? = nil
    var toppingUp = false
    /// Off where a `BatteryHero` already shows the number.
    var showsPercent = true
    /// Makes the limit marker a draggable handle; it snaps to these values (macOS's limit takes 80…100 in 5s).
    var allowedLimits: [Int] = []
    var onLimitChange: ((Int) -> Void)? = nil

    @State private var dragging = false
    @State private var dragLimit: Int?

    @State private var sweep: CGFloat = -0.6
    @State private var bounce: CGFloat = 1
    @State private var glow: CGFloat = 0

    /// On battery the glyph is only a dash; beside a hero that already says "On Battery" it's noise.
    private var showsGlyph: Bool { showsPercent || toppingUp || state != .onBattery }

    private var fillColor: Color {
        if toppingUp { return Theme.charging }
        switch state {
        case .charging: return Theme.charging
        case .paused: return Theme.paused
        case .onBattery where percent <= 20: return Theme.low
        case .pluggedDraining: return Theme.draining
        case .onBattery: return Theme.resting
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let fill = max(width * CGFloat(percent) / 100, height * 1.6)
            let labelInside = width - fill < 58
            let onSilver = state == .onBattery && percent > 20 && !toppingUp
            let marker = toppingUp ? 100 : (dragLimit ?? limit)

            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(.clear)
                    .liquidGlass(in: Capsule(style: .continuous))

                // Ghost of where Top Up is heading, breathing between the fill and 100 %.
                if toppingUp {
                    TopUpGhost()
                        .frame(width: width, height: height)
                        .clipShape(.capsule(style: .continuous))
                        .transition(.opacity)
                }

                ZStack {
                    if toppingUp { TopUpStripes().transition(.opacity) }
                    else if state == .charging { ChargingGloss(color: Theme.charging) }
                    GeometryReader { p in
                        LinearGradient(colors: [.clear, Theme.charging.mix(with: .white, by: 0.45).opacity(0.85), .clear],
                                       startPoint: .leading, endPoint: .trailing)
                            .frame(width: p.size.width * 0.45)
                            .opacity(glow)
                            .offset(x: sweep * p.size.width)
                    }
                    .blendMode(.plusLighter)
                    StatusGlyph(state: toppingUp ? .charging : state, size: height * 0.52)
                        .foregroundStyle(onSilver ? Theme.onResting : .white)
                        .opacity(fill > height * 2.2 && showsGlyph ? 1 : 0)
                }
                .frame(width: fill, height: height)
                .background {
                    // Painted, not tinted glass: glass drains to grey whenever the window isn't focused, and this
                    // colour is the message.
                    LinearGradient(colors: [fillColor.mix(with: .black, by: 0.16), fillColor, fillColor.mix(with: .white, by: 0.14)],
                                   startPoint: .leading, endPoint: .trailing)
                        .overlay {
                            LinearGradient(stops: [.init(color: .white.opacity(0.34), location: 0), .init(color: .white.opacity(0.04), location: 0.5),
                                                   .init(color: .black.opacity(0.10), location: 1)], startPoint: .top, endPoint: .bottom)
                        }
                }
                .clipShape(.capsule(style: .continuous))
                .overlay { Capsule(style: .continuous).strokeBorder(.white.opacity(0.25), lineWidth: 0.75) }
                .shadow(color: fillColor.opacity(onSilver ? 0 : 0.45), radius: 7)
                .shadow(color: Theme.charging.opacity(0.9 * glow), radius: 14 * glow)
                .shadow(color: Theme.bolt.opacity(0.5 * glow), radius: 4 * glow)
                .scaleEffect(y: bounce)

                // Fill too short for the glyph: AlDente centres it in the whole bar instead.
                if fill <= height * 2.2, showsGlyph {
                    StatusGlyph(state: toppingUp ? .charging : state, size: height * 0.52)
                        .foregroundStyle(Theme.text)
                        .frame(width: width)
                        .transition(.opacity)
                }

                if showsPercent {
                    Text("\(percent)%")
                        .font(.system(size: 14, weight: .semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(percent)))
                        .foregroundStyle(labelInside ? (onSilver ? Theme.onResting : .white) : Theme.text)
                        .fixedSize()
                        .offset(x: labelInside ? fill - 50 : fill + 11)
                }

                if let sailingFloor, !toppingUp {
                    Path { p in
                        let x = width * CGFloat(sailingFloor) / 100
                        p.move(to: CGPoint(x: x, y: 3)); p.addLine(to: CGPoint(x: x, y: height - 3))
                    }
                    .stroke(.white.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [2.5, 3.5]))
                    .frame(height: height)   // the marker makes the stack taller than the bar; stay centred on the bar
                    .transition(.opacity)
                }

                if let marker {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(toppingUp ? Theme.charging.mix(with: .white, by: 0.35) : Theme.text.opacity(0.85))
                        .frame(width: dragging ? 8 : 6, height: height + (dragging ? 15 : 11))
                        .shadow(color: toppingUp ? Theme.charging.opacity(0.9) : .black.opacity(0.3), radius: toppingUp ? 6 : 2, y: toppingUp ? 0 : 1)
                        .offset(x: min(max(width * CGFloat(marker) / 100 - 3, 0), width - 6))
                }
            }
            .contentShape(.rect)
            .gesture(onLimitChange == nil || toppingUp ? nil : DragGesture(minimumDistance: 0)
                .onChanged { value in
                    if !dragging { withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) { dragging = true } }
                    let raw = Int((value.location.x / width * 100).rounded())
                    let snapped = allowedLimits.min { abs($0 - raw) < abs($1 - raw) } ?? raw
                    if snapped != (dragLimit ?? limit) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { dragLimit = snapped }
                    }
                }
                .onEnded { _ in
                    if let dragLimit { onLimitChange?(dragLimit) }
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { dragging = false }
                    dragLimit = nil
                })
            .onHover { inside in if onLimitChange != nil { (inside ? NSCursor.resizeLeftRight : NSCursor.arrow).set() } }
        }
        .frame(height: height)
        .padding(.vertical, 6)
        .animation(.smooth(duration: 0.6), value: percent)
        .animation(.smooth(duration: 0.45), value: state)
        .animation(.spring(response: 0.55, dampingFraction: 0.72), value: toppingUp)
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: limit)
        .onChange(of: plugEvents) { playPlugIn() }
        .onChange(of: toppingUp) { _, on in if on { playPlugIn() } }
        .accessibilityElement()
        .accessibilityLabel("Battery \(percent) percent, \(toppingUp ? "topping up to 100 percent" : state.title)")
    }

    private func playPlugIn() {
        glow = 0
        withAnimation(.smooth(duration: 0.3)) { glow = 1 }
        withAnimation(.smooth(duration: 1.2).delay(0.5)) { glow = 0 }
        sweep = -0.6
        withAnimation(.smooth(duration: 0.9)) { sweep = 1.3 }
        withAnimation(.spring(response: 0.24, dampingFraction: 0.55)) { bounce = 1.12 }
        withAnimation(.spring(response: 0.5, dampingFraction: 0.65).delay(0.16)) { bounce = 1 }
    }
}

/// A slow, continuous highlight drifting left to right while the battery fills.
private struct ChargingGloss: View {
    var color: Color = .white
    var body: some View {
        SlidingBand(colors: [.clear, color.mix(with: .white, by: 0.6).opacity(0.45), .clear], width: 0.35, from: -0.35, to: 1.35,
                    duration: 2.4, additive: true)
            .allowsHitTesting(false)
    }
}

/// Diagonal stripes rolling right through the fill while topping up — "filling past the limit".
private struct TopUpStripes: View {
    var body: some View { RollingStripes().allowsHitTesting(false) }
}

/// The unfilled part of the track gently breathing green, pointing at 100 %.
private struct TopUpGhost: View {
    var body: some View {
        // Base wash plus a second layer that breathes in and out over it: 0.10 → 0.28 at the left edge, like before.
        ZStack {
            LinearGradient(colors: [Theme.charging.opacity(0.10), Theme.charging.opacity(0.04)], startPoint: .leading, endPoint: .trailing)
            BreathingGradient(colors: [Theme.charging.opacity(0.18), Theme.charging.opacity(0)], low: 0, high: 1, period: 1.8)
        }
        .allowsHitTesting(false)
    }
}
