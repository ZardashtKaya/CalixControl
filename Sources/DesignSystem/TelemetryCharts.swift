import Charts
import SwiftUI

// MARK: - Formatting Helpers

enum TelemetryFormatter {
    /// Formats large packet counts cleanly (`850`, `42.8K`, `1.4M`, `2.1B`).
    static func abbreviatedCount(_ count: Int) -> String {
        let absVal = Double(abs(count))
        let sign = count < 0 ? "-" : ""
        switch absVal {
        case 1_000_000_000...:
            return String(format: "%@%.1fB", sign, absVal / 1_000_000_000)
        case 1_000_000...:
            return String(format: "%@%.1fM", sign, absVal / 1_000_000)
        case 1_000...:
            return String(format: "%@%.1fK", sign, absVal / 1_000)
        default:
            return "\(count)"
        }
    }

    /// Formats latency milliseconds neatly (`1.4`, `18.2`, `142`).
    static func latencyMs(_ value: Double) -> String {
        if value >= 100 {
            return String(format: "%.0f", value)
        }
        return String(format: "%.1f", value)
    }

    /// Maps latency (ms) to a semantic health color.
    static func latencyColor(_ ms: Double) -> Color {
        switch ms {
        case ..<15:
            return CalixTheme.Colors.healthy
        case 15..<45:
            return CalixTheme.Colors.band5GHz
        case 45..<100:
            return CalixTheme.Colors.warning
        default:
            return CalixTheme.Colors.critical
        }
    }
}

// MARK: - 1. Latency Sparkline Chart

/// Single timestamped ping / gateway round-trip latency sample in milliseconds.
struct LatencySample: Identifiable, Sendable, Hashable {
    let id: UUID
    let timestamp: Date
    let latencyMs: Double

    init(id: UUID = UUID(), timestamp: Date = .now, latencyMs: Double) {
        self.id = id
        self.timestamp = timestamp
        self.latencyMs = max(0, latencyMs)
    }
}

