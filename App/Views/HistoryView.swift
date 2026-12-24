import Charts
import SwiftUI
import UniformTypeIdentifiers

/// The History page: what the battery did, how it's being used, and how it's ageing.
struct HistoryPage: View {
    @Environment(HistoryStore.self) private var store
    @State private var range = HistoryRange.day
    @State private var metric = HistoryMetric.charge
    @State private var exporting = false

    var body: some View {
        let now = store.points.last?.date ?? Date()
        let insights = HistoryInsights(points: store.points, range: range, now: now)
        PageHeader(title: "History", subtitle: "What your battery has been up to, and how it's ageing.")
        VStack(spacing: 14) {
            Card {
                HStack(spacing: 12) {
                    Picker("Show", selection: $metric) { ForEach(HistoryMetric.allCases) { Text($0.rawValue).tag($0) } }.fixedSize()
                    Spacer()
                    Picker("Period", selection: $range) { ForEach(HistoryRange.allCases) { Text($0.rawValue).tag($0) } }.fixedSize()
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                HistoryChart(series: HistorySeries(points: store.points, metric: metric, range: range, now: now), metric: metric, range: range)
                    .frame(height: 260)
            }
            InsightsGrid(insights: insights)
            Card(title: "Battery Health") { HealthTrend(records: store.health) }
        }
        .padding(.bottom, 14)
        HStack {
            Text("Kept on this Mac for 30 days; health is kept for good.").font(.system(size: 11)).foregroundStyle(.secondary)
            Spacer()
            Button("Export CSV…") { exporting = true }.buttonStyle(PillButtonStyle()).disabled(store.points.isEmpty)
        }
        .fileExporter(isPresented: $exporting, document: exporting ? CSVFile(text: store.exportCSV()) : nil,
                      contentType: .commaSeparatedText, defaultFilename: "Stracotto battery history") { _ in }
    }
}

struct CSVFile: FileDocument {
    static let readableContentTypes = [UTType.commaSeparatedText]
    let text: String
    init(text: String) { self.text = text }
    init(configuration: ReadConfiguration) throws { text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self) }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: Data(text.utf8)) }
}

struct HistoryChart: View {
    let series: HistorySeries
    let metric: HistoryMetric
    let range: HistoryRange

    var body: some View {
        if series.marks.count < 2 {
            ContentUnavailableView("Collecting Data", systemImage: "chart.xyaxis.line",
                                   description: Text("Stracotto adds a reading every minute. Check back in a little while."))
                .frame(maxWidth: .infinity)
        } else {
            chart
        }
    }

    private var chart: some View {
        Chart(series.marks) { mark in
            if metric == .charge {
                AreaMark(x: .value("Time", mark.date), y: .value(metric.rawValue, mark.value), series: .value("Run", mark.run),
                         stacking: .unstacked) // runs share an x where the charger changes; stacking would spike there
                    .foregroundStyle(LinearGradient(colors: [Self.color(mark).opacity(0.42), Self.color(mark).opacity(0.03)], startPoint: .top, endPoint: .bottom))
            }
            LineMark(x: .value("Time", mark.date), y: .value(metric.rawValue, mark.value), series: .value("Run", mark.run))
                .foregroundStyle(by: .value("Source", Self.source(mark)))
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
        }
        .chartForegroundStyleScale(["Plugged In": Theme.charging, "On Battery": Theme.paused])
        .chartXScale(domain: series.start...series.end)
        .chartYScale(domain: domain)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 6)) { _ in
                AxisGridLine().foregroundStyle(.primary.opacity(0.08))
                AxisValueLabel(format: range == .day ? .dateTime.hour() : .dateTime.month(.abbreviated).day())
            }
        }
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 5)) { value in
                AxisGridLine().foregroundStyle(.primary.opacity(0.08))
                AxisValueLabel { if let v = value.as(Double.self) { Text(Self.label(v, metric, digits: 0)) } }
            }
        }
        .chartLegend(position: .top, alignment: .leading)
        .chartOverlay { proxy in HistoryHover(proxy: proxy, series: series, metric: metric) }
    }

    private var domain: ClosedRange<Double> {
        let values = series.marks.map(\.value)
        let low = values.min() ?? 0, high = values.max() ?? 1
        switch metric {
        case .charge: return 0...100
        case .power: return 0...max(high * 1.15, 5)
        case .temperature: return (low - 3).rounded(.down)...(high + 3).rounded(.up)
        }
    }

    private static func color(_ mark: HistorySeries.Mark) -> Color { mark.isPluggedIn ? Theme.charging : Theme.paused }
    private static func source(_ mark: HistorySeries.Mark) -> String { mark.isPluggedIn ? "Plugged In" : "On Battery" }

    static func label(_ value: Double, _ metric: HistoryMetric, digits: Int) -> String {
        switch metric {
        case .charge: "\(Int(value.rounded()))%"
        case .power: value.formatted(.number.precision(.fractionLength(digits))) + " W"
        case .temperature: HistoryFormat.temperature(value)
        }
    }
}

/// The readout under the pointer. Owns its own state, so moving the mouse redraws this and not the whole chart.
private struct HistoryHover: View {
    let proxy: ChartProxy
    let series: HistorySeries
    let metric: HistoryMetric
    @State private var pointer: CGFloat?

