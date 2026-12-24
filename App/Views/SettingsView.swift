import SwiftUI

enum ChargePrefs {
    static let stopWhenSleeping = "charge.stopWhenSleeping"
    static let stopWhenClosed = "charge.stopWhenClosed"
    static let automaticDischarge = "charge.automaticDischarge"
    static let disableSleepUntilLimit = "charge.disableSleepUntilLimit"
    static let allowBelow80 = "charge.allowBelow80"
    static let heatProtection = "charge.heatProtection"
    static let heatMaxTemp = "charge.heatMaxTemp"
    static let sailing = "charge.sailing"
    static let sailingRange = "charge.sailingRange"
    static let magSafeLED = "charge.magSafeLED"
    static let magSafeBlink = "charge.magSafeBlink"
    static let magSafeMode = "charge.magSafeMode"
}

enum AppearancePrefs {
    static let mode = "appearance.mode"                 // system | light | dark
    static let reduceTransparency = "appearance.reduceTransparency"
    static let liquidGlass = "appearance.liquidGlass"
    static let iconStyle = "appearance.iconStyle"       // MenuBarStyle raw value
    static let stats = "appearance.menubarStats"        // comma-separated MenuBarStat raw values
    static let rightClick = "appearance.rightClick"     // RightClickAction raw value
    static let showPowerMode = "popover.showPowerMode"
    static let showBackgroundProcesses = "popover.showBackgroundProcesses"
}

/// The app window: sidebar on the left, one page at a time on the right, over a wash of the page's colour.
struct SettingsView: View {
    enum Page: String, CaseIterable, Identifiable {
        case dashboard = "Dashboard", history = "History", batteryCare = "Battery Care", automations = "Automations",
             alerts = "Alerts", appearance = "Appearance", general = "General"
        var id: Self { self }
        var icon: String {
            switch self {
            case .dashboard: "square.grid.2x2.fill"
            case .history: "chart.xyaxis.line"
            case .batteryCare: "minus.plus.batteryblock.fill"
            case .automations: "calendar.badge.clock"
            case .alerts: "bell.badge.fill"
            case .appearance: "paintbrush.pointed.fill"
            case .general: "gearshape.fill"
            }
        }
        var color: Color {
            switch self {
            case .dashboard: Theme.paused
            case .history: Theme.charging
            case .batteryCare: Color(.sRGB, red: 0.10, green: 0.68, blue: 0.64)
            case .automations: Theme.draining
            case .alerts: Theme.low
            case .appearance: Color(.sRGB, red: 0.62, green: 0.42, blue: 0.95)
            case .general: Color(.sRGB, red: 0.50, green: 0.53, blue: 0.58)
            }
        }
        static let groups: [(title: String, pages: [Page])] = [
            ("Battery", [.dashboard, .history]), ("Control", [.batteryCare, .automations, .alerts]), ("App", [.appearance, .general]),
        ]
    }

    @Environment(BatteryMonitor.self) private var monitor
    @Environment(ChargeController.self) private var charge
    @State private var page: Page

    /// `initialPage` only picks where the window opens; the sidebar owns it after that.
    /// `atBottom` is for previews of what's below the fold.
    init(initialPage: Page = .dashboard, atBottom: Bool = false) {
        _page = State(initialValue: initialPage)
        self.atBottom = atBottom
    }

    private let atBottom: Bool