/// Smooth area + line sparkline chart for live gateway/WAN ping latency with interactive scrubbing
/// and min / avg / max telemetry summary.
struct LatencySparklineChart: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedIndex: Int?

    let title: String
    var subtitle: String?
    let samples: [LatencySample]
    var isLive: Bool = true

    init(
        title: String = "Gateway Latency",
        subtitle: String? = "HTTP round-trip telemetry",
        samples: [LatencySample],
        isLive: Bool = true
    ) {
        self.title = title
        self.subtitle = subtitle
        self.samples = samples
        self.isLive = isLive
    }

    /// Convenience initializer when callers have raw millisecond values in chronological order.
    init(
        title: String = "Gateway Latency",
        subtitle: String? = "HTTP round-trip telemetry",
        valuesMs: [Double],
        isLive: Bool = true
    ) {
        let now = Date.now
        let mapped = valuesMs.enumerated().map { offset, ms in
            LatencySample(
                timestamp: now.addingTimeInterval(Double(offset - valuesMs.count)),
                latencyMs: ms
            )
        }
        self.init(title: title, subtitle: subtitle, samples: mapped, isLive: isLive)
    }

    private struct IndexedSample: Identifiable, Sendable {
        let index: Int
        let sample: LatencySample
        var id: UUID { sample.id }
    }

    private var indexedSamples: [IndexedSample] {
        samples.enumerated().map { IndexedSample(index: $0.offset, sample: $0.element) }
    }

    private var minMs: Double {
        samples.map(\.latencyMs).min() ?? 0
    }

    private var maxMs: Double {
        samples.map(\.latencyMs).max() ?? 0
    }

    private var avgMs: Double {
        guard !samples.isEmpty else { return 0 }
        return samples.reduce(0) { $0 + $1.latencyMs } / Double(samples.count)
    }

    private var activeSample: IndexedSample? {
        if let selectedIndex,
           let match = indexedSamples.first(where: { $0.index == selectedIndex }) {
            return match
        }
        return indexedSamples.last
    }

    private var accentTint: Color {
        guard let latest = activeSample?.sample.latencyMs else {
            return CalixTheme.Colors.band5GHz
        }
        return TelemetryFormatter.latencyColor(latest)
    }

    private var yUpperBound: Double {
        max(maxMs * 1.28, 10.0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            header

            if samples.isEmpty {
                emptyPlaceholder
            } else {
                chartView
                summaryStrip
            }
        }
        .routerCard(padding: CalixTheme.Spacing.lg, cornerRadius: CalixTheme.Radius.lg)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: CalixTheme.Spacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: CalixTheme.Spacing.xs) {
                    Text(title)
                        .font(CalixTheme.Typography.sectionTitle)
                        .foregroundStyle(CalixTheme.Colors.textPrimary)

                    if isLive && !samples.isEmpty {
                        StatusPulseDot(color: accentTint, size: 6, animate: true)
                    }
                }

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(CalixTheme.Typography.caption)
                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                }
            }

            Spacer(minLength: CalixTheme.Spacing.sm)

            if let current = activeSample?.sample {
                VStack(alignment: .trailing, spacing: 1) {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(TelemetryFormatter.latencyMs(current.latencyMs))
                            .font(CalixTheme.Typography.metricValue)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .foregroundStyle(accentTint)
                        Text("ms")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                    }
                    .animation(.snappy(duration: 0.2), value: current.latencyMs)

                    Text(selectedIndex == nil ? "Latest" : "Selected")
                        .font(CalixTheme.Typography.badge)
                        .foregroundStyle(CalixTheme.Colors.textTertiary)
                }
            }
        }
    }

    private var chartView: some View {
        Chart {
            ForEach(indexedSamples) { entry in
                AreaMark(
                    x: .value("Sample", entry.index),
                    yStart: .value("Zero", 0),
                    yEnd: .value("Latency", entry.sample.latencyMs)
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(CalixTheme.Gradients.telemetryArea(tint: accentTint))

                LineMark(
                    x: .value("Sample", entry.index),
                    y: .value("Latency", entry.sample.latencyMs)
                )
                .interpolationMethod(.catmullRom)
                .lineStyle(StrokeStyle(lineWidth: 2.25, lineCap: .round, lineJoin: .round))
                .foregroundStyle(accentTint)
                .accessibilityLabel("Sample \(entry.index + 1)")
                .accessibilityValue("\(TelemetryFormatter.latencyMs(entry.sample.latencyMs)) milliseconds")
            }

            if samples.count >= 2 {
                RuleMark(y: .value("Average", avgMs))
                    .foregroundStyle(CalixTheme.Colors.textTertiary.opacity(0.55))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }

            if let highlighted = activeSample {
                if selectedIndex != nil {
                    RuleMark(x: .value("Selected", highlighted.index))
                        .foregroundStyle(accentTint.opacity(0.45))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }

                PointMark(
                    x: .value("Sample", highlighted.index),
                    y: .value("Latency", highlighted.sample.latencyMs)
                )
                .symbolSize(selectedIndex != nil ? 64 : 48)
                .foregroundStyle(accentTint)
            }
        }
        .chartYScale(domain: 0...yUpperBound)
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.6, dash: [3, 4]))
                    .foregroundStyle(CalixTheme.Colors.cardBorder.opacity(0.75))
                AxisValueLabel {
                    if let ms = value.as(Double.self) {
                        Text("\(Int(ms.rounded())) ms")
                            .font(CalixTheme.Typography.monoCaption)
                            .foregroundStyle(CalixTheme.Colors.textTertiary)
                    }
                }
            }
        }
        .chartXSelection(value: $selectedIndex)
        .onChange(of: selectedIndex) { oldValue, newValue in
            if newValue != nil && newValue != oldValue {
                Haptics.selection()
            }
        }
        .frame(minHeight: 118, maxHeight: 168)
        .accessibilityChartDescriptor(LatencyAccessibilityDescriptor(samples: samples))
    }

    private var summaryStrip: some View {
        HStack(spacing: CalixTheme.Spacing.sm) {
            statPill(label: "MIN", value: "\(TelemetryFormatter.latencyMs(minMs)) ms", tint: CalixTheme.Colors.healthy)
            statPill(label: "AVG", value: "\(TelemetryFormatter.latencyMs(avgMs)) ms", tint: CalixTheme.Colors.band5GHz)
            statPill(label: "MAX", value: "\(TelemetryFormatter.latencyMs(maxMs)) ms", tint: TelemetryFormatter.latencyColor(maxMs))
        }
    }

    private func statPill(label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .tracking(0.5)
                .foregroundStyle(CalixTheme.Colors.textTertiary)
            Text(value)
                .font(.system(.footnote, design: .rounded, weight: .semibold))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(tint)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, CalixTheme.Spacing.sm)
        .padding(.vertical, CalixTheme.Spacing.xs)
        .background(
            CalixTheme.Colors.cardSurfaceElevated.opacity(colorScheme == .dark ? 0.72 : 0.9),
            in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
        )
    }

    private var emptyPlaceholder: some View {
        VStack(spacing: CalixTheme.Spacing.sm) {
            Image(systemName: "waveform.path.ecg")
                .font(.title3)
                .foregroundStyle(CalixTheme.Colors.textTertiary)
            Text("Collecting latency samples…")
                .font(CalixTheme.Typography.caption)
                .foregroundStyle(CalixTheme.Colors.textSecondary)
        }
        .frame(maxWidth: .infinity, minHeight: 110)
        .background(
            CalixTheme.Colors.cardSurfaceElevated.opacity(0.6),
            in: RoundedRectangle(cornerRadius: CalixTheme.Radius.md, style: .continuous)
        )
    }
}

