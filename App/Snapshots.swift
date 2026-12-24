import SwiftUI

/// `Stracotto --dump` prints the live reading. `Stracotto --snapshot <dir>` renders the popover in each power state to PNG and exits. Used to compare against reference shots.
enum Snapshots {
    static func sampleStates() -> [(String, BatterySnapshot)] {
        var base = BatterySnapshot()
        base.cycleCount = 349; base.designCycleCount = 1000; base.health = 89; base.condition = "Good"
        base.designCapacity = 4563; base.fullChargeCapacity = 3785; base.remainingCapacity = 3028
        base.temperature = 31.4; base.voltage = 12.61; base.adapterWatts = 36; base.hardwarePercent = 80.0

        var charging = base
        charging.percent = 80; charging.state = .charging; charging.isPluggedIn = true; charging.minutesRemaining = 42; charging.amperage = 1.23
        charging.flow = PowerFlow(adapterToSystem: 20.16, adapterToBattery: 15.52, batteryToSystem: 0, systemLoad: 20.16, soc: 9.4, gpu: 2.1, display: 2.6)
        var paused = base
        paused.percent = 80; paused.state = .paused; paused.isPluggedIn = true
        paused.flow = PowerFlow(adapterToSystem: 21.07, adapterToBattery: 0, batteryToSystem: 0, systemLoad: 21.07, soc: 10.2, gpu: 1.4, display: 2.6)
        var draining = base
        draining.percent = 79; draining.state = .pluggedDraining; draining.isPluggedIn = true; draining.minutesRemaining = 95; draining.amperage = -2.6
        draining.flow = PowerFlow(adapterToSystem: 28.39, adapterToBattery: 0, batteryToSystem: 32.93, systemLoad: 61.32)
        var battery = base
        battery.percent = 27; battery.state = .onBattery; battery.minutesRemaining = 130; battery.adapterWatts = nil; battery.amperage = -1.48
        battery.flow = PowerFlow(adapterToSystem: 0, adapterToBattery: 0, batteryToSystem: 19.4, systemLoad: 14.62, soc: 1.24, gpu: 0.31, display: 1.46)
        battery.percent = 34

        // Same numbers as the user's AlDente reference screenshot, for side-by-side comparison.
        var reference = base
        reference.percent = 34; reference.state = .onBattery; reference.minutesRemaining = 48; reference.adapterWatts = nil
        reference.cycleCount = 558; reference.health = 79; reference.fullChargeCapacity = 4779; reference.temperature = 28.1
        reference.amperage = -1.76; reference.voltage = 11.0
        reference.flow = PowerFlow(adapterToSystem: 0, adapterToBattery: 0, batteryToSystem: 19.4, systemLoad: 14.62, soc: 1.24, gpu: 0.31, display: 1.46)
        var low = reference
        low.percent = 8; low.minutesRemaining = 24; low.amperage = -1.46; low.voltage = 10.74
        low.flow = PowerFlow(adapterToSystem: 0, adapterToBattery: 0, batteryToSystem: 15.7, systemLoad: 16.31, soc: nil, gpu: nil, display: 2.21)
        var live = reference
        live.percent = 42; live.flow = PowerFlow(adapterToSystem: 0, adapterToBattery: 0, batteryToSystem: 11.2, systemLoad: 11.2, soc: 3.12, gpu: 0.78, display: 1.40)
        var heavy = reference
        heavy.flow = PowerFlow(adapterToSystem: 0, adapterToBattery: 0, batteryToSystem: 24, systemLoad: 24, soc: 10.80, gpu: 2.70, display: 2.0)
        return [("live", live), ("heavy", heavy), ("charging", charging), ("paused", paused), ("draining", draining), ("battery", battery), ("reference", reference), ("low", low)]
    }

    @MainActor private static var previewWindow: NSWindow?

