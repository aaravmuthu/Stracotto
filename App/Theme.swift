import SwiftUI

enum Theme {
    /// Set by the snapshot renderer; see `liquidGlass`.
    nonisolated(unsafe) static var flatGlass = false

    /// A colour with its own value for light and dark, following the window it's drawn in.
    private static func adaptive(light: CGFloat, dark: CGFloat) -> Color {
        Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(white: dark, alpha: 1) : NSColor(white: light, alpha: 1) })
    }

    /// Pastels glow on dark but vanish on light, so light mode gets a deeper version of the same hue.
    private static func pastel(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> Color {
        Color(nsColor: NSColor(name: nil) {
            let k: CGFloat = $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? 1 : 0.72
            return NSColor(srgbRed: r * k, green: g * k, blue: b * k, alpha: 1)
        })
    }

    static let charging = Color(.sRGB, red: 0.24, green: 0.76, blue: 0.42)
    static let paused = Color(.sRGB, red: 0.26, green: 0.56, blue: 0.98)
    static let draining = Color(.sRGB, red: 0.96, green: 0.60, blue: 0.22)
    static let low = Color(.sRGB, red: 0.95, green: 0.24, blue: 0.24)
    static let bolt = Color(red: 0.98, green: 0.80, blue: 0.27)
    /// Soft white on dark, near-black on light.
    static let text = adaptive(light: 0.13, dark: 0.90)
    /// Power on its way into the Mac, and the lighter aqua it starts as when it leaves the battery.
    static let flowBlue = Color(.sRGB, red: 0.30, green: 0.55, blue: 0.96)
    static let batteryAqua = Color(.sRGB, red: 0.36, green: 0.80, blue: 0.90)
    static let displayAmber = pastel(0.94, 0.74, 0.46)
    static let otherMint = pastel(0.46, 0.84, 0.68)
    static let soc = pastel(0.76, 0.64, 1.0)    // lavender
    static let gpu = pastel(1.0, 0.56, 0.70)    // rose
    static let display = Color(red: 0.35, green: 0.78, blue: 0.98)
    /// Current AlDente fills a discharging battery in neutral glass-gray, not orange.
    static let discharging = Color(white: 0.62)

    /// Slab and backdrop greys sampled from AlDente's popover.
    static let slab = adaptive(light: 0.98, dark: 67 / 255)
    /// A resting battery: silver on dark as on iPhone, graphite on light, and what's legible on top of each.
    static let resting = adaptive(light: 0.40, dark: 0.86)
    static let onResting = adaptive(light: 1, dark: 0.25)
    static let backdrop = adaptive(light: 0.94, dark: 0.115)
    static let chip = Color.primary.opacity(0.07)
    static let track = Color.primary.opacity(0.08)
    static let node = Color.primary.opacity(0.08)
    static let ribbon = Color.primary.opacity(0.10)

    static let chipRadius: CGFloat = 16
    static let nodeRadius: CGFloat = 13
    static let ribbonRadius: CGFloat = 11

    /// One spring for everything so the bar, ribbons and numbers settle together.
    static let spring = Animation.spring(response: 0.55, dampingFraction: 0.82)

    static func color(for state: PowerState) -> Color {
        switch state {
        case .charging: charging
        case .paused: paused
        case .pluggedDraining, .onBattery: discharging
        }
    }
}

extension PowerState {
    /// Plug glyph plus a suffix, matching AlDente's live status icon.
    var suffixSymbol: String? {
        switch self {
        case .charging: "plus"
        case .paused: "pause.fill"
        case .pluggedDraining: "minus"
        case .onBattery: nil
        }
    }

    var title: String {
        switch self {
        case .charging: "Charging"
        case .paused: "Not Charging"
        case .pluggedDraining: "Charger Too Weak"
        case .onBattery: "On Battery"
        }
    }
}

/// The plug + state glyph used in the menu bar and inside the battery bar.
struct StatusGlyph: View {
    let state: PowerState
    var size: CGFloat = 15