    private var wash: Color {
        page == .dashboard ? Theme.accent(for: monitor.snapshot, toppingUp: charge.isToppingUp && !charge.isTopUpWaiting) : page.color
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $page) {
                ForEach(Page.groups, id: \.title) { group in
                    Section(group.title) {
                        ForEach(group.pages) { SidebarLabel(page: $0).tag($0) }
                    }
                }
            }
            .navigationSplitViewColumnWidth(214)
            .safeAreaInset(edge: .bottom) { SidebarFooter() }
        } detail: {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    switch page {
                    case .dashboard: DashboardPage(openHistory: { page = .history })
                    case .history: HistoryPage()
                    case .batteryCare: BatteryCarePage(showLater: atBottom)
                    case .automations: AutomationsPage()
                    case .alerts: AlertsPage()
                    case .appearance: AppearancePage()
                    case .general: GeneralPage()
                    }
                }
                .environment(\.pageColor, page.color)
                .padding(.horizontal, 28).padding(.top, 6).padding(.bottom, 28)
                .frame(maxWidth: 900, alignment: .leading)
                .frame(maxWidth: .infinity)
                .id(page)
                .transition(.opacity.combined(with: .offset(y: 8)))
            }
            .defaultScrollAnchor(atBottom ? .bottom : .top)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .animation(.smooth(duration: 0.3), value: page)
            .background(alignment: .top) {
                ZStack(alignment: .top) {
                    Theme.backdrop
                    StateGlow(color: wash).frame(height: 420)
                }
                .ignoresSafeArea()
            }
        }
        .foregroundStyle(Theme.text)
        .frame(minWidth: 860, idealWidth: 980, minHeight: 600, idealHeight: 700)
    }

    /// One place for the window's chrome, so previews match the real thing.
    static func window(_ content: some View) -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: content))
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = "Stracotto"
        window.isReleasedWhenClosed = false
        window.setContentSize(NSSize(width: 980, height: 700))
        return window
    }
}

private struct SidebarLabel: View {
    let page: SettingsView.Page

    var body: some View {
        Label {
            Text(page.rawValue).font(.system(size: 13, weight: .medium))
        } icon: {
            // The colour tiles System Settings uses, so pages are found by colour as well as by name.
            Image(systemName: page.icon)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(page.color.gradient, in: .rect(cornerRadius: 7, style: .continuous))
        }
        .padding(.vertical, 3)
    }
}

/// Version and link, with Quit beside them: a menu bar app has no Dock icon to quit from.
private struct SidebarFooter: View {
    var body: some View {
        HStack(spacing: 10) {
            AppIconArt().frame(width: 38, height: 38)
            VStack(alignment: .leading, spacing: 1) {
                Text("Stracotto").font(.system(size: 13, weight: .semibold))
                Link("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")",
                     destination: URL(string: "https://github.com/aaravmuthu/Stracotto")!)
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                    .help("Open Stracotto on GitHub")
            }
            Spacer(minLength: 0)
            Button { NSApp.terminate(nil) } label: {
                Image(systemName: "power").font(.system(size: 12.5, weight: .semibold)).frame(width: 30, height: 30).contentShape(.circle)
            }
            .buttonStyle(.plain)
            .liquidGlass(interactive: true, in: .circle)
            .help("Quit Stracotto")
            .accessibilityLabel("Quit Stracotto")
        }
        .padding(14)
    }
}

// MARK: - Dashboard

private struct DashboardPage: View {
    let openHistory: () -> Void
    @Environment(BatteryMonitor.self) private var monitor
    @Environment(HistoryStore.self) private var history
    @Environment(ChargeController.self) private var charge