private struct LatencyAccessibilityDescriptor: AXChartDescriptorRepresentable {
    let samples: [LatencySample]

    func makeChartDescriptor() -> AXChartDescriptor {
        let xAxis = AXNumericDataAxisDescriptor(
            title: "Sample",
            range: 1...Double(max(samples.count, 1)),
            gridlinePositions: []
        ) { "Sample \(Int($0))" }

        let maxMs = max(samples.map(\.latencyMs).max() ?? 10, 10)
        let yAxis = AXNumericDataAxisDescriptor(
            title: "Latency",
            range: 0...maxMs,
            gridlinePositions: []
        ) { "\(TelemetryFormatter.latencyMs($0)) ms" }

        let points = samples.enumerated().map { idx, item in
            AXDataPoint(x: Double(idx + 1), y: item.latencyMs)
        }
        let series = AXDataSeriesDescriptor(name: "Latency", isContinuous: true, dataPoints: points)

        return AXChartDescriptor(
            title: "Gateway Latency",
            summary: samples.isEmpty ? "No samples recorded" : "\(samples.count) latency samples",
            xAxis: xAxis,
            yAxis: yAxis,
            additionalAxes: [],
            series: [series]
        )
    }
}

// MARK: - 2. Packet Traffic Chart

/// Per-SSID wireless TX / RX packet count summary for `PacketTrafficChart`.
struct PacketTrafficItem: Identifiable, Sendable, Hashable {
    let id: String
    let label: String
    let band: NetworkBandKind
    let txPackets: Int
    let rxPackets: Int

    var totalPackets: Int { txPackets + rxPackets }

    init(
        id: String? = nil,
        label: String,
        band: NetworkBandKind,
        txPackets: Int,
        rxPackets: Int
    ) {
        self.id = id ?? "\(band.title)-\(label)"
        self.label = label
        self.band = band
        self.txPackets = max(0, txPackets)
        self.rxPackets = max(0, rxPackets)
    }
}

/// Comparative horizontal bar chart breaking down Wi-Fi SSID TX (sent) vs RX (received) packet traffic.
struct PacketTrafficChart: View {
    @Environment(\.colorScheme) private var colorScheme

    let title: String
    var subtitle: String?
    let items: [PacketTrafficItem]

    init(
        title: String = "Wi-Fi Packet Traffic",
        subtitle: String? = "Sent (TX) vs. Received (RX) packets by SSID",
        items: [PacketTrafficItem]
    ) {
        self.title = title
        self.subtitle = subtitle
        self.items = items
    }

    private struct TrafficBarRow: Identifiable, Sendable {
        let id: String
        let networkLabel: String
        let direction: String
        let packets: Int
    }