    /// `Stracotto --preview <charging|paused|draining|battery>` opens the popover content in a real window with sample
    /// data. Liquid Glass only renders in a live window, so this is how the glass gets checked.
    /// Add `-light` to any name for light mode.
    /// Add `-bottom` to a settings page for its lower half.
    @MainActor static func preview(_ requested: String) {
        let dark = requested.replacing("-light", with: ""), name = dark.replacing("-bottom", with: "")
        DispatchQueue.main.async {
            NSApp.appearance = NSAppearance(named: dark == requested ? .darkAqua : .aqua)
            if name == "flame" {
                // The menu bar item with the energy alert showing, for measuring its always-on animation.
                let bar = MenuBarIcon()
                    .environment(BatteryMonitor(fixed: sampleStates().first { $0.0 == "battery" }!.1))
                    .environment(EnergyMonitor(fixed: [.init(id: "/Applications/Xcode.app", name: "Xcode", watts: 9)]))
                    .padding(20).background(Color(white: 0.12))
                let window = NSWindow(contentViewController: NSHostingController(rootView: bar))
                window.title = "Stracotto Preview – flame"
                window.isReleasedWhenClosed = false
                window.center()
                NSApp.setActivationPolicy(.regular)
                window.makeKeyAndOrderFront(nil)
                NSApp.activate()
                previewWindow = window
                return
            }
            // The dashboard in another power state, or Automations before anything is scheduled.
            if name.hasPrefix("dashboard-") || name == "automations-empty" {
                let state = String(name.dropFirst(10))
                let window = name == "automations-empty" ? settingsWindow(.automations, tasks: false) : settingsWindow(.dashboard, state: state)
                window.center()
                NSApp.setActivationPolicy(.regular)
                window.makeKeyAndOrderFront(nil)
                previewWindow = window
                return
            }
            // `--preview settings-history` etc.: the dashboard window on one page, with sample data.
            if name.hasPrefix("settings-"), let page = SettingsView.Page.allCases.first(where: { "settings-" + $0.rawValue.lowercased().replacing(" ", with: "-") == name }) {
                let window = settingsWindow(page, atBottom: dark != name)
                window.center()
                NSApp.setActivationPolicy(.regular)
                window.makeKeyAndOrderFront(nil)
                NSApp.activate()
                previewWindow = window
                return
            }
            if name.hasPrefix("welcome-"), let page = Int(name.dropFirst(8)) {
                let window = NSWindow(contentViewController: NSHostingController(rootView: OnboardingView(initialPage: page, settled: true)
                    .environment(BatteryMonitor(fixed: sampleStates().first { $0.0 == "paused" }!.1))
                    .environment(ChargeController(previewLimit: 80))))
                window.isReleasedWhenClosed = false
                window.center()
                NSApp.setActivationPolicy(.regular)
                window.makeKeyAndOrderFront(nil)
                previewWindow = window
                return
            }
            let samples = sampleStates()
            guard let snap = samples.first(where: { $0.0 == name })?.1 else { return }
            let view = PopoverView()
                .background(Theme.backdrop)
                .environment(BatteryMonitor(fixed: snap))
                .environment(EnergyMonitor(fixed: name == "draining" ? sampleApps : []))
                .environment(ChargeController(previewLimit: 95))
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = "Stracotto Preview – \(name)"
            window.isReleasedWhenClosed = false
            window.center()
            NSApp.setActivationPolicy(.regular)
            window.makeKeyAndOrderFront(nil)
            NSApp.activate()
            previewWindow = window
        }
    }

    /// A made-up week: work days on battery, evenings on the charger, nights asleep.
    static func sampleHistory(now: Date = Date()) -> [HistoryPoint] {
        var points: [HistoryPoint] = [], level = 80.0, plugged = true
        let calendar = Calendar.current
        for minute in stride(from: -7 * 1440, through: 0, by: 1) {
            let date = now.addingTimeInterval(Double(minute) * 60)
            let hour = calendar.component(.hour, from: date)
            if hour < 7 { level = max(level - 0.01, 5); continue }   // asleep: no readings
            if level < 25 { plugged = true } else if hour == 8 { plugged = false } else if hour >= 20 { plugged = true }
            level = plugged ? min(level + 0.6, 80) : max(level - 0.13, 5)
            let wave = sin(Double(minute) / 47) + sin(Double(minute) / 13) * 0.5
            points.append(HistoryPoint(date: date, percent: Int(level), watts: 9 + wave * 3, temperature: 31 + wave * 1.5 + (plugged ? 2 : 0), isPluggedIn: plugged))
        }
        return points
    }

    /// The dashboard with sample data; it never touches the Mac's real limit, schedule or history.
    @MainActor private static func settingsWindow(_ page: SettingsView.Page, state: String = "battery", tasks: Bool = true, atBottom: Bool = false) -> NSWindow {
        let charge = ChargeController(previewLimit: 80)
        let today = Calendar.current.startOfDay(for: Date())
        let health = (0..<120).map { HealthRecord(day: today.addingTimeInterval(Double($0 - 119) * 86400), health: 92 - $0 / 40, capacity: 3785, cycles: 300 + $0 / 3) }
        let view = SettingsView(initialPage: page, atBottom: atBottom)
            .environment(BatteryMonitor(fixed: sampleStates().first { $0.0 == state }!.1))
            .environment(EnergyMonitor(fixed: sampleApps))
            .environment(charge)
            .environment(Scheduler(charge: charge, tasks: tasks ? Scheduler.templates.map(\.task) : []))
            .environment(HistoryStore(fixed: sampleHistory(), health: health))
            .environment(AlertCenter(live: false))
        return SettingsView.window(view)
    }

    static let sampleApps = [
        EnergyMonitor.AppEnergy(id: "/Applications/Xcode.app", name: "Xcode", watts: 9.4),
        EnergyMonitor.AppEnergy(id: "/Applications/Google Chrome.app", name: "Google Chrome", watts: 3.1),
        EnergyMonitor.AppEnergy(id: "/System/Applications/Music.app", name: "Music", watts: 1.2),
    ]