    var body: some View {
        let s = monitor.snapshot
        VStack(spacing: 14) {
            hero(s)
            Card(title: "Power Flow", trailing: {
                Text("\(PowerFlowView.watts(s.flow.systemLoad)) in use").font(.system(size: 12.5, weight: .medium)).monospacedDigit().foregroundStyle(.secondary)
            }) {
                PowerFlowView(flow: s.flow, state: s.state, adapterWatts: s.adapterWatts, plugEvents: monitor.plugEvents, height: 190)
            }
            HStack(alignment: .top, spacing: 14) {
                Card(title: "Last 24 Hours", trailing: {
                    Button(action: openHistory) {
                        HStack(spacing: 3) { Text("History"); Image(systemName: "chevron.right").font(.system(size: 9.5, weight: .bold)) }
                            .font(.system(size: 12.5, weight: .medium)).foregroundStyle(Theme.paused).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }) {
                    HistoryChart(series: HistorySeries(points: history.points, metric: .charge, range: .day, now: history.points.last?.date ?? Date()),
                                 metric: .charge, range: .day)
                        .frame(height: 176)
                }
                Card(title: "Condition") {
                    VStack(spacing: 0) {
                        ForEach(s.vitals) { vital in
                            VitalRow(vital: vital).frame(maxHeight: .infinity)
                        }
                    }
                    .frame(height: 176)
                }
                .frame(width: 214)
            }
            Card(title: "Live Readings") { SpecsNumbers(snapshot: s) }
        }
        .padding(.top, 4)
    }

    private func hero(_ s: BatterySnapshot) -> some View {
        @Bindable var charge = charge
        return HStack(spacing: 30) {
            VStack(alignment: .leading, spacing: 16) {
                BatteryHero(snapshot: s, limit: charge.limit, toppingUp: charge.isToppingUp, waiting: charge.isTopUpWaiting, size: 68)
                HStack(spacing: 8) {
                    Button { charge.toggleTopUp() } label: {
                        Label(charge.isTopUpWaiting ? "Top Up on Plug-In" : charge.isToppingUp ? "Topping Up" : "Top Up",
                              systemImage: charge.isToppingUp ? "checkmark" : "bolt.fill")
                    }
                    .buttonStyle(PillButtonStyle(color: Theme.charging))
                    .help("Charge to 100% once, until you unplug. On battery, it waits for the next plug-in.")
                    Menu {
                        Picker("Charge Limit", selection: $charge.limit) {
                            ForEach(charge.allowedLimits.reversed(), id: \.self) { Text($0 == 100 ? "100% (Off)" : "\($0)%").tag($0) }
                        }
                        .pickerStyle(.inline)
                    } label: {
                        Text(charge.limit == 100 ? "No Limit" : "Limit \(charge.limit)%")
                    }
                    .menuStyle(.button)
                    .buttonStyle(PillButtonStyle())
                    .menuIndicator(.hidden)
                    .fixedSize()
                }
            }
            .fixedSize()
            BigBattery(snapshot: s, limit: charge.limit, toppingUp: charge.isToppingUp && !charge.isTopUpWaiting)
                .frame(maxWidth: 330)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 6)
        .padding(.bottom, 8)
    }
}

// MARK: - Battery Care

private struct BatteryCarePage: View {
    @Environment(ChargeController.self) private var charge
    @AppStorage(ChargePrefs.automaticDischarge) private var automaticDischarge = false
    @AppStorage(ChargePrefs.allowBelow80) private var allowBelow80 = false
    @AppStorage(ChargePrefs.heatProtection) private var heatProtection = false
    @AppStorage(ChargePrefs.heatMaxTemp) private var heatMaxTemp = 35.0
    @AppStorage(ChargePrefs.sailing) private var sailing = false
    @AppStorage(ChargePrefs.sailingRange) private var sailingRange = 5.0
    @AppStorage(ChargePrefs.disableSleepUntilLimit) private var disableSleep = false
    @AppStorage(ChargePrefs.stopWhenSleeping) private var stopWhenSleeping = false
    @State private var showLater: Bool

    init(showLater: Bool = false) { _showLater = State(initialValue: showLater) }