    private var rows: [TrafficBarRow] {
        items.flatMap { item in
            let displayName = "\(item.label) (\(item.band.title))"
            return [
                TrafficBarRow(id: "\(item.id)-tx", networkLabel: displayName, direction: "TX", packets: item.txPackets),
                TrafficBarRow(id: "\(item.id)-rx", networkLabel: displayName, direction: "RX", packets: item.rxPackets)
            ]
        }
    }

    private var totalTX: Int { items.reduce(0) { $0 + $1.txPackets } }
    private var totalRX: Int { items.reduce(0) { $0 + $1.rxPackets } }
    private var maxSingleBar: Int {
        max(rows.map(\.packets).max() ?? 1, 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            header

            if items.isEmpty || (totalTX == 0 && totalRX == 0) {
                emptyPlaceholder
            } else {
                chartView
                summaryStrip
            }
        }
        .routerCard(padding: CalixTheme.Spacing.lg, cornerRadius: CalixTheme.Radius.lg)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: CalixTheme.Spacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(CalixTheme.Typography.sectionTitle)
                    .foregroundStyle(CalixTheme.Colors.textPrimary)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(CalixTheme.Typography.caption)
                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                }
            }

            Spacer(minLength: CalixTheme.Spacing.xs)

            HStack(spacing: 10) {
                legendDot(label: "TX", color: CalixTheme.Colors.band5GHz)
                legendDot(label: "RX", color: CalixTheme.Colors.bandEthernet)
            }
        }
    }

    private func legendDot(label: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(label)
                .font(CalixTheme.Typography.badge)
                .foregroundStyle(CalixTheme.Colors.textSecondary)
        }
    }

    private var chartView: some View {
        let minH = max(124, CGFloat(items.count) * 58)
        let maxH = max(188, CGFloat(items.count) * 76)

        return Chart(rows) { row in
            BarMark(
                x: .value("Packets", row.packets),
                y: .value("Network", row.networkLabel)
            )
            .foregroundStyle(by: .value("Direction", row.direction))
            .position(by: .value("Direction", row.direction))
            .cornerRadius(5)
            .annotation(position: .trailing, alignment: .leading, spacing: 4) {
                Text(TelemetryFormatter.abbreviatedCount(row.packets))
                    .font(CalixTheme.Typography.monoCaption)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
            }
            .accessibilityLabel("\(row.networkLabel) \(row.direction)")
            .accessibilityValue("\(TelemetryFormatter.abbreviatedCount(row.packets)) packets")
        }
        .chartForegroundStyleScale([
            "TX": CalixTheme.Colors.band5GHz,
            "RX": CalixTheme.Colors.bandEthernet
        ])
        .chartXScale(domain: 0...Int(Double(maxSingleBar) * 1.24))
        .chartLegend(.hidden)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.6, dash: [3, 4]))
                    .foregroundStyle(CalixTheme.Colors.cardBorder.opacity(0.75))
                AxisValueLabel {
                    if let num = value.as(Int.self) {
                        Text(TelemetryFormatter.abbreviatedCount(num))
                            .font(CalixTheme.Typography.monoCaption)
                            .foregroundStyle(CalixTheme.Colors.textTertiary)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks { value in
                AxisValueLabel {
                    if let name = value.as(String.self) {
                        Text(name)
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textPrimary)
                            .lineLimit(1)
                    }
                }
            }
        }
        .frame(minHeight: minH, maxHeight: maxH)
    }

    private var summaryStrip: some View {
        HStack(spacing: CalixTheme.Spacing.sm) {
            trafficPill(title: "TOTAL TX", count: totalTX, tint: CalixTheme.Colors.band5GHz)
            trafficPill(title: "TOTAL RX", count: totalRX, tint: CalixTheme.Colors.bandEthernet)
            trafficPill(title: "COMBINED", count: totalTX + totalRX, tint: CalixTheme.Colors.accent)
        }
    }

    private func trafficPill(title: String, count: Int, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .tracking(0.5)
                .foregroundStyle(CalixTheme.Colors.textTertiary)
            Text(TelemetryFormatter.abbreviatedCount(count))
                .font(.system(.footnote, design: .rounded, weight: .semibold))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, CalixTheme.Spacing.sm)
        .padding(.vertical, CalixTheme.Spacing.xs)
        .background(
            CalixTheme.Colors.cardSurfaceElevated.opacity(colorScheme == .dark ? 0.72 : 0.9),
            in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
        )
    }

    private var emptyPlaceholder: some View {
        VStack(spacing: CalixTheme.Spacing.sm) {
            Image(systemName: "chart.bar.xaxis")
                .font(.title3)
                .foregroundStyle(CalixTheme.Colors.textTertiary)
            Text("No Wi-Fi packet counters reported yet")
                .font(CalixTheme.Typography.caption)
                .foregroundStyle(CalixTheme.Colors.textSecondary)
        }
        .frame(maxWidth: .infinity, minHeight: 108)
        .background(
            CalixTheme.Colors.cardSurfaceElevated.opacity(0.6),
            in: RoundedRectangle(cornerRadius: CalixTheme.Radius.md, style: .continuous)
        )
    }
}

