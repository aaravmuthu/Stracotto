import Foundation
import Observation

/// One reading a minute. Kept small: a month is about 43,000 of these.
struct HistoryPoint: Equatable, Sendable {
    var date: Date
    var percent: Int
    var watts: Double         // system load
    var temperature: Double?  // °C
    var isPluggedIn: Bool

    var csv: String {
        let temp = temperature.map { String(format: "%.1f", $0) } ?? ""
        return "\(Int(date.timeIntervalSince1970)),\(percent),\(String(format: "%.2f", watts)),\(temp),\(isPluggedIn ? 1 : 0)"
    }

    init(date: Date, percent: Int, watts: Double, temperature: Double?, isPluggedIn: Bool) {
        self.date = date; self.percent = percent; self.watts = watts
        self.temperature = temperature; self.isPluggedIn = isPluggedIn
    }

    /// Nil for anything malformed (a header, or a line cut short by a power loss), so one bad line can't lose the file.
    init?(csv line: Substring) {
        let f = line.split(separator: ",", omittingEmptySubsequences: false)
        guard f.count == 5, let t = Int(f[0]), let percent = Int(f[1]), (0...100).contains(percent),
              let watts = Double(f[2]), watts.isFinite, f[4] == "0" || f[4] == "1" else { return nil }
        self.init(date: Date(timeIntervalSince1970: TimeInterval(t)), percent: percent, watts: watts,
                  temperature: Double(f[3]), isPluggedIn: f[4] == "1")
    }
}

/// The battery's condition, once per calendar day; kept forever, since wear only shows over months.
struct HealthRecord: Codable, Equatable, Sendable, Identifiable {
    var day: Date
    var health: Int
    var capacity: Int   // mAh
    var cycles: Int
    var id: Date { day }
}

/// Battery history that survives quitting: `~/Library/Application Support/Stracotto/history.csv` and `health.json`.
/// Nothing leaves the Mac.
@MainActor @Observable
final class HistoryStore {
    private(set) var points: [HistoryPoint] = []
    private(set) var health: [HealthRecord] = []

    nonisolated static let retention: TimeInterval = 31 * 86400
    nonisolated static let header = "time,percent,watts,temperature_c,plugged_in"

    @ObservationIgnored private let directory: URL?
    /// Written in batches, so a minute-by-minute log doesn't wake the disk every minute.
    @ObservationIgnored private var unsaved: [HistoryPoint] = []
    @ObservationIgnored private var isLoaded = false
    @ObservationIgnored private(set) var loading: Task<Void, Never>?

    private var csvURL: URL? { directory?.appending(path: "history.csv") }
    private var healthURL: URL? { directory?.appending(path: "health.json") }

    static var defaultDirectory: URL { URL.applicationSupportDirectory.appending(path: "Stracotto", directoryHint: .isDirectory) }

    init(directory: URL) {
        self.directory = directory
        loading = Task { [weak self] in
            let loaded = await Self.load(from: directory, now: Date())
            guard let self else { return }
            points = loaded.points + points
            // A day recorded while loading wins over the saved copy of the same day.
            let fresh = health
            health = loaded.health.filter { old in !fresh.contains { $0.day == old.day } } + fresh
            isLoaded = true
        }
    }

    /// Fixed data for previews and snapshots; never touches the disk.
    init(fixed points: [HistoryPoint], health: [HealthRecord] = []) {
        directory = nil
        self.points = points
        self.health = health
    }

    func record(_ s: BatterySnapshot, at now: Date = Date()) {
        // `abs`: if the clock is set back, keep recording rather than waiting for it to catch up.
        if points.last.map({ abs(now.timeIntervalSince($0.date)) >= 60 }) ?? true {
            let point = HistoryPoint(date: now, percent: s.percent, watts: s.flow.systemLoad, temperature: s.temperature, isPluggedIn: s.isPluggedIn)
            points.append(point)
            unsaved.append(point)
            if let first = points.first, now.timeIntervalSince(first.date) > Self.retention + 3600 {
                points.removeAll { now.timeIntervalSince($0.date) > Self.retention }
            }
            if unsaved.count >= 5 { save() }
        }
        recordHealth(s, at: now)
    }