    var body: some View {
        PageHeader(title: "Battery Care", subtitle: "Batteries wear fastest when they sit full. Stop a little early and yours lasts longer.")
        Card(title: "Stop Charging At") {
            HStack(spacing: 10) {
                ForEach(charge.allowedLimits, id: \.self) { value in
                    LimitTile(value: value, isSelected: charge.limit == value) {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { charge.limit = value }
                    }
                }
            }
            Label("This is macOS's own limit, so it stays on when Stracotto is closed and matches System Settings.", systemImage: "checkmark.shield.fill")
                .font(.system(size: 11.5)).foregroundStyle(.secondary)
        }
        .padding(.bottom, 14)
        Card {
            HStack(spacing: 14) {
                Image(systemName: "bolt.fill").font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 42, height: 42).background(Theme.charging.gradient, in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Top Up").font(.system(size: 14, weight: .semibold))
                    Text("Need a full battery today? Charge to 100% once, then go back to your limit.").font(.system(size: 12)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 12)
                Button(charge.isTopUpWaiting ? "On Next Plug-In" : charge.isToppingUp ? "Stop" : "Start") { charge.toggleTopUp() }
                    .buttonStyle(PillButtonStyle(color: charge.isToppingUp ? nil : Theme.charging))
            }
        }
        .padding(.bottom, 24)
        VStack(alignment: .leading, spacing: 10) {
            Button { withAnimation(.smooth(duration: 0.3)) { showLater.toggle() } } label: {
                HStack(spacing: 8) {
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).rotationEffect(.degrees(showLater ? 90 : 0))
                    Text("Not Available Yet").font(.system(size: 14, weight: .semibold))
                    Text("macOS doesn't let apps control these today").font(.system(size: 12)).foregroundStyle(.secondary)
                    Spacer()
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .padding(.leading, 4)
            if showLater { later.transition(.opacity) }
        }
    }

    /// Remembered so they can take effect if macOS ever allows them, and kept out of the way until then.
    private var later: some View {
        SettingsSection(title: "Your choices are saved, but nothing here takes effect yet") {
            ToggleRow(title: "Limits Below 80%", icon: "battery.25percent", isOn: $allowBelow80)
            ToggleRow(title: "Automatic Discharge", icon: "bolt.slash", help: "Drain down to the limit, even while plugged in.", isOn: $automaticDischarge)
            ToggleRow(title: "Heat Protection", icon: "thermometer.sun", help: "Stop charging when the battery gets too hot.", isOn: $heatProtection)
            if heatProtection {
                SliderRow(title: "Above", value: $heatMaxTemp, range: 30...50, step: 1, label: HistoryFormat.temperature(heatMaxTemp))
            }
            ToggleRow(title: "Sailing Mode", icon: "sailboat", help: "Only recharge after dropping well below the limit.", isOn: $sailing)
            if sailing { SliderRow(title: "Drop By", value: $sailingRange, range: 1...20, step: 1, label: "\(Int(sailingRange))%") }
            ToggleRow(title: "Stay Awake Until the Limit", icon: "bed.double", isOn: $disableSleep)
            ToggleRow(title: "Stop Charging During Sleep", icon: "moon.zzz", isOn: $stopWhenSleeping).disabled(disableSleep)
        }
    }
}

/// One charge limit, drawn as a small battery filled to it.
private struct LimitTile: View {
    let value: Int
    let isSelected: Bool
    let select: () -> Void
    @Environment(\.pageColor) private var color

