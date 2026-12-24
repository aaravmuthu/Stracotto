import Foundation
import Testing

/// The one app constant the shared sources need.
enum Prefs { static let chargeLimit = "test.chargeLimit" }

private let t0 = Date(timeIntervalSince1970: 1_790_000_000)
private func point(_ minute: Double, _ percent: Int, watts: Double = 10, temp: Double? = 30, plugged: Bool = false) -> HistoryPoint {
    HistoryPoint(date: t0.addingTimeInterval(minute * 60), percent: percent, watts: watts, temperature: temp, isPluggedIn: plugged)
}
private func battery(_ percent: Int, _ state: PowerState, temp: Double? = 30) -> BatterySnapshot {
    var s = BatterySnapshot()
    s.percent = percent; s.state = state; s.isPluggedIn = state != .onBattery; s.temperature = temp
    s.health = 90; s.fullChargeCapacity = 4000; s.cycleCount = 100
    return s
}

@Suite struct HistoryTests {
    @Test func csvRoundTripsAndRejectsDamage() {
        let p = point(0, 55, watts: 7.25, temp: nil, plugged: true)
        #expect(HistoryPoint(csv: Substring(p.csv)) == p)
        for bad in ["", HistoryStore.header, "1790000000,55,7", "1790000000,155,7.2,,1", "1790000000,55,nan,,1"] {
            #expect(HistoryPoint(csv: Substring(bad)) == nil)
        }
    }

    @Test @MainActor func survivesRelaunchAndATornLine() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "stracotto-\(UUID())")
        defer { try? FileManager.default.removeItem(at: dir) }
        let start = Date().addingTimeInterval(-600)
        let first = HistoryStore(directory: dir)
        await first.loading?.value
        for m in 0..<7 { first.record(battery(80 - m, .onBattery), at: start.addingTimeInterval(Double(m) * 60)) }
        first.record(battery(1, .onBattery), at: start.addingTimeInterval(6 * 60 + 15)) // too soon to count
        first.save()

        let file = try FileHandle(forWritingTo: dir.appending(path: "history.csv"))
        try file.seekToEnd(); try file.write(contentsOf: Data("17900\n".utf8)); try file.close()

        let second = HistoryStore(directory: dir)
        // Recorded before the file has finished loading: must end up after the old points, not replace them.
        second.record(battery(70, .onBattery), at: start.addingTimeInterval(8 * 60))
        await second.loading?.value
        #expect(second.points.map(\.percent) == [80, 79, 78, 77, 76, 75, 74, 70])
        #expect(second.health.count == 1)
        second.save()
        let third = HistoryStore(directory: dir)
        await third.loading?.value
        #expect(third.points.count == 8)
    }

    @Test func seriesBreaksAcrossSleepAndColoursByPower() {
        let points = (0..<30).map { point(Double($0), 80 - $0) } + (300..<330).map { point(Double($0), 40, plugged: $0 >= 315) }
        let series = HistorySeries(points: points, metric: .charge, range: .day, now: t0.addingTimeInterval(330 * 60))
        #expect(Set(series.marks.map(\.run)).count == 3)
        for (_, run) in Dictionary(grouping: series.marks, by: \.run) { #expect(Set(run.map(\.isPluggedIn)).count == 1) }
        #expect(series.nearest(to: t0.addingTimeInterval(150 * 60)) == nil)
        #expect(series.nearest(to: t0.addingTimeInterval(310 * 60)) != nil)
    }

    @Test func monthOfReadingsStaysSmall() {
        let points = (0..<43_000).map { point(Double($0), $0 % 100, plugged: $0 % 700 < 100) }
        let series = HistorySeries(points: points, metric: .power, range: .month, now: points.last!.date)
        #expect(series.marks.count < 600)
    }

    @Test func insights() throws {
        // An hour awake losing 10 %, two hours asleep losing 2 %, an hour held at 100 % on the charger.
        let points = (0...60).map { point(Double($0), 80 - $0 / 6) } + [point(180, 68)] + (181...241).map { point(Double($0), 100, plugged: true) }
        let i = HistoryInsights(points: points, range: .day, now: points.last!.date)
        #expect(abs(try #require(i.fullChargeHours) - 10) < 0.3)
        #expect(abs(try #require(i.sleepDrainPerHour) - 1) < 0.01)
        #expect(abs(i.heldFull - 3600) < 1)
        #expect(abs(try #require(i.averageWatts) - 10) < 0.01)
        #expect(HistoryInsights(points: [], range: .day, now: t0) == HistoryInsights(points: [point(0, 5)], range: .day, now: t0.addingTimeInterval(1e7)))
    }
}