    private func recordHealth(_ s: BatterySnapshot, at now: Date) {
        guard let value = s.health, s.fullChargeCapacity > 0 else { return }
        let record = HealthRecord(day: Calendar.current.startOfDay(for: now), health: value, capacity: s.fullChargeCapacity, cycles: s.cycleCount)
        if let i = health.lastIndex(where: { $0.day == record.day }) {
            // Capacity wobbles by a few mAh all day; only a change worth plotting is worth a write.
            guard health[i].health != record.health || health[i].cycles != record.cycles else { return }
            health[i] = record
        } else {
            health.append(record)
        }
        saveHealth()
    }

    /// Writes anything still in memory. Called every few points and when the app quits.
    func save() {
        // Until the old file is read (and possibly compacted), appending could be lost; keep holding.
        guard isLoaded, let csvURL, !unsaved.isEmpty else { return }
        let text = unsaved.map { $0.csv + "\n" }.joined()
        do {
            if let file = try? FileHandle(forWritingTo: csvURL) {
                defer { try? file.close() }
                try file.seekToEnd()
                try file.write(contentsOf: Data(text.utf8))
            } else {
                try FileManager.default.createDirectory(at: csvURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data((Self.header + "\n" + text).utf8).write(to: csvURL, options: .atomic)
            }
            unsaved.removeAll()
        } catch {
            // Disk full or unwritable: keep the points and try again with the next batch.
        }
        saveHealth()
    }

    private func saveHealth() {
        guard isLoaded, let healthURL, !health.isEmpty, let data = try? JSONEncoder().encode(health) else { return }
        try? FileManager.default.createDirectory(at: healthURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: healthURL, options: .atomic)
    }

    func exportCSV() -> String { ([Self.header] + points.map(\.csv)).joined(separator: "\n") + "\n" }

    @concurrent nonisolated private static func load(from directory: URL, now: Date) async -> (points: [HistoryPoint], health: [HealthRecord]) {
        let url = directory.appending(path: "history.csv")
        var points: [HistoryPoint] = []
        if let text = try? String(contentsOf: url, encoding: .utf8) {
            let lines = text.split(separator: "\n")
            points = lines.compactMap { HistoryPoint(csv: $0) }.filter { now.timeIntervalSince($0.date) <= retention }
            // Rewrite once a day's worth has expired, instead of on every launch.
            if lines.count - points.count > 1440 {
                let kept = ([header] + points.map(\.csv)).joined(separator: "\n") + "\n"
                try? Data(kept.utf8).write(to: url, options: .atomic)
            }
        }
        let health = (try? Data(contentsOf: directory.appending(path: "health.json")))
            .flatMap { try? JSONDecoder().decode([HealthRecord].self, from: $0) } ?? []
        return (points, health)
    }
}

// MARK: - Reading the history

enum HistoryRange: String, CaseIterable, Identifiable {
    case day = "24h", week = "7d", month = "30d"
    var id: Self { self }
    var seconds: TimeInterval {
        switch self {
        case .day: 86400
        case .week: 7 * 86400
        case .month: 30 * 86400
        }
    }
}

enum HistoryMetric: String, CaseIterable, Identifiable {
    case charge = "Charge", power = "Power", temperature = "Temperature"
    var id: Self { self }
    func value(_ p: HistoryPoint) -> Double? {
        switch self {
        case .charge: Double(p.percent)
        case .power: p.watts
        case .temperature: p.temperature
        }
    }
}

/// Points ready to plot: averaged into a few hundred buckets and cut into runs, so sleep shows as a gap instead of an
/// invented straight line, and each run is either all plugged in or all on battery.
struct HistorySeries: Equatable, Sendable {
    struct Mark: Identifiable, Equatable, Sendable {
        let id: Int
        let date: Date
        let value: Double
        let run: Int
        let isPluggedIn: Bool
    }

    let marks: [Mark]
    let start: Date
    let end: Date