    var body: some View {
        HStack(spacing: size * 0.12) {
            if let suffix = state.suffixSymbol {
                Image(systemName: "powerplug.portrait.fill")
                    .font(.system(size: size, weight: .semibold))
                Image(systemName: suffix)
                    .font(.system(size: size * 0.72, weight: .heavy))
                    .contentTransition(.symbolEffect(.replace.downUp))
            } else {
                // AlDente shows a bare dash while running on battery.
                Image(systemName: "minus")
                    .font(.system(size: size * 0.95, weight: .heavy))
            }
        }
    }
}

struct Chip<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(.horizontal, 14)
            .frame(height: 30)
            .liquidGlass(in: .capsule)
    }
}

extension View {
    /// Frosted Liquid Glass with Apple's continuous corners.
    func glassCard(radius: CGFloat, tint: Color? = nil, interactive: Bool = false) -> some View {
        liquidGlass(tint: tint, interactive: interactive, in: .rect(cornerRadius: radius, style: .continuous))
    }

    /// Every glass surface goes through here, so Reduce Transparency and offscreen snapshots get a solid stand-in
    /// with the same shape, rim and tint.
    func liquidGlass<S: Shape>(tint: Color? = nil, interactive: Bool = false, in shape: S) -> some View {
        modifier(LiquidGlass(shape: shape, tint: tint, interactive: interactive))
    }
}

private struct LiquidGlass<S: Shape>: ViewModifier {
    let shape: S
    let tint: Color?
    let interactive: Bool
    @AppStorage(AppearancePrefs.liquidGlass) private var useLiquidGlass = true
    @AppStorage(AppearancePrefs.reduceTransparency) private var reduceTransparency = false

    func body(content: Content) -> some View {
        if useLiquidGlass && !reduceTransparency && !Theme.flatGlass {
            content.glassEffect(Glass.regular.tint(tint).interactive(interactive), in: shape)
        } else {
            // AlDente's slab, sampled from its popover at 2x: flat 84-grey fill; a bright hairline along the top and
            // bottom edges (~150) fading in over ~2 px, no bright sides; a dark halo (~42) separating it from the
            // 49-grey background.
            content.background {
                // Translucent body (lifted so it lands on AlDente's grey over the backdrop) so the popover's own
                // colour and any wash behind it shows through, like glass rather than a painted slab.
                shape.fill(Theme.slab.mix(with: .white, by: 0.07).opacity(0.72).mix(with: tint ?? .clear, by: tint == nil ? 0 : 0.55))
                    .overlay { shape.fill(.ultraThinMaterial).opacity(0.5) }
                    // Soft sheen falling from the top edge.
                    .overlay {
                        shape.fill(LinearGradient(stops: [
                            .init(color: .white.opacity(0.14), location: 0),
                            .init(color: .white.opacity(0.03), location: 0.4),
                            .init(color: .black.opacity(0.06), location: 1),
                        ], startPoint: .top, endPoint: .bottom))
                    }
                    // A diagonal specular glint across the upper-left, the way curved glass catches light.
                    .overlay {
                        shape.fill(LinearGradient(stops: [
                            .init(color: .white.opacity(0.12), location: 0),
                            .init(color: .white.opacity(0.0), location: 0.38),
                        ], startPoint: .topLeading, endPoint: .bottomTrailing))
                    }
                    // Inner glow just inside the top and bottom rims.
                    .overlay {
                        GeometryReader { g in
                            let fade = min(10 / max(g.size.height, 1), 0.3)
                            shape.fill(LinearGradient(stops: [
                                .init(color: .white.opacity(0.18), location: 0),
                                .init(color: .clear, location: fade),
                                .init(color: .clear, location: 1 - fade),
                                .init(color: .white.opacity(0.14), location: 1),
                            ], startPoint: .top, endPoint: .bottom))
                        }
                    }
                    // Specular rim: bright along the top, lit along the bottom, a faint edge all round.
                    .overlay {
                        shape.stroke(LinearGradient(stops: [
                            .init(color: .white.opacity(0.62), location: 0),
                            .init(color: .white.opacity(0.10), location: 0.14),
                            .init(color: .white.opacity(0.10), location: 0.86),
                            .init(color: .white.opacity(0.45), location: 1),
                        ], startPoint: .top, endPoint: .bottom), lineWidth: 1.2)
                    }
                    .shadow(color: .black.opacity(0.42), radius: 1.6)
            }
        }
    }
}