@Suite struct AlertTests {
    let settings = AlertRules.Settings()

    @Test func limitOnlyAfterActuallyCharging() {
        var rules = AlertRules()
        #expect(rules.evaluate(battery(90, .paused), target: 80, settings: settings, now: t0) == [])
        #expect(rules.evaluate(battery(60, .onBattery), target: 80, settings: settings, now: t0) == [])
        #expect(rules.evaluate(battery(79, .charging), target: 80, settings: settings, now: t0) == [])
        #expect(rules.evaluate(battery(80, .paused), target: 80, settings: settings, now: t0) == [.limitReached(percent: 80)])
        #expect(rules.evaluate(battery(80, .paused), target: 80, settings: settings, now: t0) == [])
    }

    @Test func lowFiresOnceUntilRecharged() {
        var rules = AlertRules()
        #expect(rules.evaluate(battery(21, .onBattery), target: 80, settings: settings, now: t0) == [])
        #expect(rules.evaluate(battery(20, .onBattery), target: 80, settings: settings, now: t0) == [.low(percent: 20, minutes: nil)])
        #expect(rules.evaluate(battery(19, .onBattery), target: 80, settings: settings, now: t0) == [])
        _ = rules.evaluate(battery(19, .charging), target: 80, settings: settings, now: t0)
        #expect(rules.evaluate(battery(18, .onBattery), target: 80, settings: settings, now: t0).count == 1)
    }

    @Test func hotNeedsToCoolBeforeRepeating() {
        var rules = AlertRules()
        let fired = [39.0, 40, 39, 41, 36, 40].map { rules.evaluate(battery(60, .onBattery, temp: $0), target: 80, settings: settings, now: t0).count }
        #expect(fired == [0, 1, 0, 0, 0, 1])
    }

    @Test func weakChargerWaitsFiveMinutes() {
        var rules = AlertRules()
        let fired = [0.0, 299, 300, 600].map { rules.evaluate(battery(60, .pluggedDraining), target: 80, settings: settings, now: t0.addingTimeInterval($0)).count }
        #expect(fired == [0, 0, 1, 0])
    }
}

private final class FakeLimiter: ChargeLimiting {
    var isSupported = true, isEnabled = true, limit: Int? = 80, availableLimits = [80, 85, 90, 95, 100]
    var overrides = 0
    func setLimit(_ value: Int) -> Bool { limit = value; return true }
    func overrideTarget(_ value: Int) -> Bool { overrides += 1; return true }
    func enable() -> Bool { isEnabled = true; return true }
    func disable() -> Bool { isEnabled = false; return true }
}

@MainActor @Suite(.serialized) struct ChargeTests {
    @Test func topUpOnBatteryWaitsForTheCharger() {
        let fake = FakeLimiter(), charge = ChargeController(mcl: fake, observesSystem: false)
        charge.batteryChanged(battery(60, .onBattery))
        charge.toggleTopUp()
        charge.batteryChanged(battery(59, .onBattery))
        #expect(charge.isTopUpWaiting)
        charge.batteryChanged(battery(59, .charging))
        #expect(charge.isToppingUp && !charge.isTopUpWaiting && fake.overrides == 2)
        charge.batteryChanged(battery(99, .onBattery))
        #expect(!charge.isToppingUp && fake.limit == 80)
    }

    @Test func limitOffDisables() {
        let fake = FakeLimiter(), charge = ChargeController(mcl: fake, observesSystem: false)
        charge.limit = 100
        #expect(!fake.isEnabled)
        charge.limit = 90
        #expect(fake.isEnabled && fake.limit == 90)
    }

    @Test func schedulerIsHonestAboutWhatItCannotDo() throws {
        let d = UserDefaults.standard
        defer { ["schedule.tasks", "schedule.history", Prefs.chargeLimit].forEach(d.removeObject) }
        let due = Date().addingTimeInterval(-60)
        let tasks: [Scheduler.Task] = [.init(action: .lowPowerOn, date: due, repeats: .never), .init(action: .setLimit(90), date: due, repeats: .daily)]
        d.set(try JSONEncoder().encode(tasks), forKey: "schedule.tasks")
        let fake = FakeLimiter()
        let scheduler = Scheduler(charge: ChargeController(mcl: fake, observesSystem: false))
        #expect(fake.limit == 90)
        #expect(scheduler.history.first { $0.title.contains("Low Power") }?.note != nil)
        #expect(scheduler.history.first { $0.title.contains("90") }?.note == nil)
    }
}
