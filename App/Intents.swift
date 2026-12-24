import AppIntents

/// Stracotto's actions in Shortcuts, Spotlight and Siri. They run inside the app, so they go through the same
/// `ChargeController` as the popover and the two can't disagree.

enum ChargeLimitOption: Int, AppEnum {
    case p80 = 80, p85 = 85, p90 = 90, p95 = 95, off = 100

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Charge Limit"
    static let caseDisplayRepresentations: [ChargeLimitOption: DisplayRepresentation] = [
        .p80: "80%", .p85: "85%", .p90: "90%", .p95: "95%", .off: "Off (100%)",
    ]
}

enum ChargeIntentError: Error, CustomLocalizedStringResourceConvertible {
    case unsupported
    var localizedStringResource: LocalizedStringResource { "This Mac doesn't support macOS's charge limit." }
}

struct SetChargeLimitIntent: AppIntent {
    static let title: LocalizedStringResource = "Set Charge Limit"
    static let description = IntentDescription("Sets the level where your Mac stops charging.")

    @Parameter(title: "Limit") var limit: ChargeLimitOption
    @Dependency private var charge: ChargeController

    static var parameterSummary: some ParameterSummary { Summary("Set charge limit to \(\.$limit)") }

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        guard charge.backendStatus == .ready else { throw ChargeIntentError.unsupported }
        charge.limit = charge.snapped(limit.rawValue)
        return .result(dialog: limit == .off ? "Charge limit is off." : "Charging will stop at \(charge.limit)%.")
    }
}

struct TopUpIntent: AppIntent {
    static let title: LocalizedStringResource = "Top Up Battery"
    static let description = IntentDescription("Charges to 100% once, then goes back to your limit when you unplug.")

    @Parameter(title: "Top Up", default: true) var on: Bool
    @Dependency private var charge: ChargeController

    static var parameterSummary: some ParameterSummary { Summary("Turn Top Up \(\.$on)") }

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        guard charge.backendStatus == .ready else { throw ChargeIntentError.unsupported }
        charge.isToppingUp = on
        return .result(dialog: on ? "Topping up to 100%." : "Back to your \(charge.limit)% limit.")
    }
}

struct BatteryLevelIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Battery Details"
    static let description = IntentDescription("Returns the battery level, with a summary of power, temperature and time remaining.")

    @Dependency private var battery: BatteryMonitor

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        battery.refresh()
        let s = battery.snapshot
        var parts = ["\(s.percent)%", s.state.title.lowercased()]
        if let minutes = s.minutesRemaining {
            parts.append("\(SpecsList.shortDuration(minutes)) \(s.state == .charging ? "until charged" : "left")")
        }
        parts.append("\(s.flow.systemLoad.formatted(.number.precision(.fractionLength(1)))) W in use")
        return .result(value: s.percent, dialog: "\(parts.joined(separator: ", "))")
    }
}

struct StracottoShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: TopUpIntent(), phrases: ["Top up with \(.applicationName)", "Top up my Mac with \(.applicationName)"],
                    shortTitle: "Top Up", systemImageName: "plus.circle")
        AppShortcut(intent: SetChargeLimitIntent(), phrases: ["Set my \(.applicationName) charge limit"],
                    shortTitle: "Set Charge Limit", systemImageName: "battery.75percent")
        AppShortcut(intent: BatteryLevelIntent(), phrases: ["Check my battery with \(.applicationName)"],
                    shortTitle: "Battery Details", systemImageName: "bolt.fill")
    }
}
