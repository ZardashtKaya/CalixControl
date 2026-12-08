import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Ping & Traceroute Diagnostics

struct PingTracerouteView: View {
    private enum DiagnosticTool: String, CaseIterable, Identifiable {
        case ping = "Ping"
        case traceroute = "Traceroute"
        var id: String { rawValue }
    }

    private enum LatencyProbeTarget: String, CaseIterable, Identifiable {
        case gateway = "Gateway LAN"
        case internet = "Internet WAN"
        var id: String { rawValue }
    }

    private enum IPVersionOption: String, CaseIterable, Identifiable {
        case ipv4 = "ipv4"
        case ipv6 = "ipv6"
        var id: String { rawValue }
        var label: String { self == .ipv4 ? "IPv4" : "IPv6" }
    }

    private struct TargetPreset: Identifiable {
        let label: String
        let host: String
        let icon: String
        var id: String { host }
    }

    @Environment(RouterStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedTool: DiagnosticTool = .ping
    @State private var targetHost: String = "1.1.1.1"
    @State private var ipVersion: IPVersionOption = .ipv4
    @State private var packetSize: Int = 32
    @State private var traceMode: TracerouteMode = .icmp
    @State private var reverseDNS: Bool = true
    @State private var selectedLatencyProbe: LatencyProbeTarget = .gateway
    @State private var startedMonitoringHere = false

    private let packetPresets = [32, 64, 512, 1472]

    private var targetPresets: [TargetPreset] {
        var list = [
            TargetPreset(label: "1.1.1.1", host: "1.1.1.1", icon: "bolt.shield"),
            TargetPreset(label: "8.8.8.8", host: "8.8.8.8", icon: "globe"),
            TargetPreset(label: "google.com", host: "google.com", icon: "network"),
            TargetPreset(label: "9.9.9.9", host: "9.9.9.9", icon: "checkmark.shield")
        ]
        let trimmedGateway = store.host.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedGateway.isEmpty && !list.contains(where: { $0.host == trimmedGateway }) {
            list.append(TargetPreset(label: "Gateway", host: trimmedGateway, icon: "wifi.router"))
        }
        return list
    }

    private var trimmedTarget: String {
        targetHost.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: CalixTheme.Spacing.lg) {
                if let err = store.errorMessage {
                    ErrorBanner(
                        message: err,
                        title: "Diagnostic Error",
                        onDismiss: { store.clearError() }
                    )
                }

                toolModePicker
                targetConfigurationCard
                activeDiagnosticResultsCard
                liveLatencyTelemetrySection
            }
            .padding(.horizontal, CalixTheme.Spacing.lg)
            .padding(.vertical, CalixTheme.Spacing.md)
        }
        .routerCanvasBackground()
        .navigationTitle("Ping & Traceroute")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if !store.isMonitoringLatency {
                startedMonitoringHere = true
                store.startLatencyMonitoring(interval: .seconds(2), includeInternetProbe: true)
            }
        }
        .onDisappear {
            if startedMonitoringHere {
                store.stopLatencyMonitoring()
                startedMonitoringHere = false
            }
        }
    }

    // MARK: Tool Picker

    private var toolModePicker: some View {
        Picker("Diagnostic Mode", selection: $selectedTool) {
            ForEach(DiagnosticTool.allCases) { tool in
                Text(tool.rawValue).tag(tool)
            }
        }
        .pickerStyle(.segmented)
        .onChange(of: selectedTool) { _, _ in
            Haptics.selection()
        }
    }

    // MARK: Target & Options Card

    private var targetConfigurationCard: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                selectedTool == .ping ? "Router Ping Target" : "Router Traceroute Target",
                systemImage: selectedTool == .ping ? "waveform.path.ecg" : "point.topleft.down.to.point.bottomright.curvepath",
                subtitle: "Runs directly from your Calix gateway's WAN/LAN stack"
            )

            // Quick target chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: CalixTheme.Spacing.sm) {
                    ForEach(targetPresets) { preset in
                        let isSelected = trimmedTarget.caseInsensitiveCompare(preset.host) == .orderedSame
                        Button {
                            Haptics.selection()
                            targetHost = preset.host
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: preset.icon)
                                    .font(.caption.weight(.semibold))
                                Text(preset.label)
                                    .font(CalixTheme.Typography.caption)
                            }
                            .foregroundStyle(isSelected ? .white : CalixTheme.Colors.textPrimary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(
                                isSelected
                                    ? AnyShapeStyle(CalixTheme.Colors.accent)
                                    : AnyShapeStyle(CalixTheme.Colors.cardSurfaceElevated),
                                in: Capsule()
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(
                                        isSelected
                                            ? CalixTheme.Colors.accent
                                            : CalixTheme.Colors.cardBorder.opacity(0.75),
                                        lineWidth: 0.8
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Host / IP input field
            HStack(spacing: CalixTheme.Spacing.sm) {
                Image(systemName: "magnifyingglass")
                    .font(.subheadline)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)

                TextField("Hostname or IP address", text: $targetHost)
                    .font(CalixTheme.Typography.mono)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .onSubmit {
                        runActiveDiagnostic()
                    }

                if !targetHost.isEmpty {
                    Button {
                        Haptics.soft()
                        targetHost = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(CalixTheme.Colors.textTertiary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear target host")
                }
            }
            .padding(.horizontal, CalixTheme.Spacing.md)
            .padding(.vertical, 10)
            .background(
                CalixTheme.Colors.cardSurfaceElevated,
                in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
                    .strokeBorder(CalixTheme.Colors.cardBorder.opacity(0.75), lineWidth: 0.75)
            )

            // IP Version Picker
            HStack {
                Label("IP Protocol", systemImage: "network")
                    .font(CalixTheme.Typography.cardTitle)
                    .foregroundStyle(CalixTheme.Colors.textPrimary)
                Spacer()
                Picker("IP Version", selection: $ipVersion) {
                    ForEach(IPVersionOption.allCases) { ver in
                        Text(ver.label).tag(ver)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 148)
                .onChange(of: ipVersion) { _, _ in
                    Haptics.selection()
                }
            }

            Divider().overlay(CalixTheme.Colors.cardBorder.opacity(0.5))

            if selectedTool == .ping {
                pingParameterControls
            } else {
                tracerouteParameterControls
            }

            actionButtons
        }
        .routerCard()
    }

    private var pingParameterControls: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.sm) {
            HStack {
                Label("Packet Size", systemImage: "shippingbox")
                    .font(CalixTheme.Typography.cardTitle)
                    .foregroundStyle(CalixTheme.Colors.textPrimary)
                Spacer()
                Stepper(
                    "\(packetSize) bytes",
                    value: $packetSize,
                    in: 32...1472,
                    step: 32
                )
                .font(CalixTheme.Typography.mono)
                .monospacedDigit()
                .onChange(of: packetSize) { _, _ in
                    Haptics.rigid()
                }
            }

            HStack(spacing: CalixTheme.Spacing.xs) {
                ForEach(packetPresets, id: \.self) { size in
                    let active = packetSize == size
                    Button {
                        Haptics.selection()
                        packetSize = size
                    } label: {
                        Text("\(size) B")
                            .font(CalixTheme.Typography.monoCaption)
                            .foregroundStyle(active ? CalixTheme.Colors.accent : CalixTheme.Colors.textSecondary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(
                                active
                                    ? CalixTheme.Colors.accent.opacity(colorScheme == .dark ? 0.22 : 0.12)
                                    : CalixTheme.Colors.cardSurfaceElevated,
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Text("32–1472 B")
                    .font(CalixTheme.Typography.badge)
                    .foregroundStyle(CalixTheme.Colors.textTertiary)
            }
        }
    }

    private var tracerouteParameterControls: some View {
        VStack(spacing: CalixTheme.Spacing.md) {
            HStack {
                Label("Probe Mode", systemImage: "arrow.triangle.branch")
                    .font(CalixTheme.Typography.cardTitle)
                    .foregroundStyle(CalixTheme.Colors.textPrimary)
                Spacer()
                Picker("Probe Mode", selection: $traceMode) {
                    ForEach(TracerouteMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 148)
                .onChange(of: traceMode) { _, _ in
                    Haptics.selection()
                }
            }

            Toggle(isOn: $reverseDNS) {
                Label("Reverse DNS Lookup", systemImage: "text.magnifyingglass")
                    .font(CalixTheme.Typography.cardTitle)
            }
            .tint(CalixTheme.Colors.accent)
            .onChange(of: reverseDNS) { _, _ in
                Haptics.light()
            }
        }
    }

    private var actionButtons: some View {
        HStack(spacing: CalixTheme.Spacing.sm) {
            if selectedTool == .ping {
                Button {
                    runActiveDiagnostic()
                } label: {
                    HStack(spacing: CalixTheme.Spacing.sm) {
                        if store.isPinging {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.white)
                        } else {
                            Image(systemName: "play.fill")
                        }
                        Text(store.isPinging ? "Pinging via Router…" : "Run Router Ping")
                            .font(.subheadline.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(CalixTheme.Colors.accent)
                .disabled(store.isPinging || trimmedTarget.isEmpty)
            } else {
                Button {
                    runActiveDiagnostic()
                } label: {
                    HStack(spacing: CalixTheme.Spacing.sm) {
                        if store.isTracingRoute {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.white)
                        } else {
                            Image(systemName: "play.fill")
                        }
                        Text(store.isTracingRoute ? "Tracing Hops…" : "Start Traceroute")
                            .font(.subheadline.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(CalixTheme.Colors.accent)
                .disabled(store.isTracingRoute || trimmedTarget.isEmpty)

                if store.isTracingRoute {
                    Button(role: .destructive) {
                        Haptics.warning()
                        Task { await store.cancelTraceroute() }
                    } label: {
                        Label("Stop", systemImage: "stop.fill")
                            .font(.subheadline.weight(.semibold))
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.bordered)
                    .tint(CalixTheme.Colors.critical)
                }
            }
        }
    }

    private func runActiveDiagnostic() {
        guard !trimmedTarget.isEmpty else { return }
        Haptics.medium()
        let host = trimmedTarget
        let ver = ipVersion.rawValue
        if selectedTool == .ping {
            let size = packetSize
            Task { await store.runPing(host: host, version: ver, packetSize: size) }
        } else {
            let mode = traceMode
            let rdns = reverseDNS
            Task { await store.runTraceroute(host: host, mode: mode, reverseDNS: rdns, version: ver) }
        }
    }

    // MARK: Diagnostic Results Card

    @ViewBuilder
    private var activeDiagnosticResultsCard: some View {
        if selectedTool == .ping {
            pingResultsCard
        } else {
            tracerouteResultsCard
        }
    }

    private var pingResultsCard: some View {
        let result = store.pingResult
        let statusTuple: (String, Color, Bool) = {
            if store.isPinging || (result?.isRunning ?? false) {
                return ("RUNNING", CalixTheme.Colors.accent, true)
            } else if result?.isComplete ?? false {
                return ("COMPLETE", CalixTheme.Colors.healthy, false)
            } else if !store.pingOutput.isEmpty {
                return ("OUTPUT", CalixTheme.Colors.textSecondary, false)
            }
            return ("IDLE", CalixTheme.Colors.textTertiary, false)
        }()

        return VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader("Ping Result", systemImage: "terminal") {
                HStack(spacing: CalixTheme.Spacing.sm) {
                    statusPill(label: statusTuple.0, color: statusTuple.1, pulse: statusTuple.2)

                    if !store.pingOutput.isEmpty {
                        Button {
                            copyToClipboard(store.pingOutput, toast: "Ping output copied.")
                        } label: {
                            Image(systemName: "doc.on.doc")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        .accessibilityLabel("Copy ping output")
                    }
                }
            }

            if let stat = result?.statistic, stat.sent > 0 {
                let lossValue = Double(stat.loss.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces)) ?? 0
                let lossColor: Color = lossValue == 0
                    ? CalixTheme.Colors.healthy
                    : (lossValue < 25 ? CalixTheme.Colors.warning : CalixTheme.Colors.critical)

                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: CalixTheme.Spacing.sm),
                        GridItem(.flexible(), spacing: CalixTheme.Spacing.sm)
                    ],
                    spacing: CalixTheme.Spacing.sm
                ) {
                    diagnosticStatTile(
                        label: "PACKETS",
                        value: "\(stat.receive)/\(stat.sent)",
                        detail: "Received / Sent",
                        tint: stat.receive == stat.sent ? CalixTheme.Colors.healthy : CalixTheme.Colors.warning
                    )
                    diagnosticStatTile(
                        label: "PACKET LOSS",
                        value: stat.loss,
                        detail: lossValue == 0 ? "Zero loss" : "Drops detected",
                        tint: lossColor
                    )
                    diagnosticStatTile(
                        label: "AVG RTT",
                        value: "\(TelemetryFormatter.latencyMs(stat.avg)) ms",
                        detail: "Min \(TelemetryFormatter.latencyMs(stat.min)) ms",
                        tint: TelemetryFormatter.latencyColor(stat.avg)
                    )
                    diagnosticStatTile(
                        label: "MAX RTT",
                        value: "\(TelemetryFormatter.latencyMs(stat.max)) ms",
                        detail: result?.packetSize.map { "\($0) B payload" } ?? "\(packetSize) B payload",
                        tint: TelemetryFormatter.latencyColor(stat.max)
                    )
                }
            }

            if store.pingOutput.isEmpty && result == nil {
                Text("Select a preset or enter a host above and tap Run Router Ping to test reachability from the gateway.")
                    .font(CalixTheme.Typography.cardSubtitle)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(CalixTheme.Spacing.md)
                    .background(
                        CalixTheme.Colors.cardSurfaceElevated,
                        in: RoundedRectangle(cornerRadius: CalixTheme.Radius.md, style: .continuous)
                    )
            } else {
                terminalBox(text: store.pingOutput.isEmpty ? (result?.formattedOutput ?? "") : store.pingOutput)
            }
        }
        .routerCard()
    }

    private var tracerouteResultsCard: some View {
        let result = store.tracerouteResult
        let hops = result?.trace ?? []
        let statusTuple: (String, Color, Bool) = {
            if store.isTracingRoute || (result?.isRunning ?? false) {
                return ("TRACING", CalixTheme.Colors.accent, true)
            } else if !hops.isEmpty || !store.tracerouteOutput.isEmpty {
                return ("COMPLETE", CalixTheme.Colors.healthy, false)
            }
            return ("IDLE", CalixTheme.Colors.textTertiary, false)
        }()

        return VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "Traceroute Hops",
                systemImage: "point.topleft.down.to.point.bottomright.curvepath",
                subtitle: hops.isEmpty ? nil : "\(hops.count) hop\(hops.count == 1 ? "" : "s") discovered"
            ) {
                HStack(spacing: CalixTheme.Spacing.sm) {
                    statusPill(label: statusTuple.0, color: statusTuple.1, pulse: statusTuple.2)

                    if !store.tracerouteOutput.isEmpty {
                        Button {
                            copyToClipboard(store.tracerouteOutput, toast: "Traceroute copied.")
                        } label: {
                            Image(systemName: "doc.on.doc")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        .accessibilityLabel("Copy traceroute output")
                    }
                }
            }

            if let msg1 = result?.msg1, !msg1.isEmpty {
                Text([msg1, result?.msg2].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(CalixTheme.Typography.monoCaption)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
            }

            if !hops.isEmpty {
                VStack(spacing: CalixTheme.Spacing.xs) {
                    ForEach(Array(hops.enumerated()), id: \.offset) { index, hopLine in
                        let isTimeout = hopLine.contains("* * *") || hopLine.trimmingCharacters(in: .whitespaces).hasSuffix("*")
                        HStack(alignment: .top, spacing: CalixTheme.Spacing.sm) {
                            Text("\(index + 1)")
                                .font(CalixTheme.Typography.badge)
                                .monospacedDigit()
                                .foregroundStyle(isTimeout ? CalixTheme.Colors.warning : CalixTheme.Colors.accent)
                                .frame(width: 24, height: 22)
                                .background(
                                    (isTimeout ? CalixTheme.Colors.warning : CalixTheme.Colors.accent)
                                        .opacity(colorScheme == .dark ? 0.18 : 0.12),
                                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                                )

                            Text(hopLine)
                                .font(CalixTheme.Typography.monoCaption)
                                .foregroundStyle(isTimeout ? CalixTheme.Colors.textTertiary : CalixTheme.Colors.textPrimary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                        }
                        .padding(.horizontal, CalixTheme.Spacing.sm)
                        .padding(.vertical, CalixTheme.Spacing.xs)
                        .background(
                            CalixTheme.Colors.cardSurfaceElevated.opacity(colorScheme == .dark ? 0.72 : 0.85),
                            in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
                        )
                    }
                }
            } else if !store.tracerouteOutput.isEmpty {
                terminalBox(text: store.tracerouteOutput)
            } else {
                Text("Start a traceroute to inspect every network hop from your Calix gateway to the target host.")
                    .font(CalixTheme.Typography.cardSubtitle)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(CalixTheme.Spacing.md)
                    .background(
                        CalixTheme.Colors.cardSurfaceElevated,
                        in: RoundedRectangle(cornerRadius: CalixTheme.Radius.md, style: .continuous)
                    )
            }
        }
        .routerCard()
    }

    // MARK: Live LANSpeedMonitor Sparkline Section

    private var liveLatencyTelemetrySection: some View {
        let samples = selectedLatencyProbe == .gateway
            ? store.gatewayLatencySamples
            : store.internetLatencySamples
        let summary = store.latencySummary

        return VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "Live RTT Telemetry",
                systemImage: "waveform.path.ecg.rectangle",
                subtitle: "Real-time HTTP round-trip monitor from this device"
            ) {
                HStack(spacing: CalixTheme.Spacing.xs) {
                    Button {
                        Haptics.light()
                        Task { await store.measureLatencyNow(includeInternetProbe: true) }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .accessibilityLabel("Sample latency now")

                    Button {
                        Haptics.selection()
                        if store.isMonitoringLatency {
                            store.stopLatencyMonitoring()
                            startedMonitoringHere = false
                        } else {
                            startedMonitoringHere = true
                            store.startLatencyMonitoring(interval: .seconds(2), includeInternetProbe: true)
                        }
                    } label: {
                        Label(
                            store.isMonitoringLatency ? "Pause" : "Live",
                            systemImage: store.isMonitoringLatency ? "pause.fill" : "play.fill"
                        )
                        .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(store.isMonitoringLatency ? CalixTheme.Colors.healthy : CalixTheme.Colors.accent)
                    .controlSize(.mini)
                }
            }

            Picker("Latency Probe", selection: $selectedLatencyProbe) {
                ForEach(LatencyProbeTarget.allCases) { target in
                    Text(target.rawValue).tag(target)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: selectedLatencyProbe) { _, _ in
                Haptics.selection()
            }

            LatencySparklineChart(
                title: selectedLatencyProbe == .gateway ? "Gateway LAN RTT" : "Internet WAN RTT",
                subtitle: selectedLatencyProbe == .gateway
                    ? "Local probe to \(store.host)"
                    : "Public HTTPS probe to 1.1.1.1",
                samples: samples,
                isLive: store.isMonitoringLatency
            )

            // Dual-probe comparison bar
            HStack(spacing: CalixTheme.Spacing.sm) {
                diagnosticStatTile(
                    label: "LAN AVG",
                    value: summary.avgGatewayMs.map { "\(TelemetryFormatter.latencyMs($0)) ms" } ?? "—",
                    detail: "Loss \(String(format: "%.0f%%", summary.gatewayLossPercent))",
                    tint: summary.avgGatewayMs.map(TelemetryFormatter.latencyColor) ?? .secondary
                )
                diagnosticStatTile(
                    label: "WAN AVG",
                    value: summary.avgInternetMs.map { "\(TelemetryFormatter.latencyMs($0)) ms" } ?? "—",
                    detail: "\(summary.sampleCount) samples",
                    tint: summary.avgInternetMs.map(TelemetryFormatter.latencyColor) ?? .secondary
                )
            }
        }
    }

    // MARK: Shared Subviews

    private func diagnosticStatTile(label: String, value: String, detail: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .tracking(0.5)
                .foregroundStyle(CalixTheme.Colors.textTertiary)
            Text(value)
                .font(CalixTheme.Typography.metricCompact)
                .monospacedDigit()
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(detail)
                .font(CalixTheme.Typography.caption)
                .foregroundStyle(CalixTheme.Colors.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(CalixTheme.Spacing.md)
        .background(
            CalixTheme.Colors.cardSurfaceElevated.opacity(colorScheme == .dark ? 0.72 : 0.9),
            in: RoundedRectangle(cornerRadius: CalixTheme.Radius.md, style: .continuous)
        )
    }

    private func statusPill(label: String, color: Color, pulse: Bool) -> some View {
        HStack(spacing: 5) {
            StatusPulseDot(color: color, size: 6, animate: pulse)
            Text(label)
                .font(CalixTheme.Typography.badge)
                .tracking(0.5)
                .foregroundStyle(color)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(color.opacity(colorScheme == .dark ? 0.18 : 0.12), in: Capsule())
    }

    private func terminalBox(text: String) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Text(text)
                .font(CalixTheme.Typography.monoCaption)
                .foregroundStyle(colorScheme == .dark ? Color(red: 0.85, green: 0.94, blue: 1.0) : CalixTheme.Colors.textPrimary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(CalixTheme.Spacing.md)
        .background(
            (colorScheme == .dark ? Color(red: 0.04, green: 0.06, blue: 0.11) : CalixTheme.Colors.cardSurfaceElevated),
            in: RoundedRectangle(cornerRadius: CalixTheme.Radius.md, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: CalixTheme.Radius.md, style: .continuous)
                .strokeBorder(CalixTheme.Colors.cardBorder.opacity(0.8), lineWidth: 0.75)
        )
    }

    private func copyToClipboard(_ text: String, toast: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = text
        #endif
        Haptics.success()
        store.showToast(toast)
    }
}

// MARK: - Unified Logs Hub

struct LogsHubView: View {
    private enum LogCategory: String, CaseIterable, Identifiable {
        case system = "System"
        case firewall = "Firewall"
        case webActivity = "Web Activity"
        case igmp = "IGMP"
        case devices = "Device Logs"

        var id: String { rawValue }

        var systemImage: String {
            switch self {
            case .system: return "doc.text.magnifyingglass"
            case .firewall: return "flame.fill"
            case .webActivity: return "globe"
            case .igmp: return "dot.radiowaves.left.and.right"
            case .devices: return "desktopcomputer"
            }
        }
    }

    private enum DeviceLogFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case clients = "Clients"
        case nat = "NAT Sessions"
        case events = "Syslog"
        var id: String { rawValue }
    }

    private struct SynthesizedDeviceLogRow: Identifiable, Hashable {
        let id: String
        let categoryTag: String
        let tint: Color
        let timestamp: String
        let title: String
        let detail: String
        let searchableText: String
        let copyText: String
    }

    @Environment(RouterStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedCategory: LogCategory = .system
    @State private var deviceSubFilter: DeviceLogFilter = .all
    @State private var searchText: String = ""
    @State private var showClearFirewallConfirm = false
    @State private var showClearIGMPConfirm = false
    @State private var exportedSystemLog: RouterExportFile?
    @State private var exportedIGMPLog: RouterExportFile?
    @State private var isExportingLog = false

    private var normalizedQuery: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    // MARK: Filtered Data Sources

    private var filteredSystemLogs: [SystemLogEntry] {
        let all = store.systemLogs?.entries ?? []
        guard !normalizedQuery.isEmpty else { return all }
        return all.filter { entry in
            entry.message.lowercased().contains(normalizedQuery)
                || entry.system.lowercased().contains(normalizedQuery)
                || entry.date.lowercased().contains(normalizedQuery)
                || entry.time.lowercased().contains(normalizedQuery)
        }
    }

    private var filteredFirewallLogs: [FirewallLogEntry] {
        let all = store.firewallLogs
        guard !normalizedQuery.isEmpty else { return all }
        return all.filter { entry in
            entry.details.lowercased().contains(normalizedQuery)
                || entry.timestamp.lowercased().contains(normalizedQuery)
                || (entry.sourceIP?.lowercased().contains(normalizedQuery) ?? false)
                || (entry.destinationIP?.lowercased().contains(normalizedQuery) ?? false)
                || (entry.protocolName?.lowercased().contains(normalizedQuery) ?? false)
        }
    }

    private var filteredWebLogs: [WebActivityLogEntry] {
        let all = store.webActivityLogs?.entries ?? []
        guard !normalizedQuery.isEmpty else { return all }
        return all.filter { entry in
            entry.website.lowercased().contains(normalizedQuery)
                || entry.ipAddress.lowercased().contains(normalizedQuery)
                || entry.date.lowercased().contains(normalizedQuery)
                || entry.time.lowercased().contains(normalizedQuery)
        }
    }

    private var filteredIGMPLogs: [IGMPLogEntry] {
        let all = store.igmpLogs
        guard !normalizedQuery.isEmpty else { return all }
        return all.filter { entry in
            entry.grpIp.lowercased().contains(normalizedQuery)
                || entry.srcIp.lowercased().contains(normalizedQuery)
                || entry.event.lowercased().contains(normalizedQuery)
                || entry.dev.lowercased().contains(normalizedQuery)
                || entry.time.lowercased().contains(normalizedQuery)
        }
    }

    private var allDeviceLogRows: [SynthesizedDeviceLogRow] {
        var rows: [SynthesizedDeviceLogRow] = []

        let deviceNameByIP: [String: String] = Dictionary(
            store.devices.map { ($0.ipAddress, $0.displayName) },
            uniquingKeysWith: { first, _ in first }
        )

        if deviceSubFilter == .all || deviceSubFilter == .clients {
            for wifi in store.associatedWiFi {
                let name = (wifi.name?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
                    ?? deviceNameByIP[wifi.ip]
                    ?? wifi.ip
                var parts: [String] = [
                    "SSID=\(wifi.ssid)",
                    "IP=\(wifi.ip)",
                    "MAC=\(wifi.mac.uppercased())"
                ]
                if let rssi = wifi.sigStrength { parts.append("RSSI=\(rssi)dBm") }
                if let ds = wifi.dsDataRate { parts.append("DS=\(ds)Mbps") }
                if let retries = wifi.txRetries { parts.append("TX_RETRY=\(retries)") }
                if let up = wifi.uptime { parts.append("UP=\(formatUptime(up))") }
                let line = parts.joined(separator: "  ")
                rows.append(
                    SynthesizedDeviceLogRow(
                        id: "wifi-\(wifi.id)",
                        categoryTag: "WIFI PHY",
                        tint: CalixTheme.Colors.band5GHz,
                        timestamp: wifi.protocol ?? "WLAN",
                        title: name,
                        detail: line,
                        searchableText: "\(name) \(line) wifi phy".lowercased(),
                        copyText: "[WIFI PHY] \(name) — \(line)"
                    )
                )
            }

            for dev in store.devices {
                let stateLabel = dev.isOnline ? "ONLINE" : "OFFLINE"
                let src = dev.addressSource ?? "DHCP"
                let line = "STATE=\(stateLabel)  IP=\(dev.ipAddress)  MAC=\(dev.macAddress.uppercased())  IF=\(dev.interfaceType)  SRC=\(src)"
                rows.append(
                    SynthesizedDeviceLogRow(
                        id: "dev-\(dev.id)",
                        categoryTag: dev.isOnline ? "CLIENT UP" : "CLIENT IDLE",
                        tint: dev.isOnline ? CalixTheme.Colors.healthy : CalixTheme.Colors.textSecondary,
                        timestamp: dev.interfaceType,
                        title: dev.displayName,
                        detail: line,
                        searchableText: "\(dev.displayName) \(line)".lowercased(),
                        copyText: "[\(stateLabel)] \(dev.displayName) — \(line)"
                    )
                )
            }
        }

        if deviceSubFilter == .all || deviceSubFilter == .nat {
            for entry in store.natTable.prefix(80) {
                let hostLabel = deviceNameByIP[entry.sourceIP] ?? entry.sourceIP
                let stateTag = entry.state.map { " [\($0)]" } ?? ""
                let line = "\(entry.protocolName)\(stateTag) \(entry.sourceIP):\(entry.sourcePort) → \(entry.destinationIP):\(entry.destinationPort)  TTL=\(entry.timeoutSeconds)s"
                rows.append(
                    SynthesizedDeviceLogRow(
                        id: "nat-\(entry.id)",
                        categoryTag: "NAT FLOW",
                        tint: CalixTheme.Colors.bandEthernet,
                        timestamp: entry.protocolName,
                        title: hostLabel,
                        detail: line,
                        searchableText: "\(hostLabel) \(line) nat".lowercased(),
                        copyText: "[NAT] \(hostLabel) — \(line)"
                    )
                )
            }
        }

        if deviceSubFilter == .all || deviceSubFilter == .events {
            let keywords = ["dhcp", "wl", "wifi", "sta", "assoc", "deauth", "arp", "eth", "link", "host", "lease", "lan", "client", "mac"]
            let matchingSys = (store.systemLogs?.entries ?? []).filter { entry in
                let hay = "\(entry.system) \(entry.message)".lowercased()
                return keywords.contains(where: { hay.contains($0) })
            }
            for entry in matchingSys {
                rows.append(
                    SynthesizedDeviceLogRow(
                        id: "sysev-\(entry.id)",
                        categoryTag: "SYSLOG",
                        tint: CalixTheme.Colors.warning,
                        timestamp: "\(entry.date) \(entry.time)",
                        title: entry.system,
                        detail: entry.message,
                        searchableText: "\(entry.date) \(entry.time) \(entry.system) \(entry.message)".lowercased(),
                        copyText: "[\(entry.date) \(entry.time)] [\(entry.system)] \(entry.message)"
                    )
                )
            }
        }

        guard !normalizedQuery.isEmpty else { return rows }
        return rows.filter { $0.searchableText.contains(normalizedQuery) }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: CalixTheme.Spacing.md) {
                if let err = store.errorMessage {
                    ErrorBanner(
                        message: err,
                        title: "Log Fetch Error",
                        onRetry: { Task { await refreshLogs() } },
                        onDismiss: { store.clearError() }
                    )
                }

                categoryTabBar
                categoryControlsCard
                logEntriesSection
            }
            .padding(.horizontal, CalixTheme.Spacing.lg)
            .padding(.vertical, CalixTheme.Spacing.md)
        }
        .routerCanvasBackground()
        .navigationTitle("Logs Hub")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, prompt: "Search IP, MAC, domain, or message")
        .refreshable {
            await refreshLogs()
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    copyVisibleLogs()
                } label: {
                    Image(systemName: "doc.on.doc")
                }
                .disabled(currentVisibleCount == 0)
                .accessibilityLabel("Copy visible logs")

                Button {
                    Haptics.light()
                    Task { await refreshLogs() }
                } label: {
                    if store.isBusy {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .disabled(store.isBusy)
                .accessibilityLabel("Refresh logs")
            }
        }
        .task {
            await refreshLogs()
        }
        .confirmationDialog(
            "Clear Firewall Log?",
            isPresented: $showClearFirewallConfirm,
            titleVisibility: .visible
        ) {
            Button("Clear Firewall Log", role: .destructive) {
                Haptics.heavy()
                Task { await store.clearFirewallLogs() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This permanently clears all stored firewall event entries on the Calix gateway.")
        }
        .confirmationDialog(
            "Clear IGMP Multicast Log?",
            isPresented: $showClearIGMPConfirm,
            titleVisibility: .visible
        ) {
            Button("Clear IGMP Log", role: .destructive) {
                Haptics.heavy()
                Task { await store.clearIGMPLogs() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This permanently clears all multicast membership event entries on the gateway.")
        }
    }

    // MARK: Category Pill Bar

    private var categoryTabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: CalixTheme.Spacing.sm) {
                ForEach(LogCategory.allCases) { category in
                    let selected = selectedCategory == category
                    let count = badgeCount(for: category)
                    Button {
                        Haptics.selection()
                        selectedCategory = category
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: category.systemImage)
                                .font(.caption.weight(.semibold))
                            Text(category.rawValue)
                                .font(CalixTheme.Typography.caption)
                            if count > 0 {
                                Text("\(count)")
                                    .font(CalixTheme.Typography.badge)
                                    .monospacedDigit()
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(
                                        selected
                                            ? Color.white.opacity(0.24)
                                            : CalixTheme.Colors.accent.opacity(colorScheme == .dark ? 0.22 : 0.12),
                                        in: Capsule()
                                    )
                            }
                        }
                        .foregroundStyle(selected ? .white : CalixTheme.Colors.textPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            selected
                                ? AnyShapeStyle(CalixTheme.Colors.accent)
                                : AnyShapeStyle(CalixTheme.Colors.cardSurface),
                            in: Capsule()
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    selected ? CalixTheme.Colors.accent : CalixTheme.Colors.cardBorder.opacity(0.75),
                                    lineWidth: 0.85
                                )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }

    // MARK: Per-Category Controls

    @ViewBuilder
    private var categoryControlsCard: some View {
        switch selectedCategory {
        case .system:
            VStack(spacing: CalixTheme.Spacing.md) {
                Toggle(isOn: Binding(
                    get: { store.systemLogs?.saveOnReboot ?? false },
                    set: { newValue in
                        Haptics.light()
                        Task { await store.setSystemLogSaveOnReboot(newValue) }
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Persist System Logs Across Reboot")
                            .font(CalixTheme.Typography.cardTitle)
                        Text("Retains syslog buffer in flash across power cycles")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                    }
                }
                .tint(CalixTheme.Colors.accent)
                .disabled(store.isBusy)

                Divider().overlay(CalixTheme.Colors.cardBorder.opacity(0.5))

                HStack {
                    if let file = exportedSystemLog {
                        ShareLink(
                            item: file,
                            preview: SharePreview(file.filename, image: Image(systemName: "doc.text"))
                        ) {
                            Label("Share \(file.filename)", systemImage: "square.and.arrow.up")
                                .font(.footnote.weight(.semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(CalixTheme.Colors.healthy)
                        .controlSize(.small)
                    } else {
                        Button {
                            Haptics.light()
                            Task {
                                isExportingLog = true
                                exportedSystemLog = await store.exportSystemLog()
                                isExportingLog = false
                            }
                        } label: {
                            HStack(spacing: 6) {
                                if isExportingLog {
                                    ProgressView().controlSize(.mini)
                                } else {
                                    Image(systemName: "arrow.down.doc")
                                }
                                Text("Export syslog.conf")
                                    .font(.footnote.weight(.semibold))
                            }
                        }
                        .buttonStyle(.bordered)
                        .tint(CalixTheme.Colors.accent)
                        .controlSize(.small)
                        .disabled(isExportingLog || store.isBusy)
                    }

                    Spacer()

                    Text("\(filteredSystemLogs.count) entries")
                        .font(CalixTheme.Typography.monoCaption)
                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                }
            }
            .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.md)

        case .firewall:
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Firewall Packet Filter Events")
                        .font(CalixTheme.Typography.cardTitle)
                    Text("\(filteredFirewallLogs.count) event\(filteredFirewallLogs.count == 1 ? "" : "s") shown")
                        .font(CalixTheme.Typography.caption)
                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                }

                Spacer()

                Button(role: .destructive) {
                    Haptics.warning()
                    showClearFirewallConfirm = true
                } label: {
                    Label("Clear Log", systemImage: "trash")
                        .font(.footnote.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .tint(CalixTheme.Colors.critical)
                .controlSize(.small)
                .disabled(store.firewallLogs.isEmpty || store.isBusy)
            }
            .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.md)

        case .webActivity:
            VStack(alignment: .leading, spacing: CalixTheme.Spacing.xs) {
                Toggle(isOn: Binding(
                    get: { store.webActivityLogs?.enabled ?? false },
                    set: { newValue in
                        Haptics.light()
                        Task { await store.setWebActivityLoggingEnabled(newValue) }
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Web Activity Logging")
                            .font(CalixTheme.Typography.cardTitle)
                        Text("Records LAN host HTTP/domain requests on the gateway")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                    }
                }
                .tint(CalixTheme.Colors.accent)
                .disabled(store.isBusy)
            }
            .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.md)

        case .igmp:
            HStack(spacing: CalixTheme.Spacing.sm) {
                if let file = exportedIGMPLog {
                    ShareLink(
                        item: file,
                        preview: SharePreview(file.filename, image: Image(systemName: "doc.text"))
                    ) {
                        Label("Share Export", systemImage: "square.and.arrow.up")
                            .font(.footnote.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(CalixTheme.Colors.healthy)
                    .controlSize(.small)
                } else {
                    Button {
                        Haptics.light()
                        Task {
                            isExportingLog = true
                            exportedIGMPLog = await store.exportIGMPLog()
                            isExportingLog = false
                        }
                    } label: {
                        HStack(spacing: 5) {
                            if isExportingLog {
                                ProgressView().controlSize(.mini)
                            } else {
                                Image(systemName: "arrow.down.doc")
                            }
                            Text("Export Log")
                                .font(.footnote.weight(.semibold))
                        }
                    }
                    .buttonStyle(.bordered)
                    .tint(CalixTheme.Colors.accent)
                    .controlSize(.small)
                    .disabled(isExportingLog || store.isBusy)
                }

                Spacer()

                Button(role: .destructive) {
                    Haptics.warning()
                    showClearIGMPConfirm = true
                } label: {
                    Label("Clear IGMP", systemImage: "trash")
                        .font(.footnote.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .tint(CalixTheme.Colors.critical)
                .controlSize(.small)
                .disabled(store.igmpLogs.isEmpty || store.isBusy)
            }
            .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.md)

        case .devices:
            VStack(alignment: .leading, spacing: CalixTheme.Spacing.sm) {
                Picker("Device Log Source", selection: $deviceSubFilter) {
                    ForEach(DeviceLogFilter.allCases) { filter in
                        Text(filter.rawValue).tag(filter)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: deviceSubFilter) { _, _ in
                    Haptics.selection()
                }

                Text("Live client association telemetry, NAT sessions, and device/DHCP syslog events.")
                    .font(CalixTheme.Typography.caption)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
            }
            .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.md)
        }
    }

    // MARK: Log Lists

    @ViewBuilder
    private var logEntriesSection: some View {
        switch selectedCategory {
        case .system:
            if filteredSystemLogs.isEmpty {
                EmptyStateCard(
                    title: normalizedQuery.isEmpty ? "No System Log Entries" : "No Matching System Logs",
                    message: normalizedQuery.isEmpty
                        ? "Pull down to refresh logs from your Calix gateway."
                        : "Try clearing or refining your search filter.",
                    systemImage: "doc.text",
                    actionTitle: normalizedQuery.isEmpty ? "Refresh Logs" : nil,
                    action: normalizedQuery.isEmpty ? { Task { await refreshLogs() } } : nil
                )
            } else {
                LazyVStack(spacing: CalixTheme.Spacing.sm) {
                    ForEach(filteredSystemLogs) { entry in
                        systemLogRow(entry)
                    }
                }
            }

        case .firewall:
            if filteredFirewallLogs.isEmpty {
                EmptyStateCard(
                    title: normalizedQuery.isEmpty ? "Firewall Log Empty" : "No Matching Firewall Events",
                    message: normalizedQuery.isEmpty
                        ? "No blocked packets or security log events are currently recorded."
                        : "No firewall events matched \"\(searchText)\".",
                    systemImage: "flame",
                    tint: CalixTheme.Colors.healthy
                )
            } else {
                LazyVStack(spacing: CalixTheme.Spacing.sm) {
                    ForEach(filteredFirewallLogs) { entry in
                        firewallLogRow(entry)
                    }
                }
            }

        case .webActivity:
            if filteredWebLogs.isEmpty {
                EmptyStateCard(
                    title: (store.webActivityLogs?.enabled ?? false) ? "No Web Activity Recorded" : "Web Activity Logging Off",
                    message: (store.webActivityLogs?.enabled ?? false)
                        ? "No matching web requests have been logged yet."
                        : "Enable Web Activity Logging above to capture LAN host requests.",
                    systemImage: "globe",
                    tint: CalixTheme.Colors.band5GHz
                )
            } else {
                LazyVStack(spacing: CalixTheme.Spacing.sm) {
                    ForEach(filteredWebLogs) { entry in
                        webLogRow(entry)
                    }
                }
            }

        case .igmp:
            if filteredIGMPLogs.isEmpty {
                EmptyStateCard(
                    title: normalizedQuery.isEmpty ? "No IGMP Multicast Events" : "No Matching IGMP Events",
                    message: normalizedQuery.isEmpty
                        ? "No multicast group joins, leaves, or queries have been logged."
                        : "No IGMP events matched \"\(searchText)\".",
                    systemImage: "dot.radiowaves.left.and.right",
                    tint: CalixTheme.Colors.bandEthernet
                )
            } else {
                LazyVStack(spacing: CalixTheme.Spacing.sm) {
                    ForEach(filteredIGMPLogs) { entry in
                        igmpLogRow(entry)
                    }
                }
            }

        case .devices:
            if allDeviceLogRows.isEmpty {
                EmptyStateCard(
                    title: "No Device Activity Entries",
                    message: normalizedQuery.isEmpty
                        ? "Refresh to load connected devices, Wi-Fi PHY stats, and NAT flows."
                        : "No device logs matched \"\(searchText)\".",
                    systemImage: "desktopcomputer",
                    actionTitle: normalizedQuery.isEmpty ? "Refresh Now" : nil,
                    action: normalizedQuery.isEmpty ? { Task { await refreshLogs() } } : nil
                )
            } else {
                LazyVStack(spacing: CalixTheme.Spacing.sm) {
                    ForEach(allDeviceLogRows) { row in
                        deviceLogRow(row)
                    }
                }
            }
        }
    }

    // MARK: Individual Log Row Cards

    private func systemLogRow(_ entry: SystemLogEntry) -> some View {
        let fullLine = "[\(entry.date) \(entry.time)] [\(entry.system)] \(entry.message)"
        return VStack(alignment: .leading, spacing: CalixTheme.Spacing.xs) {
            HStack(spacing: CalixTheme.Spacing.xs) {
                logTagPill(entry.system, tint: severityColor(for: entry.message))
                Spacer()
                Text("\(entry.date) · \(entry.time)")
                    .font(CalixTheme.Typography.monoCaption)
                    .foregroundStyle(CalixTheme.Colors.textTertiary)
            }

            Text(entry.message)
                .font(CalixTheme.Typography.monoCaption)
                .foregroundStyle(CalixTheme.Colors.textPrimary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.md)
        .contextMenu {
            Button {
                copyText(fullLine, toast: "Log entry copied.")
            } label: {
                Label("Copy Entry", systemImage: "doc.on.doc")
            }
        }
    }

    private func firewallLogRow(_ entry: FirewallLogEntry) -> some View {
        let fullLine = entry.timestamp.isEmpty ? entry.details : "[\(entry.timestamp)] \(entry.details)"
        let proto = entry.protocolName ?? "FW"
        let protoTint: Color = {
            switch proto.uppercased() {
            case "TCP": return CalixTheme.Colors.band5GHz
            case "UDP": return CalixTheme.Colors.band24GHz
            case "ICMP", "ICMPV6": return CalixTheme.Colors.warning
            default: return CalixTheme.Colors.critical
            }
        }()

        return VStack(alignment: .leading, spacing: CalixTheme.Spacing.xs) {
            HStack(spacing: CalixTheme.Spacing.xs) {
                logTagPill(proto, tint: protoTint)

                if let src = entry.sourceIP, let dst = entry.destinationIP {
                    let srcEndpoint = entry.sourcePort.map { "\(src):\($0)" } ?? src
                    let dstEndpoint = entry.destinationPort.map { "\(dst):\($0)" } ?? dst
                    Text("\(srcEndpoint) → \(dstEndpoint)")
                        .font(CalixTheme.Typography.monoCaption)
                        .foregroundStyle(CalixTheme.Colors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }

                Spacer()

                if !entry.timestamp.isEmpty {
                    Text(entry.timestamp)
                        .font(CalixTheme.Typography.monoCaption)
                        .foregroundStyle(CalixTheme.Colors.textTertiary)
                        .lineLimit(1)
                }
            }

            Text(entry.details)
                .font(CalixTheme.Typography.monoCaption)
                .foregroundStyle(CalixTheme.Colors.textSecondary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.md)
        .contextMenu {
            Button {
                copyText(fullLine, toast: "Firewall entry copied.")
            } label: {
                Label("Copy Entry", systemImage: "doc.on.doc")
            }
        }
    }

    private func webLogRow(_ entry: WebActivityLogEntry) -> some View {
        let fullLine = "[\(entry.date) \(entry.time)] \(entry.ipAddress) → \(entry.website)"
        return VStack(alignment: .leading, spacing: CalixTheme.Spacing.xs) {
            HStack {
                logTagPill(entry.ipAddress, tint: CalixTheme.Colors.band5GHz)
                Spacer()
                Text("\(entry.date) · \(entry.time)")
                    .font(CalixTheme.Typography.monoCaption)
                    .foregroundStyle(CalixTheme.Colors.textTertiary)
            }
            Text(entry.website)
                .font(CalixTheme.Typography.mono)
                .foregroundStyle(CalixTheme.Colors.textPrimary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.md)
        .contextMenu {
            Button {
                copyText(fullLine, toast: "Web activity copied.")
            } label: {
                Label("Copy Entry", systemImage: "doc.on.doc")
            }
        }
    }

    private func igmpLogRow(_ entry: IGMPLogEntry) -> some View {
        let fullLine = "[\(entry.time)] \(entry.event) grp=\(entry.grpIp) src=\(entry.srcIp) dev=\(entry.dev) v\(entry.ver) mode=\(entry.mode) tx=\(entry.tx)"
        return VStack(alignment: .leading, spacing: CalixTheme.Spacing.xs) {
            HStack(spacing: CalixTheme.Spacing.xs) {
                logTagPill(entry.event.isEmpty ? "IGMP" : entry.event, tint: CalixTheme.Colors.bandEthernet)
                if !entry.ver.isEmpty {
                    logTagPill("v\(entry.ver)", tint: CalixTheme.Colors.accent)
                }
                if !entry.dev.isEmpty {
                    logTagPill(entry.dev, tint: CalixTheme.Colors.textSecondary)
                }
                Spacer()
                Text(entry.time)
                    .font(CalixTheme.Typography.monoCaption)
                    .foregroundStyle(CalixTheme.Colors.textTertiary)
            }

            Text("Group \(entry.grpIp)  ·  Src \(entry.srcIp.isEmpty ? "Any" : entry.srcIp)  ·  Mode \(entry.mode)  ·  TX \(entry.tx)")
                .font(CalixTheme.Typography.monoCaption)
                .foregroundStyle(CalixTheme.Colors.textPrimary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.md)
        .contextMenu {
            Button {
                copyText(fullLine, toast: "IGMP entry copied.")
            } label: {
                Label("Copy Entry", systemImage: "doc.on.doc")
            }
        }
    }

    private func deviceLogRow(_ row: SynthesizedDeviceLogRow) -> some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.xs) {
            HStack(spacing: CalixTheme.Spacing.xs) {
                logTagPill(row.categoryTag, tint: row.tint)
                Text(row.title)
                    .font(CalixTheme.Typography.cardTitle)
                    .foregroundStyle(CalixTheme.Colors.textPrimary)
                    .lineLimit(1)
                Spacer()
                Text(row.timestamp)
                    .font(CalixTheme.Typography.monoCaption)
                    .foregroundStyle(CalixTheme.Colors.textTertiary)
                    .lineLimit(1)
            }
            Text(row.detail)
                .font(CalixTheme.Typography.monoCaption)
                .foregroundStyle(CalixTheme.Colors.textSecondary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.md)
        .contextMenu {
            Button {
                copyText(row.copyText, toast: "Device log copied.")
            } label: {
                Label("Copy Entry", systemImage: "doc.on.doc")
            }
        }
    }

    private func logTagPill(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(CalixTheme.Typography.badge)
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(tint.opacity(colorScheme == .dark ? 0.20 : 0.12), in: Capsule())
            .lineLimit(1)
    }

    // MARK: Helpers

    private var currentVisibleCount: Int {
        switch selectedCategory {
        case .system: return filteredSystemLogs.count
        case .firewall: return filteredFirewallLogs.count
        case .webActivity: return filteredWebLogs.count
        case .igmp: return filteredIGMPLogs.count
        case .devices: return allDeviceLogRows.count
        }
    }

    private func badgeCount(for category: LogCategory) -> Int {
        switch category {
        case .system: return store.systemLogs?.entries.count ?? 0
        case .firewall: return store.firewallLogs.count
        case .webActivity: return store.webActivityLogs?.entries.count ?? 0
        case .igmp: return store.igmpLogs.count
        case .devices: return store.devices.count + store.associatedWiFi.count
        }
    }

    private func severityColor(for message: String) -> Color {
        let lowered = message.lowercased()
        if lowered.contains("err") || lowered.contains("fail") || lowered.contains("crit") || lowered.contains("denied") {
            return CalixTheme.Colors.critical
        }
        if lowered.contains("warn") || lowered.contains("drop") || lowered.contains("timeout") {
            return CalixTheme.Colors.warning
        }
        return CalixTheme.Colors.accent
    }

    private func formatUptime(_ seconds: Int) -> String {
        let hrs = seconds / 3600
        let mins = (seconds % 3600) / 60
        if hrs > 0 { return "\(hrs)h\(mins)m" }
        return "\(mins)m"
    }

    private func refreshLogs() async {
        exportedSystemLog = nil
        exportedIGMPLog = nil
        await store.refreshTablesAndLogs()
        await store.refreshDevices()
    }

    private func copyVisibleLogs() {
        let text: String
        switch selectedCategory {
        case .system:
            text = filteredSystemLogs.map { "[\($0.date) \($0.time)] [\($0.system)] \($0.message)" }.joined(separator: "\n")
        case .firewall:
            text = filteredFirewallLogs.map { $0.timestamp.isEmpty ? $0.details : "[\($0.timestamp)] \($0.details)" }.joined(separator: "\n")
        case .webActivity:
            text = filteredWebLogs.map { "[\($0.date) \($0.time)] \($0.ipAddress) \($0.website)" }.joined(separator: "\n")
        case .igmp:
            text = filteredIGMPLogs.map { "[\($0.time)] \($0.event) grp=\($0.grpIp) src=\($0.srcIp) dev=\($0.dev) v\($0.ver)" }.joined(separator: "\n")
        case .devices:
            text = allDeviceLogRows.map(\.copyText).joined(separator: "\n")
        }
        guard !text.isEmpty else { return }
        copyText(text, toast: "Copied \(currentVisibleCount) \(selectedCategory.rawValue) log lines.")
    }

    private func copyText(_ text: String, toast: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = text
        #endif
        Haptics.success()
        store.showToast(toast)
    }
}
