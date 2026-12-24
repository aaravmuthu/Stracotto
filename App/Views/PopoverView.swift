import SwiftUI

struct PopoverView: View {
    @Environment(BatteryMonitor.self) private var monitor
    @Environment(EnergyMonitor.self) private var energy
    @Environment(ChargeController.self) private var charge
    @Environment(\.showSettings) private var showSettings
    @AppStorage(Prefs.showPowerFlow) private var showPowerFlow = true
    @AppStorage(Prefs.showSpecs) private var showSpecs = true
    @AppStorage(Prefs.showEnergyApps) private var showEnergyApps = true
    @AppStorage(AppearancePrefs.showPowerMode) private var showPowerMode = true
    @AppStorage(ChargePrefs.sailing) private var sailing = false
    @AppStorage("tip.replaceSystemBattery") private var showReplaceTip = true
    @State private var appleIconShown = SystemBatteryIcon.isShown
    @AppStorage(ChargePrefs.sailingRange) private var sailingRange = 5.0

    var body: some View {
        let s = monitor.snapshot
        @Bindable var charge = charge
        Group { // no GlassEffectContainer: it composites glass above labels
        VStack(spacing: 0) {
            if showReplaceTip && appleIconShown {
                HStack(spacing: 10) {
                    Image(systemName: "menubar.arrow.up.rectangle").font(.system(size: 15)).foregroundStyle(Theme.paused)
                    Text("Hide macOS's battery icon so Stracotto replaces it")
                        .font(.system(size: 12, weight: .medium))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Button("Open") { SystemBatteryIcon.openSettings() }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 10).frame(height: 24)
                        .liquidGlass(tint: Theme.paused.opacity(0.5), interactive: true, in: .capsule)
                    Button { withAnimation(.smooth) { showReplaceTip = false } } label: {
                        Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .liquidGlass(in: .rect(cornerRadius: 14, style: .continuous))
                .padding(.bottom, 12)
                .transition(.opacity.combined(with: .move(edge: .top)))
                .onAppear { appleIconShown = SystemBatteryIcon.isShown }
            }
            HStack(alignment: .top) {
                BatteryHero(snapshot: s, limit: charge.limit, toppingUp: charge.isToppingUp, waiting: charge.isTopUpWaiting)
                Spacer(minLength: 8)
                Button { showSettings() } label: {
                    Image(systemName: "square.grid.2x2").font(.system(size: 15, weight: .medium)).frame(width: 32, height: 32).contentShape(.circle)
                }
                .buttonStyle(.plain)
                .liquidGlass(interactive: true, in: .circle)
                .help("Open Dashboard")
                .accessibilityLabel("Open Dashboard")
            }
            .padding(.leading, 5)
            .padding(.bottom, 6)

            BatteryBar(percent: s.percent, state: s.state, plugEvents: monitor.plugEvents, height: 28,
                       limit: charge.limit,
                       sailingFloor: sailing ? charge.limit - Int(sailingRange) : nil,
                       toppingUp: charge.isToppingUp,
                       showsPercent: false,
                       allowedLimits: charge.allowedLimits,
                       onLimitChange: { charge.limit = $0 })

            HStack(spacing: 8) {
                // AlDente's Limit chip; on macOS 27 the hardware limit only takes 5% steps from 80, so it's a menu.
                Menu {
                    Picker("Charge Limit", selection: $charge.limit) {
                        ForEach(charge.allowedLimits.reversed(), id: \.self) { value in
                            Text(value == 100 ? "100% (Off)" : "\(value)%").tag(value)
                        }
                    }
                    .pickerStyle(.inline)
                } label: {
                    HStack(spacing: 4) {
                        Text("Limit").foregroundStyle(.secondary)
                        Text("\(charge.target)%").fontWeight(.semibold).monospacedDigit().contentTransition(.numericText(value: Double(charge.target)))
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 30)
                    .contentShape(.capsule)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .liquidGlass(tint: charge.isToppingUp ? Theme.charging.opacity(0.4) : nil, interactive: true, in: .capsule)
                .help("Battery stops charging at this level")
                Spacer()
                Button { charge.toggleTopUp() } label: {
                    HStack(spacing: 6) {
                        Text(charge.isTopUpWaiting ? "Top Up on Plug-In" : charge.isToppingUp ? "Topping Up" : "Top Up")
                            .contentTransition(.interpolate)
                        Image(systemName: charge.isToppingUp ? "checkmark.circle.fill" : "plus.circle")
                            .font(.system(size: 18, weight: .regular))
                            .contentTransition(.symbolEffect(.replace.magic(fallback: .downUp)))
                    }
                    .padding(.leading, 14)
                    .padding(.trailing, 6)
                    .frame(height: 30)
                }
                .buttonStyle(.plain)
                .liquidGlass(tint: charge.isToppingUp ? Theme.charging.opacity(0.55) : nil, interactive: true, in: .capsule)
                .help("Charge to 100% once, until you unplug. On battery, it waits for the next plug-in.")
            }
            .font(.system(size: 13.5))
            .padding(.top, 11)

            if showPowerFlow {
                PowerFlowView(flow: s.flow, state: s.state, adapterWatts: s.adapterWatts, plugEvents: monitor.plugEvents, height: 181)
                    .padding(.top, 14)
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            }
            if showPowerMode || (showEnergyApps && energy.heavyApps.isEmpty) {
                // With nothing to list, "no heavy apps" is one small fact, so it shares the row.
                HStack(spacing: 8) {
                    if showPowerMode { PowerModeWidget(lowPower: s.lowPowerMode) }
                    if showEnergyApps && energy.heavyApps.isEmpty { NoHeavyApps() }
                }
                    .padding(.top, 14)
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            }
            if showEnergyApps && !energy.heavyApps.isEmpty {
                EnergyAppsList(apps: energy.heavyApps)
                    .padding(.top, 14)
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            }
            if showSpecs {
                SpecsList(snapshot: s)
                    .padding(.top, 14)
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            }
        }
        }
        .padding(12)
        .frame(width: 380)
        .foregroundStyle(Theme.text)
        .background(alignment: .top) {
            StateGlow(color: Theme.accent(for: s, toppingUp: charge.isToppingUp && !charge.isTopUpWaiting)).frame(height: 260)
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: charge.isToppingUp)
        .animation(Theme.spring, value: s.minutesRemaining == nil)
        .animation(Theme.spring, value: showPowerFlow)
        .animation(Theme.spring, value: showSpecs)
        .animation(Theme.spring, value: energy.heavyApps.isEmpty)
    }

    static func duration(_ minutes: Int) -> String { "\(minutes / 60):" + String(format: "%02d", minutes % 60) }
}

/// AlDente's power-mode widget: shows Low Power Mode and jumps to the Battery settings to change it.
struct PowerModeWidget: View {
    let lowPower: Bool

    var body: some View {
        Button {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension")!)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: lowPower ? "leaf.fill" : "bolt.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(lowPower ? Theme.bolt : Theme.charging)
                    .contentTransition(.symbolEffect(.replace))
                VStack(alignment: .leading, spacing: 0) {
                    Text("Power Mode").font(.system(size: 10.5)).foregroundStyle(.secondary)
                    Text(lowPower ? "Low Power" : "Automatic")
                        .font(.system(size: 13, weight: .semibold))
                        .contentTransition(.interpolate)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .frame(height: 46)
            .contentShape(.rect(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .liquidGlass(tint: lowPower ? Theme.bolt.opacity(0.25) : nil, interactive: true, in: .rect(cornerRadius: 16, style: .continuous))
        .animation(.smooth(duration: 0.4), value: lowPower)
    }
}

/// The quiet half of the row when no app stands out.
struct NoHeavyApps: View {
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.seal.fill").font(.system(size: 15)).foregroundStyle(Theme.charging)
            VStack(alignment: .leading, spacing: 0) {
                Text("Apps").font(.system(size: 10.5)).foregroundStyle(.secondary)
                Text("All Quiet").font(.system(size: 13, weight: .semibold))
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .glassCard(radius: 16)
        .accessibilityElement(children: .combine)
        .help("No app is using significant energy")
    }
}

/// Like the battery menu's "Using Significant Energy", with live watts. Rows slide and re-sort as load shifts.
struct EnergyAppsList: View {
    let apps: [EnergyMonitor.AppEnergy]

    var body: some View {
        let peak = max(apps.first?.watts ?? 1, EnergyMonitor.hot)
        return VStack(alignment: .leading, spacing: 8) {
            Label("Using Significant Energy", systemImage: "flame.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .symbolRenderingMode(.multicolor)
            VStack(spacing: 6) {
                ForEach(apps) { app in
                    HStack(spacing: 10) {
                        Image(nsImage: app.icon).resizable().frame(width: 20, height: 20)
                        Text(app.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                        Spacer(minLength: 8)
                        GeometryReader { p in
                            Capsule().fill(Theme.track)
                                .overlay(alignment: .leading) {
                                    Capsule()
                                        .fill(app.watts >= EnergyMonitor.hot ? Theme.draining.gradient : Theme.paused.gradient)
                                        .frame(width: p.size.width * min(app.watts / peak, 1))
                                }
                        }
                        .frame(width: 70, height: 6)
                        Text(app.watts.formatted(.number.precision(.fractionLength(1))) + " W")
                            .font(.system(size: 12, weight: .semibold))
                            .monospacedDigit()
                            .contentTransition(.numericText(value: app.watts))
                            .frame(width: 46, alignment: .trailing)
                        if app.isApp {
                            Button { app.quit() } label: {
                                Image(systemName: "xmark.circle.fill").font(.system(size: 15)).foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help("Quit \(app.name)")
                        }
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 34)
                    .glassCard(radius: 13)
                    .transition(.asymmetric(insertion: .scale(scale: 0.9).combined(with: .opacity), removal: .opacity))
                }
            }
        }
        .animation(Theme.spring, value: apps)
    }
}

/// The battery's vital signs as gauges, then the live electrical numbers in two columns.
struct SpecsList: View {
    let snapshot: BatterySnapshot

    var body: some View {
        let s = snapshot
        VStack(spacing: 8) {
            HStack(spacing: 8) { ForEach(s.vitals) { RingTile(vital: $0) } }
            SpecsNumbers(snapshot: s).padding(.horizontal, 14).padding(.vertical, 12).glassCard(radius: 18)
        }
    }

    static func temperature(_ celsius: Double) -> String {
        Measurement(value: celsius, unit: UnitTemperature.celsius)
            .formatted(.measurement(width: .abbreviated, usage: .weather, numberFormatStyle: .number.precision(.fractionLength(1))))
    }
    static func shortDuration(_ minutes: Int) -> String { minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m" }
}

/// Health, temperature and cycles, each with a gauge fraction and a colour that says whether to care.
struct Vital: Identifiable {
    let icon: String, title: String, value: String, detail: String
    let fraction: Double
    let color: Color
    var id: String { title }
}

extension BatterySnapshot {
    @MainActor var vitals: [Vital] {
        let healthColor: Color = switch health ?? 100 {
        case 80...: Theme.charging
        case 70..<80: Theme.draining
        default: Theme.low
        }
        // Lithium-ion is happiest at room temperature; sustained heat past 35 °C is what wears it.
        let warmth: (text: String, color: Color) = switch temperature {
        case nil: ("no reading", .secondary)
        case .some(..<10): ("cold", Theme.display)
        case .some(..<35): ("comfortable", Theme.display)
        case .some(..<40): ("warm", Theme.draining)
        default: ("hot", Theme.low)
        }
        return [
            Vital(icon: "heart.fill", title: "Health", value: health.map { "\($0)%" } ?? "--", detail: "\(fullChargeCapacity) mAh",
                  fraction: Double(health ?? 0) / 100, color: healthColor),
            Vital(icon: "thermometer.medium", title: "Temperature", value: temperature.map(SpecsList.temperature) ?? "--", detail: warmth.text,
                  fraction: ((temperature ?? 10) - 10) / 40, color: warmth.color),
            Vital(icon: "arrow.triangle.2.circlepath", title: "Cycles", value: "\(cycleCount)", detail: "of \(designCycleCount)",
                  fraction: Double(cycleCount) / Double(max(designCycleCount, 1)), color: Theme.soc),
        ]
    }
}

/// The live electrical numbers, in two columns.
struct SpecsNumbers: View {
    let snapshot: BatterySnapshot
    @AppStorage(Prefs.showHardwarePercent) private var showHardwarePercent = false

    var body: some View {
        let s = snapshot
            Grid(horizontalSpacing: 22, verticalSpacing: 9) {
                GridRow {
                    reading("System Load", s.flow.systemLoad, "W")
                    reading("Battery", s.voltage * s.amperage, "W")
                }
                GridRow {
                    reading("Voltage", s.voltage, "V")
                    reading("Current", s.amperage, "A")
                }
                GridRow {
                    row("Charge Left", "\(s.remainingCapacity) mAh")
                    if showHardwarePercent {
                        reading("Hardware", s.hardwarePercent, "%", digits: 1)
                    } else {
                        row("When New", "\(s.designCapacity) mAh")
                    }
                }
            }
    }

    private func reading(_ title: String, _ value: Double, _ unit: String, digits: Int = 2) -> some View {
        row(title, value.formatted(.number.precision(.fractionLength(digits))) + " " + unit)
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack(spacing: 6) {
            Text(title).font(.system(size: 12)).foregroundStyle(.secondary)
            Spacer(minLength: 4)
            Text(value).font(.system(size: 12.5, weight: .semibold)).monospacedDigit().contentTransition(.numericText())
        }
        .lineLimit(1)
        .animation(.smooth(duration: 0.5), value: value)
        .accessibilityElement(children: .combine)
    }
}

struct SpecCell: View {
    let icon: String, title: String, value: String, detail: String?
    var tint: Color = .secondary

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(tint)
                .frame(width: 32, height: 32).background(tint.opacity(0.16), in: .circle)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 11)).foregroundStyle(.secondary)
                Text(value).font(.system(size: 15, weight: .semibold, design: .rounded)).monospacedDigit().contentTransition(.numericText())
                if let detail { Text(detail).font(.system(size: 10.5)).foregroundStyle(.secondary).opacity(0.8) }
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 62)
        .glassCard(radius: Theme.chipRadius)
        .animation(Theme.spring, value: value)
    }
}