    init(points: [HistoryPoint], metric: HistoryMetric, range: HistoryRange, now: Date, buckets: Int = 240) {
        start = now.addingTimeInterval(-range.seconds)
        end = now
        let width = range.seconds / Double(buckets)
        let maxGap = max(width * 3, 300)

        struct Bucket { var index: Int; var plugged: Bool; var time = 0.0; var sum = 0.0; var count = 0.0; var first: Date; var last: Date }
        var merged: [Bucket] = []
        for p in points where p.date >= start && p.date <= now {
            guard let value = metric.value(p) else { continue }
            let offset = p.date.timeIntervalSince(start), index = Int(offset / width)
            if merged.last.map({ $0.index != index || $0.plugged != p.isPluggedIn }) ?? true {
                merged.append(Bucket(index: index, plugged: p.isPluggedIn, first: p.date, last: p.date))
            }
            let i = merged.count - 1
            merged[i].time += offset; merged[i].sum += value; merged[i].count += 1; merged[i].last = p.date
        }

        var marks: [Mark] = [], run = 0
        for (i, b) in merged.enumerated() {
            let date = start.addingTimeInterval(b.time / b.count), value = b.sum / b.count
            if i > 0 {
                let previous = merged[i - 1]
                if b.first.timeIntervalSince(previous.last) > maxGap {
                    run += 1
                } else if previous.plugged != b.plugged {
                    // Close the old run at the new one's first point so the line stays connected as it changes colour.
                    marks.append(Mark(id: marks.count, date: date, value: value, run: run, isPluggedIn: previous.plugged))
                    run += 1
                }
            }
            marks.append(Mark(id: marks.count, date: date, value: value, run: run, isPluggedIn: b.plugged))
        }
        self.marks = marks
    }

    /// The plotted point closest to a time, or nil when the time falls in a gap.
    func nearest(to date: Date) -> Mark? {
        guard let best = marks.min(by: { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }),
              abs(best.date.timeIntervalSince(date)) <= end.timeIntervalSince(start) / 60 else { return nil }
        return best
    }
}

/// What the history says about how the battery is being used.
struct HistoryInsights: Equatable, Sendable {
    var onBattery: TimeInterval = 0
    var pluggedIn: TimeInterval = 0
    /// Plugged in at 95 % or more: the state that ages lithium-ion cells fastest.
    var heldFull: TimeInterval = 0
    var averageWatts: Double?         // on battery
    var averageTemperature: Double?
    var peakTemperature: Double?
    /// Hours a full charge lasts at the rate the battery has actually been draining while awake.
    var fullChargeHours: Double?
    /// Percent lost per hour asleep and unplugged.
    var sleepDrainPerHour: Double?

    /// Readings further apart than this mean the Mac was asleep or Stracotto wasn't running.
    static let awakeGap: TimeInterval = 180

    init(points: [HistoryPoint], range: HistoryRange, now: Date) {
        let recent = points.filter { now.timeIntervalSince($0.date) <= range.seconds && $0.date <= now }
        var drained = 0.0, slept = 0.0, sleepDrop = 0.0, energy = 0.0
        for (a, b) in zip(recent, recent.dropFirst()) {
            let dt = b.date.timeIntervalSince(a.date)
            guard dt > 0 else { continue }
            if dt <= Self.awakeGap {
                if a.isPluggedIn {
                    pluggedIn += dt
                    if a.percent >= 95 { heldFull += dt }
                } else {
                    onBattery += dt
                    energy += a.watts * dt
                    if !b.isPluggedIn { drained += Double(max(a.percent - b.percent, 0)) }
                }
            } else if !a.isPluggedIn, !b.isPluggedIn, dt >= 1800, b.percent <= a.percent {
                slept += dt
                sleepDrop += Double(a.percent - b.percent)
            }
        }
        if onBattery >= 600 { averageWatts = energy / onBattery }
        // Whole-percent readings are too coarse to extrapolate from a couple of points.
        if onBattery >= 1800, drained >= 3 { fullChargeHours = 100 / (drained / (onBattery / 3600)) }
        if slept >= 3600 { sleepDrainPerHour = sleepDrop / (slept / 3600) }
        let temperatures = recent.compactMap(\.temperature)
        if !temperatures.isEmpty {
            averageTemperature = temperatures.reduce(0, +) / Double(temperatures.count)
            peakTemperature = temperatures.max()
        }
    }
}
