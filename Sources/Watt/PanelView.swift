import SwiftUI
import Charts

enum Metric: String, CaseIterable, Identifiable {
    case percent = "잔량", watts = "전력", temperature = "온도"
    var id: String { rawValue }
    var unit: String { self == .percent ? "%" : self == .watts ? "W" : "°C" }
    var title: String {
        switch self {
        case .percent: return L("잔량", "Level", "Ladestand", "残量")
        case .watts: return L("전력", "Power", "Leistung", "電力")
        case .temperature: return L("온도", "Temp", "Temp.", "温度")
        }
    }
    var color: Color { self == .percent ? .green : self == .watts ? .orange : .red }
    func value(_ s: Sample) -> Double? {
        switch self {
        case .percent: return Double(s.percent)
        case .watts: return s.watts
        case .temperature: return s.temperature
        }
    }
}

enum Span: String, CaseIterable, Identifiable {
    case day = "24시간", week = "7일"
    var id: String { rawValue }
    var title: String { self == .day ? L("24시간", "24h", "24 Std.", "24時間") : L("7일", "7d", "7 Tage", "7日") }
    var seconds: TimeInterval { self == .day ? 86400 : 7 * 86400 }
    var bucket: TimeInterval { self == .day ? 900 : 7200 } // seconds in each chart point
}

final class PanelHistorySelection: ObservableObject {
    @Published var metric = Metric.percent
    @Published var span = Span.day
}

struct PanelView: View {
    @ObservedObject var model: Model
    @ObservedObject private var historySelection: PanelHistorySelection
    @Environment(\.colorScheme) private var colorScheme
    @State private var showsDetails: Bool
    private let onToggleDetails: ((Bool) -> Void)?
    private var metric: Metric { historySelection.metric }
    private var span: Span { historySelection.span }

    init(model: Model, showsDetails: Bool = false, historySelection: PanelHistorySelection = PanelHistorySelection(),
         onToggleDetails: ((Bool) -> Void)? = nil) {
        self.model = model
        self.historySelection = historySelection
        self.onToggleDetails = onToggleDetails
        _showsDetails = State(initialValue: showsDetails)
    }

    private var systemAccentColor: Color { Color(nsColor: .controlAccentColor) }

    /// Preserve the status colors and use the Mac's accent for the normal level.
    private var levelColor: Color {
        if model.lowPower { return lowPowerColor }
        return (model.snapshot?.percent ?? 100) <= 20 ? .red : systemAccentColor
    }

    private var chargeColor: Color {
        colorScheme == .dark ? Color(red: 0.45, green: 0.78, blue: 0.64)
            : Color(red: 0.18, green: 0.44, blue: 0.35)
    }

    private var lowPowerColor: Color {
        colorScheme == .dark ? Color(red: 0.94, green: 0.79, blue: 0.46)
            : Color(red: 0.52, green: 0.35, blue: 0.07)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let demo = model.demoLabel {
                Text(demo).font(.caption.weight(.medium)).foregroundStyle(.purple).padding(.bottom, 6)
            }
            VStack(alignment: .leading, spacing: 9) {
                Text(L("배터리", "Battery", "Batterie", "バッテリー"))
                    .font(.system(size: 14, weight: .semibold))
                lowPowerRow
                if let message = model.message {
                    Text(message).font(.caption).foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.bottom, 9)
            Divider()
            statusSection.padding(.vertical, 10)
            Divider()
            detailsButton
            if showsDetails {
                VStack(alignment: .leading, spacing: 0) {
                    if let snapshot = model.snapshot {
                        PowerBandsView(snapshot: snapshot)
                        diagnostics(snapshot).padding(.top, 11)
                        Divider().padding(.vertical, 9)
                    }
                    chart
                }
                .padding(.top, 5)
                .padding(.bottom, 7)
            }
            Divider()
            footer
        }
        .padding(.horizontal, 15)
        .padding(.top, 12)
        .padding(.bottom, 4)
        .frame(width: 310)
        .fixedSize(horizontal: false, vertical: true)
        .environment(\.locale, Language.shared.locale)
    }