    var body: some View {
        Button(action: select) {
            VStack(spacing: 9) {
                RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(.primary.opacity(isSelected ? 0.5 : 0.25), lineWidth: 1.5)
                    .overlay(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 3.5, style: .continuous).fill(isSelected ? color.gradient : Color.primary.opacity(0.28).gradient)
                            .frame(height: 38 * CGFloat(value) / 100).padding(3)
                    }
                    .frame(width: 27, height: 44)
                    .overlay(alignment: .top) { Capsule().fill(.primary.opacity(isSelected ? 0.5 : 0.25)).frame(width: 10, height: 3).offset(y: -4) }
                    .padding(.top, 4)
                VStack(spacing: 1) {
                    Text(value == 100 ? "Off" : "\(value)%").font(.system(size: 16, weight: .semibold, design: .rounded))
                    Text(caption).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity)
            .background(isSelected ? color.opacity(0.18) : .primary.opacity(0.05), in: .rect(cornerRadius: 15, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(isSelected ? color : .clear, lineWidth: 2) }
            .contentShape(.rect(cornerRadius: 15, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(value == 100 ? "No limit" : "\(value) percent, \(caption)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var caption: String {
        switch value {
        case ...80: "Longest life"
        case 81...85: "Gentle"
        case 86...90: "Balanced"
        case 91...95: "More range"
        default: "Fill to 100%"
        }
    }
}

// MARK: - Automations

private struct AutomationsPage: View {
    @Environment(Scheduler.self) private var scheduler
    @State private var draftAction = Scheduler.Action.setLimit(80)
    @State private var draftDate = Scheduler.nextDate(hour: 9)
    @State private var draftRepeat = Scheduler.Repeat.daily
    @State private var adding = false

    private static let actions: [Scheduler.Action] = [.topUp] + [80, 85, 90, 95, 100].map { .setLimit($0) }

    var body: some View {
        @Bindable var scheduler = scheduler
        HStack(alignment: .top) {
            PageHeader(title: "Automations", subtitle: "Change your limit or top up on a schedule.")
            Spacer()
            Button { withAnimation(.smooth) { adding.toggle() } } label: { Label(adding ? "Cancel" : "New Task", systemImage: adding ? "xmark" : "plus") }
                .buttonStyle(PillButtonStyle(color: adding ? nil : Theme.draining))
                .padding(.top, 6)
        }
        if adding { editor.padding(.bottom, 20).transition(.opacity.combined(with: .move(edge: .top))) }
        if scheduler.tasks.isEmpty && !adding {
            templates.padding(.bottom, 24)
        } else if !scheduler.tasks.isEmpty {
            SettingsSection(title: "Schedule") {
                ForEach($scheduler.tasks) { $task in
                    SettingRow(title: task.action.title, icon: task.action.icon, detail: Self.when(task)) {
                        Toggle("Active", isOn: $task.enabled).toggleStyle(.switch).labelsHidden().tint(Theme.charging).help("Active")
                        Button { withAnimation(.smooth) { scheduler.remove(task) } } label: { Image(systemName: "trash").foregroundStyle(.secondary) }
                            .buttonStyle(.borderless).help("Delete").accessibilityLabel("Delete \(task.action.title)")
                    }
                }
            }
            .animation(.smooth(duration: 0.3), value: scheduler.tasks)
        }
        SettingsSection(title: "Options") {
            ToggleRow(title: "Catch Up on Missed Tasks", icon: "clock.arrow.circlepath", help: "Runs a task late if your Mac was asleep at the time.", isOn: $scheduler.catchUpMissed)
        }
        if !scheduler.history.isEmpty {
            SettingsSection(title: "Recently Run") {
                ForEach(scheduler.history.prefix(30)) { entry in
                    HStack(spacing: 10) {
                        Circle().fill(entry.note == nil ? Theme.charging : Theme.draining).frame(width: 7, height: 7).frame(width: 30)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(entry.title).font(.system(size: 13, weight: .medium))
                            if let note = entry.note { Text(note).font(.system(size: 11.5)).foregroundStyle(.secondary) }
                        }
                        Spacer()
                        Text(entry.date.formatted(date: .abbreviated, time: .shortened)).font(.system(size: 11.5)).foregroundStyle(.secondary)
                    }
                }
            }
            Button("Clear List") { withAnimation(.smooth) { scheduler.clearHistory() } }.buttonStyle(PillButtonStyle())
        }
    }

    private static func when(_ task: Scheduler.Task) -> String {
        guard task.action.isSupported else { return "macOS doesn't let apps do this, so it will be skipped" }
        let next = task.date.formatted(.dateTime.weekday(.wide).hour().minute())
        return task.repeats == .never ? next : "\(task.repeats.rawValue) · next \(next)"
    }

    private var editor: some View {
        Card(title: "New Task") {
            Picker("Do This", selection: $draftAction) { ForEach(Self.actions, id: \.self) { Label($0.title, systemImage: $0.icon).tag($0) } }
            HStack(spacing: 16) {
                DatePicker("Starting", selection: $draftDate)
                Picker("Repeat", selection: $draftRepeat) { ForEach(Scheduler.Repeat.allCases) { Text($0.rawValue).tag($0) } }.fixedSize()
                Spacer()
                Button("Add Task") {
                    withAnimation(.smooth) {
                        scheduler.add(.init(action: draftAction, date: draftDate, repeats: draftRepeat))
                        adding = false
                    }
                }
                .buttonStyle(PillButtonStyle(color: Theme.draining))
            }
        }
    }

    /// With no tasks yet, the page suggests some instead of saying it's empty.
    private var templates: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Start With One of These").font(.system(size: 14, weight: .semibold)).padding(.leading, 4)
            HStack(spacing: 12) {
                ForEach(Scheduler.templates, id: \.name) { t in
                    Button { withAnimation(.smooth) { scheduler.add(t.task) } } label: {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Image(systemName: t.task.action.icon).font(.system(size: 20, weight: .semibold)).foregroundStyle(Theme.draining)
                                Spacer()
                                Image(systemName: "plus.circle.fill").font(.system(size: 17)).foregroundStyle(.secondary)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(t.name).font(.system(size: 14, weight: .semibold))
                                Text("\(t.task.repeats.rawValue) at \(t.task.date.formatted(date: .omitted, time: .shortened))").font(.system(size: 12)).foregroundStyle(.secondary)
                            }
                        }
                        .padding(18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect(cornerRadius: 20, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .glassCard(radius: 20, interactive: true)
                }
            }
        }
    }
}

// MARK: - Alerts

private struct AlertsPage: View {
    @Environment(AlertCenter.self) private var alerts
    @AppStorage(AlertPrefs.limitReached) private var limitReached = true
    @AppStorage(AlertPrefs.low) private var low = true
    @AppStorage(AlertPrefs.lowLevel) private var lowLevel = 20.0
    @AppStorage(AlertPrefs.hot) private var hot = true
    @AppStorage(AlertPrefs.hotLevel) private var hotLevel = 40.0
    @AppStorage(AlertPrefs.weakCharger) private var weakCharger = true

    var body: some View {
        @Bindable var alerts = alerts
        PageHeader(title: "Alerts", subtitle: "A heads-up when your battery needs you, and nothing else.")
        SettingsSection(title: "Notifications") {
            ToggleRow(title: "Allow Battery Alerts", icon: "bell.fill", help: alerts.isEnabled ? nil : "Turn this on to choose what you hear about.", isOn: $alerts.isEnabled)
            if alerts.isBlocked {
                SettingRow(title: "macOS Is Blocking These", icon: "exclamationmark.triangle.fill", detail: "Allow notifications from Stracotto in System Settings.") {
                    Button("Open Settings") { alerts.openSystemSettings() }.buttonStyle(PillButtonStyle())
                }
            }
        }
        .onAppear { alerts.refreshPermission() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in alerts.refreshPermission() }
        SettingsSection(title: "Tell Me When") {
            ToggleRow(title: "Charging Reaches the Limit", icon: "battery.100percent.bolt", isOn: $limitReached)
            ToggleRow(title: "The Battery Is Low", icon: "battery.25percent", isOn: $low)
            if low { SliderRow(title: "At", value: $lowLevel, range: 5...50, step: 5, label: "\(Int(lowLevel))%") }
            ToggleRow(title: "The Battery Is Hot", icon: "thermometer.high", isOn: $hot)
            if hot { SliderRow(title: "Above", value: $hotLevel, range: 35...50, step: 1, label: HistoryFormat.temperature(hotLevel)) }
            ToggleRow(title: "The Charger Can't Keep Up", icon: "powerplug.fill", help: "When the battery keeps draining for 5 minutes while plugged in.", isOn: $weakCharger)
        }
        .disabled(!alerts.isEnabled)
        .opacity(alerts.isEnabled ? 1 : 0.5)
    }
}

// MARK: - Appearance

private struct AppearancePage: View {
    @AppStorage(AppearancePrefs.mode) private var mode = "system"
    @AppStorage(AppearancePrefs.reduceTransparency) private var reduceTransparency = false
    @AppStorage(AppearancePrefs.liquidGlass) private var liquidGlass = true
    @AppStorage(AppearancePrefs.iconStyle) private var iconStyle = MenuBarStyle.native.rawValue
    @AppStorage(AppearancePrefs.stats) private var stats = ""
    @AppStorage(AppearancePrefs.rightClick) private var rightClick = RightClickAction.dashboard.rawValue
    @AppStorage(Prefs.menuBarEnergyAlert) private var showEnergyAlert = true
    @State private var appleIconShown = SystemBatteryIcon.isShown
    @AppStorage(Prefs.showPowerFlow) private var showPowerFlow = true
    @AppStorage(AppearancePrefs.showPowerMode) private var showPowerMode = true
    @AppStorage(Prefs.showEnergyApps) private var showEnergyApps = true
    @AppStorage(AppearancePrefs.showBackgroundProcesses) private var showBackground = false
    @AppStorage(Prefs.showSpecs) private var showSpecs = true

    var body: some View {
        PageHeader(title: "Appearance", subtitle: "How Stracotto looks here and in the menu bar.")
        Card(title: "Theme") {
            HStack(spacing: 14) {
                ForEach([("system", "Automatic"), ("light", "Light"), ("dark", "Dark")], id: \.0) { id, name in
                    ThemeTile(id: id, name: name, isSelected: mode == id) { mode = id }
                }
            }
        }
        .onChange(of: mode) { _, m in AppearanceMode.apply(m) }
        .padding(.bottom, 24)
        SettingsSection(title: "Surfaces") {
            ToggleRow(title: "Liquid Glass", icon: "drop.halffull", help: "Glass that picks up the colours behind it. Off uses solid panels.", isOn: $liquidGlass)
            ToggleRow(title: "Reduce Transparency", icon: "square.on.square.dashed", help: "Solid panels everywhere.", isOn: $reduceTransparency)
        }
        SettingsSection(title: "Menu Bar") {
            MenuBarSample(style: MenuBarStyle(rawValue: iconStyle) ?? .native)
            SettingRow(title: "Icon Style", icon: "battery.75percent") {
                Picker("Icon Style", selection: $iconStyle) { ForEach(MenuBarStyle.allCases) { Text($0.title).tag($0.rawValue) } }.labelsHidden().fixedSize()
            }
            SettingRow(title: "Replace the macOS Battery Icon", icon: "menubar.arrow.up.rectangle",
                       detail: appleIconShown ? "macOS's icon is still showing. Turn it off in Control Center settings." : "Done. Only Stracotto's icon shows.") {
                if appleIconShown {
                    Button("Open Settings") { SystemBatteryIcon.openSettings() }.buttonStyle(PillButtonStyle())
                } else {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 18)).foregroundStyle(Theme.charging)
                }
            }
            .onAppear { appleIconShown = SystemBatteryIcon.isShown }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in appleIconShown = SystemBatteryIcon.isShown }
            VStack(alignment: .leading, spacing: 10) {
                SettingRow(title: "Show Beside the Icon", icon: "list.bullet") { EmptyView() }
                FlowLayout(spacing: 8) { ForEach(MenuBarStat.allCases) { statChip($0) } }.padding(.leading, 42)
            }
            ToggleRow(title: "Flame for Power-Hungry Apps", icon: "flame.fill", isOn: $showEnergyAlert)
            SettingRow(title: "Right-Click", icon: "cursorarrow.click.2") {
                Picker("Right-Click", selection: $rightClick) { ForEach(RightClickAction.allCases) { Text($0.title).tag($0.rawValue) } }.labelsHidden().fixedSize()
            }
        }
        SettingsSection(title: "Menu Bar Panel") {
            ToggleRow(title: "Power Flow", icon: "point.3.connected.trianglepath.dotted", isOn: $showPowerFlow)
            ToggleRow(title: "Power Mode", icon: "leaf.fill", isOn: $showPowerMode)
            ToggleRow(title: "Power-Hungry Apps", icon: "flame.fill", isOn: $showEnergyApps)
            if showEnergyApps { ToggleRow(title: "Include Background Processes", icon: "gearshape.2.fill", isOn: $showBackground) }
            ToggleRow(title: "Battery Details", icon: "info.circle.fill", isOn: $showSpecs)
        }
    }