    @MainActor static func runIfRequested() {
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--preview"), i + 1 < args.count { preview(args[i + 1]); return }
        if let i = args.firstIndex(of: "--export-icon"), i + 1 < args.count {
            let renderer = ImageRenderer(content: AppIconArt().frame(width: 1024, height: 1024))
            renderer.scale = 1
            if let cg = renderer.cgImage {
                try? NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: args[i + 1]))
            }
            exit(0)
        }
        if let i = args.firstIndex(of: "--flow-frames"), i + 1 < args.count {
            // Renders the Power Flow at several moments, to check that it actually moves.
            Theme.flatGlass = true
            let dir = URL(fileURLWithPath: args[i + 1])
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let snap = sampleStates().first { $0.0 == "low" }!.1
            for f in 0..<4 {
                let start = Date()
                while Date().timeIntervalSince(start) < 0.3 { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
                let r = ImageRenderer(content: PowerFlowView(flow: snap.flow, state: snap.state, adapterWatts: nil, height: 181)
                    .frame(width: 370).padding(8).background(Theme.backdrop).environment(\.colorScheme, .dark))
                r.scale = 2
                if let cg = r.cgImage { try? NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("f\(f).png")) }
            }
            exit(0)
        }
        if args.contains("--dump") {
            let monitor = BatteryMonitor()
            monitor.chargeTarget = { MCLClient.shared.isEnabled ? (MCLClient.shared.limit ?? 100) : 100 }
            RunLoop.main.run(until: Date().addingTimeInterval(3)) // let the system_profiler health read land
            dump(monitor.snapshot)
            exit(0)
        }
        guard let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count else { return }
        let dir = URL(fileURLWithPath: args[i + 1])
        Theme.flatGlass = true
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let (charging, paused, draining, battery) = { let x = Dictionary(uniqueKeysWithValues: sampleStates()); return (x["charging"]!, x["paused"]!, x["draining"]!, x["battery"]!) }()
        // Fixed display settings for renders, held in the volatile argument domain so the user's saved
        // preferences are never touched.
        UserDefaults.standard.setVolatileDomain([
            ChargePrefs.sailing: true, ChargePrefs.sailingRange: 5.0, Prefs.showHardwarePercent: false,
            AppearancePrefs.showPowerMode: false, AppearancePrefs.stats: "", AppearancePrefs.iconStyle: MenuBarStyle.native.rawValue,
        ], forName: UserDefaults.argumentDomain)
        for (name, snap) in sampleStates() {
            let apps = name == "draining" ? [
                EnergyMonitor.AppEnergy(id: "/Applications/Xcode.app", name: "Xcode", watts: 9.4),
                EnergyMonitor.AppEnergy(id: "/Applications/Google Chrome.app", name: "Google Chrome", watts: 3.1),
                EnergyMonitor.AppEnergy(id: "/System/Applications/Music.app", name: "Music", watts: 1.2),
            ] : []
            let view = PopoverView()
                .environment(BatteryMonitor(fixed: snap))
                .environment(EnergyMonitor(fixed: apps))
                .environment(ChargeController(previewLimit: 95))
                .environment(\.colorScheme, .dark)
                .background(Theme.backdrop)
                .environment(\.colorScheme, .dark)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            if let cg = renderer.cgImage {
                let rep = NSBitmapImageRep(cgImage: cg)
                try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("\(name).png"))
            }
        }
        // The welcome, page by page, settled.
        for page in 0..<OnboardingView.pageCount {
            let view = OnboardingView(initialPage: page, settled: true)
                .environment(BatteryMonitor(fixed: sampleStates().first { $0.0 == "paused" }!.1))
                .environment(ChargeController(previewLimit: 80))
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            if let cg = renderer.cgImage {
                try? NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("onboarding-\(page).png"))
            }
        }
        // Menu bar item on a dark and a light bar.
        let timerBattery = { var b = battery; b.percent = 42; b.minutesRemaining = 155; return b }()
        for (name, snap, scheme) in [("menubar-charging", charging, ColorScheme.dark), ("menubar-battery-low", { var b = battery; b.percent = 14; return b }(), .light), ("menubar-paused", paused, .dark),
                                     ("menubar-timer-charging", charging, .dark), ("menubar-timer-battery", timerBattery, .dark)] {
            // The time readout (with its clock / charger icon) is an opt-in menu bar stat.
            UserDefaults.standard.setVolatileDomain([
                ChargePrefs.sailing: true, ChargePrefs.sailingRange: 5.0, Prefs.showHardwarePercent: false,
                AppearancePrefs.showPowerMode: false, AppearancePrefs.iconStyle: MenuBarStyle.native.rawValue,
                AppearancePrefs.stats: name.hasPrefix("menubar-timer") ? MenuBarStat.timeRemaining.rawValue : "",
            ], forName: UserDefaults.argumentDomain)
            let bar = MenuBarIcon()
                .environment(BatteryMonitor(fixed: snap))
                .environment(EnergyMonitor(fixed: name == "menubar-charging" ? [.init(id: "/Applications/Xcode.app", name: "Xcode", watts: 9)] : []))
                .padding(6)
                .background(scheme == .dark ? Color(white: 0.12) : Color(white: 0.92))
                .environment(\.colorScheme, scheme)
            let renderer = ImageRenderer(content: bar)
            renderer.scale = 4
            if let cg = renderer.cgImage {
                try? NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("\(name).png"))
            }
        }
        exit(0)
    }
}