    private var statusSection: some View {
        let snapshot = model.snapshot
        let status = summaryStatus(snapshot)
        return VStack(alignment: .leading, spacing: 0) {
            Text(L("현재 상태", "Status", "Status", "現在の状態"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
            HStack(spacing: 9) {
                statusIcon(snapshot)
                VStack(alignment: .leading, spacing: 3) {
                    Text(status.title)
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if let detail = status.detail {
                        Text(detail)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                Spacer(minLength: 5)
                Text(snapshot.map { "\($0.percent)%" } ?? "—")
                    .font(.system(size: 15, weight: .semibold))
                    .monospacedDigit()
            }
            .padding(.top, 7)
            .padding(.bottom, 9)
            if let snapshot {
                levelBar(percent: snapshot.percent)
                summaryMetrics(snapshot).padding(.top, 8)
            }
        }
    }

    private func summaryStatus(_ snapshot: BatterySnapshot?) -> (title: String, detail: String?) {
        guard let snapshot else {
            return (L("배터리 정보 없음", "No battery information", "Keine Batterieinformationen", "バッテリー情報がありません"), nil)
        }
        if snapshot.isExternal && !snapshot.isCharging && !snapshot.fullyCharged {
            if snapshot.flow.toMacFromBattery > 0 {
                return (L("배터리 보조 공급 중", "Battery assisting", "Batterie unterstützt", "バッテリーが補助中"),
                        L("충전기와 배터리 전력을 함께 사용", "Using adapter and battery power", "Netzteil und Batterie in Betrieb", "電源とバッテリーを併用"))
            }
            return (L("전원 어댑터 사용 중", "On power adapter", "Netzbetrieb", "電源使用中"),
                    L("배터리 충전 안 함", "Battery not charging", "Batterie lädt nicht", "充電停止中"))
        }
        let title = snapshot.isExternal || snapshot.isCharging
            ? snapshot.statusText
            : L("배터리 사용 중", "On battery", "Batteriebetrieb", "バッテリー使用中")
        let time = snapshot.timeText
        return (title, time.isEmpty ? nil : time)
    }

    private func statusIcon(_ snapshot: BatterySnapshot?) -> some View {
        let charging = snapshot?.isCharging == true
        let symbol = charging ? "battery.100percent.bolt" :
            snapshot?.isExternal == true ? "powerplug.fill" : "battery.100percent"
        return Image(systemName: symbol)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(charging ? chargeColor : Color.secondary)
            .frame(width: 28, height: 28)
            .background(charging ? chargeColor.opacity(0.16) : Color.primary.opacity(0.09), in: Circle())
            .accessibilityHidden(true)
    }

    private func levelBar(percent: Int) -> some View {
        GeometryReader { geometry in
            let fraction = CGFloat(min(max(percent, 0), 100)) / 100
            Capsule().fill(Color.primary.opacity(0.13))
                .overlay(alignment: .leading) {
                    Capsule().fill(levelColor)
                        .frame(width: geometry.size.width * fraction)
                }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }

    private func summaryMetrics(_ snapshot: BatterySnapshot) -> some View {
        let power = snapshot.isMeasuring
            ? L("측정 중", "Measuring", "Wird gemessen", "測定中")
            : String(format: "%.1f W", snapshot.flow.macWatts)
        return HStack(spacing: 11) {
            summaryValue(L("소비 전력", "Power", "Verbrauch", "消費電力"), power)
            if let temperature = snapshot.temperature {
                Divider().frame(height: 11).accessibilityHidden(true)
                summaryValue(L("온도", "Temp.", "Temp.", "温度"), String(format: "%.1f °C", temperature))
            }
        }
        .font(.system(size: 12))
    }

    private func summaryValue(_ label: String, _ value: String) -> some View {
        HStack(spacing: 4) {
            Text(label).foregroundStyle(.secondary)
            Text(value).fontWeight(.medium).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    private var lowPowerRow: some View {
        let title = L("저전력 모드", "Low Power Mode", "Stromsparmodus", "低電力モード")
        return HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 13))
                .accessibilityHidden(true)
            Spacer()
            Toggle(title, isOn: Binding(get: { model.lowPower }, set: { model.setLowPower($0) }))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.regular)
                .scaleEffect(x: 0.85, y: 1, anchor: .trailing)
                .tint(systemAccentColor)
                .disabled(model.switching)
        }
        .frame(minHeight: 26)
    }

    private var detailsButton: some View {
        Button {
            if let onToggleDetails {
                onToggleDetails(!showsDetails)
            } else {
                showsDetails.toggle()
            }
        } label: {
            HStack {
                Text(L("전력 흐름 및 기록", "Power Flow and History", "Energiefluss und Verlauf", "電力フローと履歴"))
                Spacer()
                Image(systemName: showsDetails ? "chevron.down" : "chevron.right")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .font(.system(size: 13))
            .padding(.vertical, 7.5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(showsDetails ? L("펼쳐짐", "Expanded", "Ausgeklappt", "展開中")
                                         : L("접힘", "Collapsed", "Eingeklappt", "折りたたみ中"))
    }

    private var footer: some View {
        HStack {
            Button(L("배터리 설정…", "Battery Settings…", "Batterieeinstellungen …", "バッテリー設定…")) {
                System.openBatterySettings()
            }
            .buttonStyle(.plain)
            Spacer()
            if showsDetails {
                Menu {
                    Button(L("Watt 설정…", "Watt Settings…", "Watt-Einstellungen …", "Wattの設定…")) {
                        NotificationCenter.default.post(name: .wattOpenSettings, object: nil)
                    }
                    Button(L("Watt 종료", "Quit Watt", "Watt beenden", "Wattを終了")) { NSApp.terminate(nil) }
                } label: {
                    Image(systemName: "gearshape")
                        .foregroundStyle(.secondary)
                }
                .accessibilityLabel(L("Watt 메뉴", "Watt menu", "Watt-Menü", "Wattメニュー"))
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
            }
        }
        .font(.system(size: 13))
        .padding(.vertical, 7)
    }

    private func diagnostics(_ snapshot: BatterySnapshot) -> some View {
        let voltage = String(format: "%.2f V", snapshot.volts)
        let current = snapshot.isMeasuring
            ? L("측정 중", "Measuring", "Wird gemessen", "測定中")
            : String(format: "%.0f mA", abs(snapshot.amps) * 1000)
        let capacity = snapshot.healthPercent.map { String(format: "%.1f%%", $0) } ?? "—"
        let cycles = L("\(snapshot.cycleCount)회", "\(snapshot.cycleCount)", "\(snapshot.cycleCount)", "\(snapshot.cycleCount)回")
        return VStack(alignment: .leading, spacing: 7) {
            if let rated = snapshot.adapterWatts {
                let power = snapshot.inputWatts.map { String(format: "%.1f / %d W", $0, rated) } ?? "\(rated) W"
                diagnosticRow(L("충전기 입력 / 정격", "Adapter input / rated", "Netzteileingang / Nennwert", "充電器の入力 / 定格"), power)
            }
            diagnosticRow(L("배터리 전압 · 전류", "Battery voltage · current", "Spannung · Stromstärke", "バッテリー電圧・電流"), "\(voltage) · \(current)")
            diagnosticRow(L("최대 용량 · 사이클", "Max capacity · cycles", "Max. Kapazität · Ladezyklen", "最大容量・充放電回数"), "\(capacity) · \(cycles)")
        }
    }

    private func diagnosticRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Text(value).monospacedDigit().multilineTextAlignment(.trailing)
        }
        .font(.system(size: 12))
        .accessibilityElement(children: .combine)
    }

    private struct ChartPoint: Identifiable {
        var id: Date { date }
        let date: Date
        let value: Double
        let segment: Int
        let charging: Bool
    }

    /// Groups records into fixed time buckets. A bucket without records starts a new line segment.
    private func points(from start: Date) -> [ChartPoint] {
        let size = span.bucket
        var buckets: [Int: [Double]] = [:]
        var charging = Set<Int>()
        for s in model.history where s.date >= start {
            guard let v = metric.value(s) else { continue }
            let index = Int(s.date.timeIntervalSince(start) / size)
            buckets[index, default: []].append(v)
            if s.charging { charging.insert(index) }
        }
        var result: [ChartPoint] = []
        var segment = 0
        var previous: Int?
        for index in buckets.keys.sorted() {
            let values = buckets[index]!
            // Level keeps existing while the Mac is idle, so only power and temperature break.
            if metric != .percent, let previous, index != previous + 1 { segment += 1 }
            previous = index
            let value = metric == .percent ? values.last! : values.reduce(0, +) / Double(values.count)
            result.append(ChartPoint(date: start.addingTimeInterval((Double(index) + 0.5) * size), value: value, segment: segment, charging: charging.contains(index)))
        }
        return result
    }

    /// Runs of level points recorded while charging. Each starts one point early so the rise is filled from its base.
    private func chargeRuns(_ data: [ChartPoint]) -> [[ChartPoint]] {
        guard metric == .percent else { return [] }
        var runs: [[ChartPoint]] = []
        var run: [ChartPoint] = []
        for (i, p) in data.enumerated() {
            if p.charging {
                if run.isEmpty, i > 0 { run.append(data[i - 1]) }
                run.append(p)
            } else if !run.isEmpty {
                runs.append(run)
                run = []
            }
        }
        if !run.isEmpty { runs.append(run) }
        return runs.filter { $0.count > 1 }
    }

    /// Stretches of the selected period without records, shown as shaded areas.
    private func idleRanges(_ data: [ChartPoint], start: Date, end: Date) -> [(from: Date, to: Date)] {
        let half = span.bucket / 2
        var result: [(from: Date, to: Date)] = []
        var edge = start
        for p in data {
            let from = p.date.addingTimeInterval(-half)
            let beforeFirstRecord = edge == start
            if (metric != .percent || beforeFirstRecord), from.timeIntervalSince(edge) >= span.bucket - 1 {
                result.append((edge, from))
            }
            edge = p.date.addingTimeInterval(half)
        }
        if end.timeIntervalSince(edge) >= span.bucket { result.append((edge, end)) }
        return result
    }

    private func yDomain(_ values: [Double]) -> ClosedRange<Double> {
        if metric == .percent { return 0...100 }
        var low = values.min() ?? 0, high = values.max() ?? 1
        if metric == .watts { low = min(low, 0); high = max(high, 0) }
        if metric == .temperature, high - low < 10 {
            let middle = (high + low) / 2
            low = middle - 5; high = middle + 5
        }
        let pad = max((high - low) * 0.1, 0.5)
        return (low - pad)...(high + pad)
    }

    private func xGrid(start: Date, end: Date) -> [Date] {
        let calendar = Calendar.current
        var grid: [Date] = []
        if span == .day {
            var date = calendar.dateInterval(of: .hour, for: start)?.start ?? start
            while date <= end {
                if date >= start, calendar.component(.hour, from: date) % 6 == 0 { grid.append(date) }
                date = date.addingTimeInterval(3600)
            }
            return grid
        }
        var day = calendar.startOfDay(for: start)
        while day < end {
            if day >= start { grid.append(day) }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return grid
    }

    private var historyFooter: some View {
        HStack {
            Text(span == .day ? L("어제", "Yesterday", "Gestern", "昨日")
                              : L("7일 전", "7 days ago", "Vor 7 Tagen", "7日前"))
            Spacer()
            if metric == .percent {
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(chargeColor.opacity(0.35))
                        .overlay { RoundedRectangle(cornerRadius: 2).strokeBorder(chargeColor, lineWidth: 1) }
                        .frame(width: 9, height: 9)
                        .accessibilityHidden(true)
                    Text(L("충전", "Charging", "Laden", "充電"))
                }
                Spacer()
            }
            Text(L("지금", "Now", "Jetzt", "現在"))
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .padding(.trailing, 33)
    }

    private var historyControls: some View {
        ViewThatFits(in: .horizontal) {
            historyControlRow.controlSize(.regular)
            historyControlRow.controlSize(.small)
            VStack(alignment: .leading, spacing: 6) {
                metricPicker
                spanPicker
            }
            .controlSize(.small)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
    }

    private var historyControlRow: some View {
        HStack {
            metricPicker.frame(maxWidth: .infinity, alignment: .leading)
            spanPicker.frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var metricPicker: some View {
        Picker(L("기록 항목", "History metric", "Messgröße", "履歴の項目"), selection: $historySelection.metric) {
            ForEach(Metric.allCases) { Text($0.title).tag($0) }
        }
    }

    private var spanPicker: some View {
        Picker(L("기록 기간", "History period", "Zeitraum", "履歴の期間"), selection: $historySelection.span) {
            ForEach(Span.allCases) { Text($0.title).tag($0) }
        }
    }

    private var chart: some View {
        VStack(alignment: .leading, spacing: 6) {
            historyControls

            let end = Date()
            let start = end.addingTimeInterval(-span.seconds)
            let data = points(from: start)
            if data.count < 2 {
                Text(L("기록을 모으는 중입니다", "Collecting history", "Verlauf wird gesammelt", "履歴を収集しています")).font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 110)
            } else {
                let domain = yDomain(data.map(\.value))
                let base = metric == .watts ? 0 : domain.lowerBound
                let charges = chargeRuns(data)
                let lineColor = metric == .percent ? chargeColor : metric.color
                let lonely = Set(Dictionary(grouping: data, by: \.segment).filter { $0.value.count == 1 }.keys)
                Chart {
                    ForEach(idleRanges(data, start: start, end: end), id: \.from) { range in
                        RectangleMark(xStart: .value("시작", range.from), xEnd: .value("끝", range.to))
                            .foregroundStyle(Color.primary.opacity(0.09))
                            .annotation(position: .overlay, alignment: .top, spacing: 4) {
                                if span == .day, range.to.timeIntervalSince(range.from) >= 4 * 3600 {
                                    Text(metric == .percent ? L("기록 없음", "No records", "Keine Daten", "記録なし")
                                                            : L("사용 안 함", "Not in use", "Nicht benutzt", "未使用"))
                                        .font(.system(size: 10)).foregroundStyle(.secondary).fixedSize()
                                }
                            }
                    }
                    if metric == .watts {
                        RuleMark(y: .value("0", 0)).foregroundStyle(Color.primary.opacity(0.35))
                    }
                    ForEach(Array(charges.enumerated()), id: \.offset) { i, run in
                        ForEach(run) { p in
                            AreaMark(x: .value("시간", p.date), yStart: .value("기준", base), yEnd: .value(metric.rawValue, p.value),
                                     series: .value("충전", "charge-\(i)"))
                                .foregroundStyle(chargeColor.opacity(0.32))
                                .interpolationMethod(.monotone)
                        }
                    }
                    ForEach(data) { p in
                        AreaMark(x: .value("시간", p.date), yStart: .value("기준", base), yEnd: .value(metric.rawValue, p.value),
                                 series: .value("구간", p.segment))
                            .foregroundStyle(lineColor.opacity(0.14))
                            .interpolationMethod(metric == .percent ? .monotone : .linear)
                        LineMark(x: .value("시간", p.date), y: .value(metric.rawValue, p.value), series: .value("구간", p.segment))
                            .foregroundStyle(lineColor)
                            .interpolationMethod(metric == .percent ? .monotone : .linear)
                        if lonely.contains(p.segment) {
                            PointMark(x: .value("시간", p.date), y: .value(metric.rawValue, p.value))
                                .symbolSize(10).foregroundStyle(lineColor)
                        }
                    }
                }
                .chartXScale(domain: start...end)
                .chartYScale(domain: domain)
                .chartXAxis {
                    AxisMarks(values: xGrid(start: start, end: end)) { _ in AxisGridLine() }
                }
                .chartYAxis {
                    if metric == .percent {
                        AxisMarks(position: .trailing, values: [0, 50, 100]) { value in
                            AxisGridLine()
                            AxisValueLabel {
                                if let percent = value.as(Int.self) {
                                    Text(percent == 100 ? "100%" : "\(percent)")
                                }
                            }
                        }
                    } else {
                        AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
                            AxisGridLine()
                            AxisValueLabel {
                                if let number = value.as(Double.self) {
                                    Text("\(number.formatted(.number.precision(.fractionLength(0...1)).locale(Language.shared.locale))) \(metric.unit)")
                                }
                            }
                        }
                    }
                }
                .font(.system(size: 11))
                .frame(height: 81)
                historyFooter
            }
        }
    }
}