    var body: some View {
        GeometryReader { g in
            if let anchor = proxy.plotFrame {
                let plot = g[anchor]
                Rectangle().fill(.clear).contentShape(.rect)
                    .onContinuousHover { phase in
                        if case .active(let p) = phase, plot.contains(p) { pointer = p.x - plot.minX } else { pointer = nil }
                    }
                if let pointer, let date = proxy.value(atX: pointer, as: Date.self), let mark = series.nearest(to: date),
                   let x = proxy.position(forX: mark.date), let y = proxy.position(forY: mark.value) {
                    let color = mark.isPluggedIn ? Theme.charging : Theme.paused
                    Rectangle().fill(.primary.opacity(0.25)).frame(width: 1, height: plot.height)
                        .position(x: plot.minX + x, y: plot.midY)
                    Circle().fill(color).stroke(.background, lineWidth: 2).frame(width: 10, height: 10)
                        .position(x: plot.minX + x, y: plot.minY + y)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(HistoryChart.label(mark.value, metric, digits: 1)).font(.system(size: 13, weight: .semibold)).monospacedDigit()
                        Text(mark.date.formatted(.dateTime.weekday().hour().minute())).font(.system(size: 10.5)).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 9).padding(.vertical, 6)
                    .background(.regularMaterial, in: .rect(cornerRadius: 9, style: .continuous))
                    // Kept inside the plot at both ends.
                    .position(x: min(max(plot.minX + x, plot.minX + 48), plot.maxX - 48), y: plot.minY + 20)
                }
            }
        }
        .allowsHitTesting(true)
        .accessibilityHidden(true)
    }
}

struct InsightsGrid: View {
    let insights: HistoryInsights

    var body: some View {
        let i = insights
        Grid(horizontalSpacing: 12, verticalSpacing: 12) {
            GridRow {
                SpecCell(icon: "hourglass", title: "A Full Charge Lasts", value: i.fullChargeHours.map(HistoryFormat.hours) ?? "--",
                         detail: i.fullChargeHours == nil ? "needs 30 min on battery" : "at your usual pace", tint: Theme.paused)
                SpecCell(icon: "bolt.horizontal", title: "Average Draw", value: i.averageWatts.map { $0.formatted(.number.precision(.fractionLength(1))) + " W" } ?? "--",
                         detail: "while on battery", tint: Theme.draining)
                SpecCell(icon: "battery.100percent", title: "Held Near Full", value: HistoryFormat.hours(i.heldFull / 3600),
                         detail: "plugged in at 95% or more", tint: Theme.charging)
            }
            GridRow {
                SpecCell(icon: "powerplug", title: "Plugged In", value: share.map { "\($0)%" } ?? "--", detail: "of the time it was awake", tint: Theme.charging)
                SpecCell(icon: "thermometer.medium", title: "Average Temperature", value: i.averageTemperature.map(HistoryFormat.temperature) ?? "--",
                         detail: i.peakTemperature.map { "peak \(HistoryFormat.temperature($0))" }, tint: Theme.display)
                SpecCell(icon: "moon.zzz", title: "Sleep Drain", value: i.sleepDrainPerHour.map { $0.formatted(.number.precision(.fractionLength(1))) + "% / h" } ?? "--",
                         detail: "while unplugged", tint: Theme.soc)
            }
        }
    }

    private var share: Int? {
        let total = insights.pluggedIn + insights.onBattery
        return total > 0 ? Int((insights.pluggedIn / total * 100).rounded()) : nil
    }
}

struct HealthTrend: View {
    let records: [HealthRecord]

    var body: some View {
        if let first = records.first, let last = records.last {
            HStack(spacing: 8) {
                SpecCell(icon: "heart.fill", title: "Maximum Capacity", value: "\(last.health)%", detail: change(first.health, last.health, "%", since: first), tint: Theme.charging)
                SpecCell(icon: "arrow.triangle.2.circlepath", title: "Cycles", value: "\(last.cycles)", detail: change(first.cycles, last.cycles, "", since: first), tint: Theme.soc)
            }
            if records.count > 1 {
                Chart(records) { r in
                    LineMark(x: .value("Day", r.day), y: .value("Maximum Capacity", r.health))
                        .interpolationMethod(.stepEnd)
                        .foregroundStyle(Theme.charging)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                }
                .chartYScale(domain: max((records.map(\.health).min() ?? 80) - 5, 0)...100)
                .chartYAxis { AxisMarks(values: .automatic(desiredCount: 4)) { v in
                    AxisGridLine().foregroundStyle(.primary.opacity(0.08))
                    AxisValueLabel { if let n = v.as(Int.self) { Text("\(n)%") } }
                } }
                .frame(height: 130)
            }
        } else {
            Text("Stracotto notes your battery's health once a day and charts it here.")
                .font(.system(size: 12)).foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 40)
        }
    }

    private func change(_ from: Int, _ to: Int, _ unit: String, since first: HealthRecord) -> String {
        guard records.count > 1 else { return "tracking from today" }
        let delta = to - from
        let day = first.day.formatted(.dateTime.month(.abbreviated).day())
        return delta == 0 ? "unchanged since \(day)" : "\(delta > 0 ? "+" : "−")\(abs(delta))\(unit) since \(day)"
    }
}

enum HistoryFormat {
    static func temperature(_ celsius: Double) -> String {
        Measurement(value: celsius, unit: UnitTemperature.celsius)
            .formatted(.measurement(width: .abbreviated, usage: .weather, numberFormatStyle: .number.precision(.fractionLength(0))))
    }
    @MainActor static func hours(_ hours: Double) -> String { SpecsList.shortDuration(Int((hours * 60).rounded())) }
}