// MARK: - 3. Signal Histogram Chart

/// Connected Wi-Fi client RSSI sample for `SignalHistogramChart`.
struct SignalClientSample: Identifiable, Sendable, Hashable {
    let id: String
    let name: String
    let rssi: Int
    let band: NetworkBandKind?

    var quality: SignalQuality {
        SignalQuality(rssi: rssi)
    }

    /// Normalized 0...100 visual signal strength score mapped from -95 dBm (0) to -35 dBm (100).
    var normalizedStrength: Double {
        let clamped = min(max(Double(rssi), -95.0), -35.0)
        return ((clamped + 95.0) / 60.0) * 100.0
    }

    init(
        id: String? = nil,
        name: String,
        rssi: Int,
        band: NetworkBandKind? = nil
    ) {
        self.id = id ?? "\(name)-\(rssi)"
        self.name = name
        self.rssi = rssi
        self.band = band
    }
}

/// Bar chart visualizing connected Wi-Fi clients' RSSI signal quality, supporting both
/// quality-tier histogram distribution and per-client strength comparison.
struct SignalHistogramChart: View {
    enum DisplayMode: String, CaseIterable, Identifiable, Sendable {
        case distribution = "Tiers"
        case perClient = "Clients"

        var id: String { rawValue }
    }

    @Environment(\.colorScheme) private var colorScheme
    @State private var mode: DisplayMode

    let title: String
    var subtitle: String?
    let clients: [SignalClientSample]
    let showsModeToggle: Bool

    init(
        title: String = "Wi-Fi Signal Quality",
        subtitle: String? = "Connected client RSSI distribution",
        clients: [SignalClientSample],
        initialMode: DisplayMode = .distribution,
        showsModeToggle: Bool = true
    ) {
        self.title = title
        self.subtitle = subtitle
        self.clients = clients
        self._mode = State(initialValue: initialMode)
        self.showsModeToggle = showsModeToggle
    }

    private struct QualityBucket: Identifiable, Sendable {
        let quality: SignalQuality
        let count: Int
        var id: String { quality.id }
    }

    private var buckets: [QualityBucket] {
        SignalQuality.allCases.map { tier in
            QualityBucket(
                quality: tier,
                count: clients.count(where: { $0.quality == tier })
            )
        }
    }

    private var sortedClients: [SignalClientSample] {
        Array(clients.sorted { $0.rssi > $1.rssi }.prefix(10))
    }

    private var averageRSSI: Int? {
        guard !clients.isEmpty else { return nil }
        let sum = clients.reduce(0) { $0 + $1.rssi }
        return Int((Double(sum) / Double(clients.count)).rounded())
    }

    private var maxBucketCount: Int {
        max(buckets.map(\.count).max() ?? 1, 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            header

            if clients.isEmpty {
                emptyPlaceholder
            } else {
                if showsModeToggle && clients.count >= 2 {
                    Picker("View Mode", selection: $mode) {
                        ForEach(DisplayMode.allCases) { option in
                            Text(option.rawValue).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: mode) { _, _ in
                        Haptics.selection()
                    }
                }

                switch mode {
                case .distribution:
                    distributionChart
                case .perClient:
                    perClientChart
                }
            }
        }
        .routerCard(padding: CalixTheme.Spacing.lg, cornerRadius: CalixTheme.Radius.lg)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: CalixTheme.Spacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(CalixTheme.Typography.sectionTitle)
                    .foregroundStyle(CalixTheme.Colors.textPrimary)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(CalixTheme.Typography.caption)
                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                }
            }