    private func statChip(_ stat: MenuBarStat) -> some View {
        let on = MenuBarStat.parse(stats).contains(stat)
        return Button { withAnimation(.smooth(duration: 0.2)) { stats = MenuBarStat.toggle(stat, in: stats) } } label: {
            Label(stat.title, systemImage: on ? "checkmark" : "plus").font(.system(size: 12, weight: .medium))
                .foregroundStyle(on ? .white : Theme.text)
                .padding(.horizontal, 11).frame(height: 27)
                .background(on ? AnyShapeStyle(SettingsView.Page.appearance.color.gradient) : AnyShapeStyle(.primary.opacity(0.08)), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A miniature of the window in each theme, like System Settings.
private struct ThemeTile: View {
    let id: String, name: String
    let isSelected: Bool
    let select: () -> Void
    @Environment(\.pageColor) private var color

    var body: some View {
        Button(action: select) {
            VStack(spacing: 9) {
                ZStack {
                    if id == "system" {
                        miniature(dark: false)
                        miniature(dark: true).mask(alignment: .trailing) { GeometryReader { g in Rectangle().frame(width: g.size.width / 2).offset(x: g.size.width / 2) } }
                    } else {
                        miniature(dark: id == "dark")
                    }
                }
                .frame(height: 96)
                .clipShape(.rect(cornerRadius: 13, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(isSelected ? color : .primary.opacity(0.15), lineWidth: isSelected ? 3 : 1) }
                Text(name).font(.system(size: 12.5, weight: isSelected ? .semibold : .regular))
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func miniature(dark: Bool) -> some View {
        let ink = dark ? Color.white : .black
        return ZStack(alignment: .topLeading) {
            Color(white: dark ? 0.13 : 0.95)
            LinearGradient(colors: [Theme.paused.opacity(0.45), .clear], startPoint: .topLeading, endPoint: .center)
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach([Theme.paused, Theme.charging, Theme.draining, Theme.low], id: \.self) { c in
                        HStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 2).fill(c).frame(width: 8, height: 8)
                            Capsule().fill(ink.opacity(0.25)).frame(width: 22, height: 4)
                        }
                    }
                }
                .padding(10)
                .frame(maxHeight: .infinity, alignment: .top)
                .background(ink.opacity(0.06))
                VStack(alignment: .leading, spacing: 7) {
                    Capsule().fill(ink.opacity(0.75)).frame(width: 38, height: 8)
                    Capsule().fill(ink.opacity(0.10)).frame(height: 11).overlay(alignment: .leading) { Capsule().fill(Theme.charging).frame(width: 58) }
                    RoundedRectangle(cornerRadius: 6).fill(ink.opacity(0.09))
                }
                .padding(10)
            }
        }
    }
}

/// The menu bar icon in each state, on a strip of menu bar.
private struct MenuBarSample: View {
    let style: MenuBarStyle
    private static let states: [(name: String, state: PowerState, level: Int)] = [
        ("Charging", .charging, 46), ("Holding", .paused, 80), ("On Battery", .onBattery, 64), ("Low", .onBattery, 14),
    ]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Self.states, id: \.name) { item in
                VStack(spacing: 11) {
                    MenuBarGlyph(style: style, percent: item.level, state: item.state, plugEvents: 0).scaleEffect(1.7).frame(height: 28)
                    Text(item.name).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 14)
        .background(.primary.opacity(0.05), in: .rect(cornerRadius: 14, style: .continuous))
        .padding(.vertical, 4)
    }
}

// MARK: - General

private struct GeneralPage: View {
    @State private var launchAtLogin = LaunchAtLogin.isEnabled
    @Environment(\.showWelcome) private var showWelcome
    @Environment(\.updater) private var updater
    @State private var confirmReset = false

    var body: some View {
        PageHeader(title: "General", subtitle: "Startup, updates and help.")
        SettingsSection(title: "Startup") {
            ToggleRow(title: "Open at Login", icon: "power", help: "Keeps history and alerts running.", isOn: $launchAtLogin)
                .onChange(of: launchAtLogin) { _, on in LaunchAtLogin.set(on) }
            SettingRow(title: "Welcome Tour", icon: "sparkles", detail: "Replay the first-launch introduction.") {
                Button("Show") { showWelcome() }.buttonStyle(PillButtonStyle())
            }
        }
        if let updater {
            SettingsSection(title: "Updates") {
                SettingRow(title: "Version \(updater.versionText)", icon: "arrow.down.circle.fill") {
                    Button("Check for Updates…") { updater.checkForUpdates() }.buttonStyle(PillButtonStyle()).disabled(!updater.canCheck)
                }
                ToggleRow(title: "Check Automatically", icon: "arrow.triangle.2.circlepath", help: "Once a day.",
                          isOn: Binding(get: { updater.automaticChecks }, set: { updater.automaticChecks = $0 }))
            }
        }
        SettingsSection(title: "Help") {
            SettingRow(title: "Stracotto on GitHub", icon: "questionmark.circle.fill", detail: "Source code, issues and release notes.") {
                Link("Open", destination: URL(string: "https://github.com/aaravmuthu/Stracotto")!).buttonStyle(PillButtonStyle())
            }
            SettingRow(title: "Reset Settings", icon: "arrow.counterclockwise", detail: "Restores every setting. Your macOS charge limit is left as is.") {
                Button("Reset…", role: .destructive) { confirmReset = true }.buttonStyle(PillButtonStyle())
            }
            .confirmationDialog("Reset all Stracotto settings?", isPresented: $confirmReset) {
                Button("Reset", role: .destructive) {
                    if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
                }
            }
        }
    }
}

/// Wraps chips onto as many lines as needed.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(proposal.width ?? .infinity, subviews).size
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (i, p) in arrange(bounds.width, subviews).points.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y), proposal: .unspecified)
        }
    }
    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (points: [CGPoint], size: CGSize) {
        var points: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, maxX: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width { x = 0; y += row + spacing; row = 0 }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing; row = max(row, size.height); maxX = max(maxX, x)
        }
        return (points, CGSize(width: maxX - spacing, height: y + row))
    }
}
