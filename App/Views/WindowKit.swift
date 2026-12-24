import SwiftUI

/// The pieces every page of the app window is built from.

extension EnvironmentValues {
    /// The current page's colour; row icons and the wash behind the page follow it.
    @Entry var pageColor: Color = Theme.paused
}

/// Large title at the top of a page.
struct PageHeader: View {
    let title: String, subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 30, weight: .bold, design: .rounded))
            Text(subtitle).font(.system(size: 13.5)).foregroundStyle(.secondary)
        }
        .padding(.bottom, 22)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A plain card with an optional title inside it, for dashboard tiles and charts.
struct Card<Content: View, Trailing: View>: View {
    var title: String?
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let title {
                HStack {
                    Text(title).font(.system(size: 14, weight: .semibold))
                    Spacer()
                    trailing
                }
            }
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 22)
    }
}

extension Card where Trailing == EmptyView {
    init(title: String? = nil, @ViewBuilder content: () -> Content) {
        self.init(title: title, trailing: { EmptyView() }, content: content)
    }
}

/// A titled group of rows with hairlines between them.
struct SettingsSection<Content: View>: View {
    let title: String
    var note: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 14, weight: .semibold)).padding(.leading, 4)
            VStack(spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows) { row in
                        if row.id != rows.first?.id {
                            Rectangle().fill(.primary.opacity(0.08)).frame(height: 1).padding(.leading, 58)
                        }
                        row.padding(.horizontal, 16).padding(.vertical, 11)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(radius: 20)
            if let note {
                Text(note).font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 6)
            }
        }
        .padding(.bottom, 24)
    }
}

/// Icon tile, title and explanation on the left; whatever controls it on the right.
struct SettingRow<Control: View>: View {
    let title: String, icon: String
    var detail: String? = nil
    @ViewBuilder var control: Control
    @Environment(\.pageColor) private var color

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 30, height: 30)
                .background(color.opacity(0.16), in: .rect(cornerRadius: 9, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13.5, weight: .medium))
                if let detail {
                    Text(detail).font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 16)
            control
        }
        .frame(minHeight: 32)
    }
}

struct ToggleRow: View {
    let title: String, icon: String
    var help: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        SettingRow(title: title, icon: icon, detail: help) {
            Toggle(title, isOn: $isOn.animation(.smooth(duration: 0.3))).toggleStyle(.switch).labelsHidden().tint(Theme.charging)
        }
    }
}

/// A slider that belongs to the row above it.
struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let label: String

    var body: some View {
        HStack(spacing: 12) {
            Text(title).font(.system(size: 12.5)).foregroundStyle(.secondary).frame(width: 70, alignment: .leading)
            Slider(value: $value, in: range, step: step) { Text(title) }.labelsHidden()
            Text(label).font(.system(size: 13, weight: .semibold)).monospacedDigit().frame(width: 52, alignment: .trailing)
        }
        .padding(.leading, 42)
        .transition(.opacity)
    }
}

/// A capsule button on glass; `prominent` fills it with the page's colour.
struct PillButtonStyle: ButtonStyle {
    var color: Color? = nil
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(color == nil ? Theme.text : .white)
            .padding(.horizontal, 15).frame(height: 32)
            .background { if let color { Capsule().fill(color.gradient) } }
            .contentShape(.capsule)
            .liquidGlass(interactive: true, in: .capsule)
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.4)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.smooth(duration: 0.15), value: configuration.isPressed)
    }
}

/// The battery itself, drawn large: the charge as a lit fill, and a notch where charging will stop.
struct BigBattery: View {
    let snapshot: BatterySnapshot
    let limit: Int
    var toppingUp = false
    var height: CGFloat = 118

    var body: some View {
        let s = snapshot
        let accent = Theme.accent(for: s, toppingUp: toppingUp)
        let resting = s.state == .onBattery && s.percent > 20 && !toppingUp
        let color = resting ? Theme.resting : accent
        let radius = height * 0.27, inset = height * 0.075
        HStack(spacing: height * 0.045) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: radius, style: .continuous).fill(.primary.opacity(0.07))
                RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(.primary.opacity(0.22), lineWidth: 2)
                GeometryReader { g in
                    let inner = g.size.width
                    ZStack(alignment: .leading) {
                        ZStack {
                            LinearGradient(colors: [color.mix(with: .black, by: 0.22), color, color.mix(with: .white, by: 0.16)], startPoint: .leading, endPoint: .trailing)
                            LinearGradient(stops: [.init(color: .white.opacity(0.32), location: 0), .init(color: .white.opacity(0.05), location: 0.46),
                                                   .init(color: .black.opacity(0.14), location: 1)], startPoint: .top, endPoint: .bottom)
                            if s.state == .charging || toppingUp {
                                SlidingBand(colors: [.clear, .white.opacity(0.30), .clear], width: 0.4, from: -0.4, to: 1.2, duration: 2.8, additive: true)
                            }
                        }
                        .frame(width: max(inner * CGFloat(s.percent) / 100, height * 0.2))
                        .clipShape(.rect(cornerRadius: radius - inset, style: .continuous))
                        .shadow(color: color.opacity(resting ? 0 : 0.5), radius: 12)
                        if limit < 100, !toppingUp {
                            Capsule().fill(Theme.text.opacity(0.75)).frame(width: 3, height: g.size.height * 0.62)
                                .offset(x: inner * CGFloat(limit) / 100 - 1.5)
                                .help("Charging stops at \(limit)%")
                        }
                    }
                    .frame(maxHeight: .infinity)
                }
                .padding(inset)
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: height * 0.34, weight: .bold))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.3), radius: 5)
                        // Centred in the charge once there's room for it, otherwise in the whole battery.
                        .containerRelativeWidth(s.percent >= 40 ? CGFloat(s.percent) / 100 : 1)
                        .contentTransition(.symbolEffect(.replace))
                }
            }
            .frame(height: height)
            Capsule().fill(.primary.opacity(0.22)).frame(width: height * 0.055, height: height * 0.34)
        }
        .animation(.smooth(duration: 0.6), value: s.percent)
        .animation(.smooth(duration: 0.5), value: s.state)
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: limit)
        .accessibilityHidden(true)   // the numbers beside it say the same
    }

    private var symbol: String? {
        if toppingUp { return "bolt.fill" }
        return switch snapshot.state {
        case .charging: "bolt.fill"
        case .paused: "pause.fill"
        case .pluggedDraining: "exclamationmark"
        case .onBattery: nil
        }
    }
}

private extension View {
    /// Centres the view in the leading `fraction` of the available width.
    func containerRelativeWidth(_ fraction: CGFloat) -> some View {
        GeometryReader { g in frame(width: g.size.width * fraction, height: g.size.height) }
    }
}

/// One vital sign as a row: ring, name, reading.
struct VitalRow: View {
    let vital: Vital

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().stroke(vital.color.opacity(0.18), lineWidth: 4.5)
                Circle().trim(from: 0, to: min(max(vital.fraction, 0.02), 1))
                    .stroke(vital.color.gradient, style: StrokeStyle(lineWidth: 4.5, lineCap: .round)).rotationEffect(.degrees(-90))
                Image(systemName: vital.icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(vital.color)
            }
            .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 0) {
                Text(vital.title).font(.system(size: 11.5)).foregroundStyle(.secondary)
                Text(vital.value).font(.system(size: 17, weight: .semibold, design: .rounded)).monospacedDigit().contentTransition(.numericText())
                Text(vital.detail).font(.system(size: 11)).foregroundStyle(.secondary).opacity(0.8)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}