            Spacer(minLength: CalixTheme.Spacing.xs)

            if let avg = averageRSSI {
                VStack(alignment: .trailing, spacing: 3) {
                    SignalStrengthBadge(rssi: avg, style: .compact)
                    Text("Avg · \(clients.count) client\(clients.count == 1 ? "" : "s")")
                        .font(CalixTheme.Typography.badge)
                        .foregroundStyle(CalixTheme.Colors.textTertiary)
                }
            }
        }
    }

    private var distributionChart: some View {
        Chart(buckets) { bucket in
            BarMark(
                x: .value("Quality", bucket.quality.label),
                y: .value("Clients", bucket.count)
            )
            .foregroundStyle(bucket.quality.color.gradient)
            .cornerRadius(8)
            .annotation(position: .top, alignment: .center, spacing: 4) {
                Text("\(bucket.count)")
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(bucket.count > 0 ? bucket.quality.color : CalixTheme.Colors.textTertiary)
            }
            .accessibilityLabel("\(bucket.quality.label) signal, \(bucket.quality.shortRange)")
            .accessibilityValue("\(bucket.count) client\(bucket.count == 1 ? "" : "s")")
        }
        .chartYScale(domain: 0...(maxBucketCount + 1))
        .chartXAxis {
            AxisMarks { value in
                AxisValueLabel {
                    if let label = value.as(String.self) {
                        Text(label)
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textPrimary)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.6, dash: [3, 4]))
                    .foregroundStyle(CalixTheme.Colors.cardBorder.opacity(0.75))
                AxisValueLabel {
                    if let count = value.as(Int.self) {
                        Text("\(count)")
                            .font(CalixTheme.Typography.monoCaption)
                            .foregroundStyle(CalixTheme.Colors.textTertiary)
                    }
                }
            }
        }
        .frame(minHeight: 148, maxHeight: 200)
    }

    private var perClientChart: some View {
        let minH = max(130, CGFloat(sortedClients.count) * 34)
        let maxH = max(210, CGFloat(sortedClients.count) * 44)

        return Chart(sortedClients) { client in
            BarMark(
                x: .value("Signal Score", client.normalizedStrength),
                y: .value("Client", client.name)
            )
            .foregroundStyle(client.quality.color.gradient)
            .cornerRadius(6)
            .annotation(position: .trailing, alignment: .leading, spacing: 5) {
                Text("\(client.rssi) dBm")
                    .font(CalixTheme.Typography.monoCaption)
                    .monospacedDigit()
                    .foregroundStyle(client.quality.color)
            }
            .accessibilityLabel(client.name)
            .accessibilityValue("\(client.rssi) dBm, \(client.quality.label) signal")
        }
        .chartXScale(domain: 0...122)
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks { value in
                AxisValueLabel {
                    if let name = value.as(String.self) {
                        Text(name)
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textPrimary)
                            .lineLimit(1)
                    }
                }
            }
        }
        .frame(minHeight: minH, maxHeight: maxH)
    }

    private var emptyPlaceholder: some View {
        VStack(spacing: CalixTheme.Spacing.sm) {
            Image(systemName: "antenna.radiowaves.left.and.right.slash")
                .font(.title3)
                .foregroundStyle(CalixTheme.Colors.textTertiary)
            Text("No active Wi-Fi clients to chart")
                .font(CalixTheme.Typography.caption)
                .foregroundStyle(CalixTheme.Colors.textSecondary)
        }
        .frame(maxWidth: .infinity, minHeight: 112)
        .background(
            CalixTheme.Colors.cardSurfaceElevated.opacity(0.6),
            in: RoundedRectangle(cornerRadius: CalixTheme.Radius.md, style: .continuous)
        )
    }
}
