import SwiftUI

struct DashboardView: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    private enum TelemetryTarget: String, CaseIterable, Identifiable, Sendable {
        case gateway = "Gateway LAN"
        case internet = "Internet WAN"

        var id: String { rawValue }
    }

    @State private var showOptimizerSheet = false
    @State private var telemetryTarget: TelemetryTarget = .gateway
    @State private var isTogglingLED = false
    @State private var isTogglingGuest = false
    @State private var isProbingLatency = false
    @State private var isGatewayDetailsExpanded = false
    @State private var isBoardCapsExpanded = false
    @State private var showReconnectAlert = false

    // MARK: - Derived Telemetry & Status

    private var activeSSIDs: [WirelessSSIDStatus] {
        store.ssidStatuses.filter(\.isEnabled)
    }

    private var wanStatus: HealthStatus {
        HealthStatus(routerColor: store.connectionStatus?.connection.wan?.color)
    }

    private var ipv4Status: HealthStatus {
        HealthStatus(routerColor: store.connectionStatus?.connection.ipv4?.color)
    }

    private var radio5Status: HealthStatus {
        if let status = store.radio5?.status {
            return status.enabled == 1 ? .healthy : .offline
        }
        if activeSSIDs.contains(where: \.is5GHz) {
            return .healthy
        }
        return store.ssidStatuses.isEmpty ? .unknown : .offline
    }

    private var radio24Status: HealthStatus {
        if let status = store.radio24?.status {
            return status.enabled == 1 ? .healthy : .offline
        }
        if activeSSIDs.contains(where: { !$0.is5GHz }) {
            return .healthy
        }
        return store.ssidStatuses.isEmpty ? .unknown : .offline
    }

    private var radio5Value: String {
        if let r5 = store.radio5?.status {
            guard r5.enabled == 1 else { return "Off" }
            let ch = r5.channel > 0 ? "Ch \(r5.channel)" : "Auto"
            return "\(ch) · \(r5.band)M"
        }
        if let ssid = activeSSIDs.first(where: \.is5GHz) {
            return "Ch \(ssid.channel)"
        }
        return store.ssidStatuses.isEmpty ? "—" : "Off"
    }

    private var radio24Value: String {
        if let r24 = store.radio24?.status {
            guard r24.enabled == 1 else { return "Off" }
            let ch = r24.channel > 0 ? "Ch \(r24.channel)" : "Auto"
            return "\(ch) · \(r24.band)M"
        }
        if let ssid = activeSSIDs.first(where: { !$0.is5GHz }) {
            return "Ch \(ssid.channel)"
        }
        return store.ssidStatuses.isEmpty ? "—" : "Off"
    }

    private var downstreamRate: String? {
        store.connectionStatus?.gatewayValue(for: "Downstream Rate")
            ?? store.connectionStatus?.gateway.first(where: {
                $0.param.localizedCaseInsensitiveContains("downstream")
            })?.value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var upstreamRate: String? {
        store.connectionStatus?.gatewayValue(for: "Upstream Rate")
            ?? store.connectionStatus?.gateway.first(where: {
                $0.param.localizedCaseInsensitiveContains("upstream")
            })?.value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var fiberSyncSummary: String {
        let down = formattedSyncRate(downstreamRate)
        let up = formattedSyncRate(upstreamRate)
        if let down, let up {
            if down == up {
                return "\(down) Sym"
            }
            return "\(down) / \(up)"
        }
        if let down {
            return down
        }
        if let wanType = store.systemIdentity?.wanType, !wanType.isEmpty {
            return wanType
        }
        return store.connectionStatus == nil ? "Checking" : "Gigabit"
    }

    private var wanIPv4Address: String? {
        let val = store.connectionStatus?.gatewayValue(for: "IPv4 IP Address")
            ?? store.internetStatus?.ipv4Addressing?.first(where: {
                $0.param.localizedCaseInsensitiveContains("IP Address")
            })?.value
        guard let val, !val.isEmpty else { return nil }
        return val
    }

    private var heroHealthStatus: HealthStatus {
        guard store.connectionStatus != nil else { return .unknown }
        if wanStatus == .offline || ipv4Status == .offline {
            return .offline
        }
        if wanStatus == .degraded
            || ipv4Status == .degraded
            || (radio5Status == .offline && radio24Status == .offline)
            || store.optimizationReport.highImpactCount > 0
        {
            return .degraded
        }
        return .healthy
    }

    private var heroHealthScore: Double {
        guard store.connectionStatus != nil else { return 0.0 }
        var points = 0.0
        if wanStatus == .healthy { points += 0.35 } else if wanStatus == .degraded { points += 0.18 }
        if ipv4Status == .healthy { points += 0.20 } else if ipv4Status == .degraded { points += 0.10 }
        if radio5Status == .healthy { points += 0.12 }
        if radio24Status == .healthy { points += 0.08 }
        points += (Double(store.optimizationReport.score) / 100.0) * 0.25
        if wanStatus == .offline {
            return min(points, 0.25)
        }
        return min(max(points, 0.0), 1.0)
    }

    private var heroTitle: String {
        if let model = store.systemIdentity?.model, !model.isEmpty {
            return model
        }
        return "Calix Fiber Gateway"
    }

    private var heroSubtitle: String {
        var parts: [String] = []
        if let down = formattedSyncRate(downstreamRate) {
            parts.append("\(down) Fiber")
        } else if let wanType = store.systemIdentity?.wanType, !wanType.isEmpty {
            parts.append(wanType)
        }
        if let ip = wanIPv4Address {
            parts.append(ip)
        }
        if let uptime = store.internetStatus?.deviceUptime, !uptime.isEmpty {
            parts.append("Up \(uptime)")
        }
        if parts.isEmpty {
            return "Host \(store.host) · Pull to refresh telemetry"
        }
        return parts.joined(separator: " · ")
    }

    private var heroIndicators: [HealthIndicatorItem] {
        [
            HealthIndicatorItem(
                id: "wan",
                title: "WAN",
                value: wanStatus == .healthy ? "Online" : wanStatus.label,
                status: wanStatus,
                systemImage: "globe"
            ),
            HealthIndicatorItem(
                id: "ipv4",
                title: "IPv4",
                value: ipv4Status == .healthy ? "Active" : ipv4Status.label,
                status: ipv4Status,
                systemImage: "network"
            ),
            HealthIndicatorItem(
                id: "wifi5",
                title: "5 GHz",
                value: radio5Value,
                status: radio5Status,
                systemImage: "wifi"
            ),
            HealthIndicatorItem(
                id: "wifi24",
                title: "2.4 GHz",
                value: radio24Value,
                status: radio24Status,
                systemImage: "wifi"
            ),
            HealthIndicatorItem(
                id: "devices",
                title: "Devices",
                value: "\(store.onlineDeviceCount) Online",
                status: store.onlineDeviceCount > 0 ? .healthy : (store.devices.isEmpty ? .unknown : .degraded),
                systemImage: "laptopcomputer.and.iphone"
            ),
            HealthIndicatorItem(
                id: "sync",
                title: "Fiber",
                value: fiberSyncSummary,
                status: wanStatus == .offline ? .offline : (downstreamRate != nil ? .healthy : wanStatus),
                systemImage: "bolt.horizontal.fill"
            )
        ]
    }

    private var packetTrafficItems: [PacketTrafficItem] {
        activeSSIDs.map { ssid in
            let tx = (ssid.wirelessPacketsSent ?? 0) + (ssid.wirelessPacketsSentIPv6 ?? 0)
            let rx = (ssid.wirelessPacketsReceived ?? 0) + (ssid.wirelessPacketsReceivedIPv6 ?? 0)
            let bandKind: NetworkBandKind = isGuestSSID(ssid)
                ? .guest
                : NetworkBandKind(rawLabel: ssid.frequency)
            return PacketTrafficItem(
                id: ssid.id,
                label: ssid.ssid,
                band: bandKind,
                txPackets: tx,
                rxPackets: rx
            )
        }
    }

    private var guestBandsSubtitle: String {
        let enabledGuests = store.guestSSIDs.filter(\.isEnabled)
        guard !enabledGuests.isEmpty else { return "Off · Isolated" }
        let has24 = enabledGuests.contains { $0.band == .band24 }
        let has5 = enabledGuests.contains { $0.band == .band5 }
        switch (has24, has5) {
        case (true, true): return "2.4G + 5G On"
        case (true, false): return "2.4 GHz On"
        case (false, true): return "5 GHz On"
        case (false, false): return "Active"
        }
    }

    private var activeLatencySamples: [LatencySample] {
        switch telemetryTarget {
        case .gateway: return store.gatewayLatencySamples
        case .internet: return store.internetLatencySamples
        }
    }

    private var reconnectableWANConnectionID: String? {
        guard let wan = store.connectionStatus?.connection.wan,
              wan.state == 0,
              let connId = wan.connId,
              !connId.isEmpty
        else { return nil }
        return connId
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: CalixTheme.Spacing.xl) {
                    if let error = store.errorMessage {
                        ErrorBanner(
                            message: error,
                            title: "Gateway Sync Issue",
                            onRetry: {
                                Task { await refreshOverview() }
                            },
                            onDismiss: {
                                store.clearError()
                            }
                        )
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    HealthGaugeCard(
                        title: heroTitle,
                        subtitle: heroSubtitle,
                        status: heroHealthStatus,
                        score: heroHealthScore,
                        indicators: heroIndicators,
                        onTap: {
                            showOptimizerSheet = true
                        }
                    )

                    quickActionsSection

                    liveTelemetrySection

                    activeWiFiAndTrafficSection

                    gatewaySpecsSection
                }
                .padding(.horizontal, CalixTheme.Spacing.lg)
                .padding(.top, CalixTheme.Spacing.sm)
                .padding(.bottom, CalixTheme.Spacing.xxl)
            }
            .routerCanvasBackground()
            .navigationTitle("Overview")
            .refreshable {
                Haptics.light()
                await store.refreshAll()
            }
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        toggleLatencyMonitoring()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "waveform.path.ecg")
                                .font(.subheadline.weight(.semibold))
                            if store.isMonitoringLatency {
                                Circle()
                                    .fill(CalixTheme.Colors.healthy)
                                    .frame(width: 6, height: 6)
                            }
                        }
                        .foregroundStyle(store.isMonitoringLatency ? CalixTheme.Colors.band5GHz : CalixTheme.Colors.textSecondary)
                    }
                    .accessibilityLabel(store.isMonitoringLatency ? "Stop live latency monitor" : "Start live latency monitor")

                    Button {
                        Task { await refreshOverview() }
                    } label: {
                        if store.isBusy {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                    .disabled(store.isBusy)
                    .accessibilityLabel("Refresh gateway overview")
                }
            }
            .sheet(isPresented: $showOptimizerSheet) {
                OptimizerSheetView()
            }
            .alert("Reconnect WAN Interface?", isPresented: $showReconnectAlert) {
                Button("Cancel", role: .cancel) {}
                Button("Reconnect") {
                    if let connId = reconnectableWANConnectionID {
                        Haptics.medium()
                        Task { await store.reconnectWAN(connectionID: connId) }
                    }
                }
            } message: {
                Text("This asks the gateway to re-establish its broadband WAN session.")
            }
            .animation(.snappy(duration: 0.26), value: store.errorMessage)
            .task {
                if store.latencyMeasurements.isEmpty {
                    await store.measureLatencyNow(includeInternetProbe: true)
                }
            }
        }
    }

    // MARK: - 1. Quick Actions 2x2 Grid

    private var quickActionsSection: some View {
        let issuesCount = store.optimizationReport.issues.count
        let hasFindings = issuesCount > 0
        let optimizerTint: Color = hasFindings
            ? (store.optimizationReport.highImpactCount > 0 ? CalixTheme.Colors.warning : CalixTheme.Colors.accent)
            : CalixTheme.Colors.healthy

        let liveSubtitle: String = {
            if store.isMonitoringLatency {
                if let latest = store.latencySummary.latestGatewayMs {
                    return "\(TelemetryFormatter.latencyMs(latest)) ms · Live"
                }
                return "Streaming…"
            }
            if let latest = store.latencySummary.latestGatewayMs {
                return "Last \(TelemetryFormatter.latencyMs(latest)) ms"
            }
            return "Tap to Monitor"
        }()

        return VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "Quick Actions",
                systemImage: "bolt.fill",
                subtitle: "One-tap controls for your gateway"
            )

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: CalixTheme.Spacing.md),
                    GridItem(.flexible(), spacing: CalixTheme.Spacing.md)
                ],
                spacing: CalixTheme.Spacing.md
            ) {
                // 1. One-Tap Optimizer
                QuickActionButton(
                    title: "Optimizer",
                    subtitle: hasFindings
                        ? "\(issuesCount) finding\(issuesCount == 1 ? "" : "s") · Review"
                        : "Optimal (\(store.optimizationReport.score)%)",
                    systemImage: hasFindings ? "wand.and.stars" : "checkmark.seal.fill",
                    tint: optimizerTint,
                    isActive: hasFindings,
                    isLoading: store.isOptimizing
                ) {
                    showOptimizerSheet = true
                }
                .overlay(alignment: .topTrailing) {
                    if hasFindings {
                        Text("\(issuesCount)")
                            .font(.system(.caption2, design: .rounded, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(optimizerTint, in: Capsule())
                            .padding(.top, 11)
                            .padding(.trailing, 30)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }

                // 2. LED Stealth Mode
                QuickActionButton(
                    title: "LED Stealth",
                    subtitle: store.ledSuppression?.mode.shortTitle ?? (store.isLEDStealthEnabled ? "Stealth" : "Normal"),
                    systemImage: store.isLEDStealthEnabled ? "moon.stars.fill" : "lightbulb.fill",
                    tint: store.isLEDStealthEnabled ? CalixTheme.Colors.bandEthernet : CalixTheme.Colors.warning,
                    isActive: store.isLEDStealthEnabled,
                    isLoading: isTogglingLED
                ) {
                    Task { await toggleLEDStealth() }
                }

                // 3. Live Latency Monitor
                QuickActionButton(
                    title: "Live Latency",
                    subtitle: liveSubtitle,
                    systemImage: "waveform.path.ecg",
                    tint: CalixTheme.Colors.band5GHz,
                    isActive: store.isMonitoringLatency
                ) {
                    toggleLatencyMonitoring()
                }

                // 4. Guest Wi-Fi or Refresh All
                if !store.guestSSIDs.isEmpty {
                    QuickActionButton(
                        title: "Guest Wi-Fi",
                        subtitle: guestBandsSubtitle,
                        systemImage: "person.2.wave.2.fill",
                        tint: CalixTheme.Colors.bandGuest,
                        isActive: store.isGuestWiFiEnabled,
                        isLoading: isTogglingGuest
                    ) {
                        Task { await toggleGuestWiFi() }
                    }
                } else {
                    QuickActionButton(
                        title: "Refresh All",
                        subtitle: store.isBusy ? "Syncing…" : "Sync Gateway",
                        systemImage: "arrow.triangle.2.circlepath",
                        tint: CalixTheme.Colors.accent,
                        isLoading: store.isBusy
                    ) {
                        Task { await refreshOverview() }
                    }
                }
            }
        }
    }

    // MARK: - 2. Live Telemetry Card

    private var liveTelemetrySection: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "Live Telemetry",
                systemImage: "waveform.path.ecg",
                subtitle: store.isMonitoringLatency
                    ? "Streaming gateway & 1.1.1.1 RTT every 2s"
                    : "Tap Live Latency to stream continuously"
            ) {
                Button {
                    Task { await probeLatencyOnce() }
                } label: {
                    HStack(spacing: 4) {
                        if isProbingLatency {
                            ProgressView()
                                .controlSize(.mini)
                        } else {
                            Image(systemName: "scope")
                                .font(.caption2.weight(.bold))
                        }
                        Text("Probe")
                            .font(CalixTheme.Typography.badge)
                    }
                    .foregroundStyle(CalixTheme.Colors.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        CalixTheme.Colors.accent.opacity(colorScheme == .dark ? 0.18 : 0.11),
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
                .disabled(isProbingLatency)
            }

            Picker("Latency Probe", selection: $telemetryTarget) {
                ForEach(TelemetryTarget.allCases) { target in
                    Text(target.rawValue).tag(target)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: telemetryTarget) { _, _ in
                Haptics.selection()
            }

            LatencySparklineChart(
                title: telemetryTarget == .gateway ? "Gateway LAN Latency" : "Internet WAN Latency",
                subtitle: telemetryTarget == .gateway
                    ? "Direct HTTP RTT to \(store.host)"
                    : "HTTPS probe RTT to Cloudflare 1.1.1.1",
                samples: activeLatencySamples,
                isLive: store.isMonitoringLatency
            )

            latencyComparisonStrip
        }
    }

    private var latencyComparisonStrip: some View {
        let summary = store.latencySummary
        return HStack(spacing: CalixTheme.Spacing.sm) {
            MetricTile(
                title: "Gateway RTT",
                value: summary.latestGatewayMs.map { TelemetryFormatter.latencyMs($0) } ?? "—",
                unit: summary.latestGatewayMs != nil ? "ms" : nil,
                subtitle: summary.avgGatewayMs.map { "Avg \(TelemetryFormatter.latencyMs($0)) ms" } ?? "Local LAN",
                systemImage: "wifi.router.fill",
                tint: summary.latestGatewayMs.map { TelemetryFormatter.latencyColor($0) } ?? CalixTheme.Colors.band5GHz
            )

            MetricTile(
                title: "Internet RTT",
                value: summary.latestInternetMs.map { TelemetryFormatter.latencyMs($0) } ?? "—",
                unit: summary.latestInternetMs != nil ? "ms" : nil,
                subtitle: summary.avgInternetMs.map { "Avg \(TelemetryFormatter.latencyMs($0)) ms" } ?? "1.1.1.1 WAN",
                systemImage: "globe",
                tint: summary.latestInternetMs.map { TelemetryFormatter.latencyColor($0) } ?? CalixTheme.Colors.accent,
                badge: summary.sampleCount > 0 ? String(format: "%.0f%% loss", summary.gatewayLossPercent) : nil
            )
        }
    }

    // MARK: - 3. Active SSIDs & Traffic Card

    private var activeWiFiAndTrafficSection: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "Active Wi-Fi & Traffic",
                systemImage: "wifi",
                subtitle: activeSSIDs.isEmpty
                    ? "No active wireless SSIDs detected"
                    : "\(activeSSIDs.count) broadcasting SSID\(activeSSIDs.count == 1 ? "" : "s")"
            )

            if activeSSIDs.isEmpty {
                EmptyStateCard(
                    title: "No Active Wi-Fi Networks",
                    message: "Pull to refresh to load active 2.4 GHz and 5 GHz SSIDs and wireless packet counters.",
                    systemImage: "wifi.exclamationmark",
                    tint: CalixTheme.Colors.band5GHz,
                    actionTitle: "Refresh Wi-Fi"
                ) {
                    Task { await store.refreshDashboard() }
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(activeSSIDs.enumerated()), id: \.element.id) { index, ssid in
                        ssidRow(ssid)

                        if index < activeSSIDs.count - 1 {
                            Divider()
                                .overlay(CalixTheme.Colors.cardBorder.opacity(0.6))
                                .padding(.vertical, CalixTheme.Spacing.md)
                        }
                    }
                }
                .routerCard(padding: CalixTheme.Spacing.lg, cornerRadius: CalixTheme.Radius.lg)

                PacketTrafficChart(
                    title: "Wi-Fi Packet Breakdown",
                    subtitle: "Active SSID TX (sent) vs. RX (received) counters",
                    items: packetTrafficItems
                )
            }
        }
    }

    private func ssidRow(_ ssid: WirelessSSIDStatus) -> some View {
        let isGuest = isGuestSSID(ssid)
        let securityTint = securityBadgeColor(for: ssid.secureType)
        let tx = (ssid.wirelessPacketsSent ?? 0) + (ssid.wirelessPacketsSentIPv6 ?? 0)
        let rx = (ssid.wirelessPacketsReceived ?? 0) + (ssid.wirelessPacketsReceivedIPv6 ?? 0)

        return VStack(alignment: .leading, spacing: CalixTheme.Spacing.sm) {
            HStack(alignment: .center, spacing: CalixTheme.Spacing.sm) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(ssid.ssid)
                            .font(CalixTheme.Typography.sectionTitle)
                            .foregroundStyle(CalixTheme.Colors.textPrimary)
                            .lineLimit(1)

                        if ssid.broadcast == 0 {
                            Image(systemName: "eye.slash.fill")
                                .font(.caption2)
                                .foregroundStyle(CalixTheme.Colors.textTertiary)
                                .accessibilityLabel("Hidden SSID")
                        }
                    }
                }

                Spacer(minLength: CalixTheme.Spacing.xs)

                if isGuest {
                    BandPill(.guest, compact: true)
                }
                BandPill(rawLabel: ssid.frequency, compact: true)
            }

            HStack(spacing: CalixTheme.Spacing.sm) {
                specPill(
                    icon: "dot.radiowaves.left.and.right",
                    text: ssid.channelMode == 1 ? "Ch \(ssid.channel) (Auto)" : "Ch \(ssid.channel)",
                    tint: CalixTheme.Colors.textSecondary
                )

                specPill(
                    icon: "bolt.horizontal",
                    text: formattedWiFiMode(for: ssid.mode),
                    tint: CalixTheme.Colors.textSecondary
                )

                specPill(
                    icon: securityBadgeIcon(for: ssid.secureType),
                    text: formattedSecurityLabel(for: ssid.secureType),
                    tint: securityTint
                )

                Spacer(minLength: 0)
            }

            if tx > 0 || rx > 0 {
                HStack(spacing: CalixTheme.Spacing.md) {
                    Label("TX \(TelemetryFormatter.abbreviatedCount(tx))", systemImage: "arrow.up.circle.fill")
                        .font(CalixTheme.Typography.monoCaption)
                        .foregroundStyle(CalixTheme.Colors.band5GHz)

                    Label("RX \(TelemetryFormatter.abbreviatedCount(rx))", systemImage: "arrow.down.circle.fill")
                        .font(CalixTheme.Typography.monoCaption)
                        .foregroundStyle(CalixTheme.Colors.bandEthernet)

                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func specPill(icon: String, text: String, tint: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
            Text(text)
                .font(CalixTheme.Typography.caption)
                .lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(
            tint.opacity(colorScheme == .dark ? 0.14 : 0.09),
            in: RoundedRectangle(cornerRadius: 7, style: .continuous)
        )
    }

    // MARK: - 4. Gateway & WAN Specs Card

    private var gatewaySpecsSection: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "Gateway & WAN Specs",
                systemImage: "server.rack",
                subtitle: "Hardware telemetry, Ethernet ports & broadband link"
            )

            VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                // Core summary rows
                VStack(spacing: CalixTheme.Spacing.sm) {
                    if let identity = store.systemIdentity {
                        if !identity.model.isEmpty {
                            specRow(label: "Gateway Model", value: identity.model)
                        }
                        if !identity.softwareVersion.isEmpty {
                            specRow(label: "Firmware", value: identity.softwareVersion, monospaced: true)
                        }
                        if !identity.serialNumber.isEmpty {
                            specRow(label: "Serial Number", value: identity.serialNumber, monospaced: true)
                        }
                        if !identity.fsan.isEmpty {
                            specRow(label: "Optical FSAN", value: identity.fsan, monospaced: true)
                        }
                        if !identity.wanMACAddress.isEmpty {
                            specRow(label: "WAN MAC", value: identity.wanMACAddress.uppercased(), monospaced: true)
                        }
                    } else {
                        specRow(label: "Gateway Host", value: store.host, monospaced: true)
                    }

                    if let down = downstreamRate, !down.isEmpty {
                        specRow(label: "Downstream Sync", value: down, tint: CalixTheme.Colors.healthy)
                    }
                    if let up = upstreamRate, !up.isEmpty {
                        specRow(label: "Upstream Sync", value: up, tint: CalixTheme.Colors.band5GHz)
                    }
                    if let ip = wanIPv4Address {
                        specRow(label: "WAN IPv4", value: ip, monospaced: true)
                    }
                    if let uptime = store.internetStatus?.deviceUptime, !uptime.isEmpty {
                        specRow(label: "Device Uptime", value: uptime, monospaced: true)
                    }
                    if let tcp = store.internetStatus?.activeTCPConnections {
                        specRow(label: "Active TCP Sessions", value: "\(tcp)", monospaced: true)
                    }
                    if let sw = store.softwareImages {
                        specRow(label: "Active Bank", value: sw.activeImage)
                    }
                }

                if reconnectableWANConnectionID != nil {
                    Button {
                        showReconnectAlert = true
                    } label: {
                        Label("Reconnect WAN Session", systemImage: "arrow.triangle.2.circlepath")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(CalixTheme.Colors.warning)
                    .controlSize(.regular)
                }

                // Physical LAN Ports
                if !store.lanPorts.isEmpty {
                    Divider()
                        .overlay(CalixTheme.Colors.cardBorder.opacity(0.6))

                    VStack(alignment: .leading, spacing: CalixTheme.Spacing.sm) {
                        Text("Ethernet Ports")
                            .font(CalixTheme.Typography.cardTitle)
                            .foregroundStyle(CalixTheme.Colors.textPrimary)

                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 76), spacing: CalixTheme.Spacing.sm)],
                            spacing: CalixTheme.Spacing.sm
                        ) {
                            ForEach(store.lanPorts) { port in
                                lanPortChip(port)
                            }
                        }
                    }
                }

                // Expandable WAN & IPv4/IPv6 Params
                if hasDetailedWANSpecs {
                    Divider()
                        .overlay(CalixTheme.Colors.cardBorder.opacity(0.6))

                    DisclosureGroup(isExpanded: $isGatewayDetailsExpanded) {
                        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                            if let gatewayParams = store.connectionStatus?.gateway, !gatewayParams.isEmpty {
                                specSubgroup(title: "Connection Parameters") {
                                    ForEach(Array(gatewayParams.enumerated()), id: \.offset) { _, item in
                                        specRow(
                                            label: item.param,
                                            value: item.value.trimmingCharacters(in: .whitespacesAndNewlines),
                                            monospaced: true
                                        )
                                    }
                                }
                            }

                            if let settings = store.internetStatus?.settings, !settings.isEmpty {
                                specSubgroup(title: "Internet Settings") {
                                    ForEach(Array(settings.enumerated()), id: \.offset) { _, item in
                                        specRow(label: item.param, value: item.value, monospaced: true)
                                    }
                                }
                            }

                            if let ipv4 = store.internetStatus?.ipv4Addressing, !ipv4.isEmpty {
                                specSubgroup(title: "IPv4 Addressing") {
                                    ForEach(Array(ipv4.enumerated()), id: \.offset) { _, item in
                                        specRow(label: item.param, value: item.value, monospaced: true)
                                    }
                                }
                            }

                            if let ipv6 = store.internetStatus?.ipv6Addressing, !ipv6.isEmpty {
                                specSubgroup(title: "IPv6 Addressing") {
                                    ForEach(Array(ipv6.enumerated()), id: \.offset) { _, item in
                                        specRow(label: item.param, value: item.value, monospaced: true)
                                    }
                                }
                            }
                        }
                        .padding(.top, CalixTheme.Spacing.sm)
                    } label: {
                        HStack(spacing: CalixTheme.Spacing.sm) {
                            Image(systemName: "list.bullet.rectangle.portrait")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(CalixTheme.Colors.accent)
                            Text("All WAN & Addressing Details")
                                .font(CalixTheme.Typography.cardTitle)
                                .foregroundStyle(CalixTheme.Colors.textPrimary)
                        }
                    }
                    .tint(CalixTheme.Colors.accent)
                }

                // Expandable Board Capabilities
                if let caps = store.boardCapabilities {
                    Divider()
                        .overlay(CalixTheme.Colors.cardBorder.opacity(0.6))

                    DisclosureGroup(isExpanded: $isBoardCapsExpanded) {
                        VStack(spacing: CalixTheme.Spacing.sm) {
                            specRow(label: "Gigabit Ethernet Ports", value: "\(caps.gethPorts)", monospaced: true)
                            specRow(label: "Fast Ethernet Ports", value: "\(caps.fethPorts)", monospaced: true)
                            specRow(label: "2.4 GHz Radios", value: "\(caps.wl24Ports)", monospaced: true)
                            specRow(label: "5 GHz Radios", value: "\(caps.wl5Ports) (\(caps.wl5Type.uppercased()))", monospaced: true)
                            specRow(label: "POTS Voice Ports", value: "\(caps.potsPorts)", monospaced: true)
                            specRow(label: "USB Ports", value: "\(caps.usbPorts)", monospaced: true)
                            specRow(label: "PoE / UPS Support", value: "\(caps.supportsPoE ? "PoE" : "No PoE") · \(caps.supportsUPS ? "UPS" : "No UPS")")
                        }
                        .padding(.top, CalixTheme.Spacing.sm)
                    } label: {
                        HStack(spacing: CalixTheme.Spacing.sm) {
                            Image(systemName: "cpu")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(CalixTheme.Colors.bandEthernet)
                            Text("Hardware Board Capabilities")
                                .font(CalixTheme.Typography.cardTitle)
                                .foregroundStyle(CalixTheme.Colors.textPrimary)
                        }
                    }
                    .tint(CalixTheme.Colors.accent)
                }
            }
            .routerCard(padding: CalixTheme.Spacing.lg, cornerRadius: CalixTheme.Radius.lg)
        }
    }

    private var hasDetailedWANSpecs: Bool {
        !(store.connectionStatus?.gateway.isEmpty ?? true)
            || !(store.internetStatus?.settings?.isEmpty ?? true)
            || !(store.internetStatus?.ipv4Addressing?.isEmpty ?? true)
            || !(store.internetStatus?.ipv6Addressing?.isEmpty ?? true)
    }

    private func lanPortChip(_ port: LANPortStatus) -> some View {
        let tint = port.isConnected ? CalixTheme.Colors.bandEthernet : CalixTheme.Colors.textTertiary
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Circle()
                    .fill(port.isConnected ? CalixTheme.Colors.healthy : CalixTheme.Colors.textTertiary.opacity(0.4))
                    .frame(width: 6, height: 6)
                Text(port.displayName)
                    .font(CalixTheme.Typography.badge)
                    .foregroundStyle(CalixTheme.Colors.textPrimary)
            }
            Text(port.isConnected ? port.rate : "Unplugged")
                .font(CalixTheme.Typography.monoCaption)
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, CalixTheme.Spacing.sm)
        .padding(.vertical, CalixTheme.Spacing.sm)
        .background(
            CalixTheme.Colors.cardSurfaceElevated,
            in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
                .strokeBorder(
                    port.isConnected ? CalixTheme.Colors.bandEthernet.opacity(0.32) : CalixTheme.Colors.cardBorder.opacity(0.5),
                    lineWidth: 0.75
                )
        )
    }

    private func specSubgroup<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.xs) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .tracking(0.6)
                .foregroundStyle(CalixTheme.Colors.textTertiary)
            content()
        }
    }

    private func specRow(
        label: String,
        value: String,
        monospaced: Bool = false,
        tint: Color? = nil
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: CalixTheme.Spacing.md) {
            Text(label)
                .font(CalixTheme.Typography.cardSubtitle)
                .foregroundStyle(CalixTheme.Colors.textSecondary)
                .lineLimit(1)

            Spacer(minLength: CalixTheme.Spacing.sm)

            Text(value.isEmpty ? "—" : value)
                .font(monospaced ? CalixTheme.Typography.mono : CalixTheme.Typography.cardTitle)
                .foregroundStyle(tint ?? CalixTheme.Colors.textPrimary)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
    }

    // MARK: - Actions

    private func refreshOverview() async {
        Haptics.light()
        await store.refreshAll()
        if store.errorMessage == nil {
            Haptics.soft()
        } else {
            Haptics.error()
        }
    }

    private func toggleLEDStealth() async {
        isTogglingLED = true
        defer { isTogglingLED = false }

        let nextMode: LEDStealthMode = store.isLEDStealthEnabled ? .normal : .stealthAllOff
        await store.setLEDStealthMode(nextMode)
        if store.errorMessage == nil {
            Haptics.success()
        } else {
            Haptics.error()
        }
    }

    private func toggleGuestWiFi() async {
        isTogglingGuest = true
        defer { isTogglingGuest = false }

        await store.setGuestWiFiEnabled(!store.isGuestWiFiEnabled)
        if store.errorMessage == nil {
            Haptics.success()
        } else {
            Haptics.error()
        }
    }

    private func toggleLatencyMonitoring() {
        Haptics.light()
        if store.isMonitoringLatency {
            store.stopLatencyMonitoring()
        } else {
            store.startLatencyMonitoring(interval: .seconds(2), includeInternetProbe: true)
        }
    }

    private func probeLatencyOnce() async {
        Haptics.light()
        isProbingLatency = true
        defer { isProbingLatency = false }
        await store.measureLatencyNow(includeInternetProbe: true)
        Haptics.soft()
    }

    // MARK: - Formatting Helpers

    private func formattedSyncRate(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lowered = trimmed.lowercased()
        if lowered == "1000 mbps" || lowered == "1000mbps" {
            return "1 Gbps"
        }
        return trimmed
    }

    private func isGuestSSID(_ status: WirelessSSIDStatus) -> Bool {
        if status.ssid.localizedCaseInsensitiveContains("guest") {
            return true
        }
        return store.guestSSIDs.contains { guest in
            guest.name.caseInsensitiveCompare(status.ssid) == .orderedSame
                && ((guest.band == .band5) == status.is5GHz)
        }
    }

    private func formattedWiFiMode(for rawMode: String) -> String {
        let trimmed = rawMode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "Wi-Fi" }
        let lower = trimmed.lowercased()
        if lower.hasPrefix("802.11") {
            return trimmed
        }
        switch lower {
        case "bgn": return "802.11b/g/n"
        case "gn": return "802.11g/n"
        case "bg": return "802.11b/g"
        case "an": return "802.11a/n"
        case "anac", "nac": return "802.11n/ac"
        case "ac": return "802.11ac"
        default: return "802.11\(lower)"
        }
    }

    private func formattedSecurityLabel(for secureType: String) -> String {
        let trimmed = secureType.trimmingCharacters(in: .whitespacesAndNewlines)
        switch trimmed.lowercased() {
        case "", "off", "open", "disabled", "none":
            return "Open"
        case "psk2", "wpa2-psk":
            return "WPA2-PSK"
        case "psk+psk2", "wpa/wpa2-psk":
            return "WPA/WPA2"
        case "psk", "wpa-psk":
            return "WPA-PSK"
        case "wpa2":
            return "WPA2-Ent"
        case "wpa+wpa2":
            return "WPA/WPA2-Ent"
        case "wpa":
            return "WPA-Ent"
        default:
            return trimmed.uppercased()
        }
    }

    private func securityBadgeColor(for secureType: String) -> Color {
        let lower = secureType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lower.isEmpty || lower == "off" || lower == "disabled" || lower == "open" || lower == "none" {
            return CalixTheme.Colors.critical
        }
        if lower == "psk"
            || lower == "psk+psk2"
            || lower == "wpa"
            || lower == "wpa+wpa2"
            || lower.contains("tkip")
            || lower.contains("wep")
            || lower.contains("wpa/wpa2")
        {
            return CalixTheme.Colors.warning
        }
        return CalixTheme.Colors.healthy
    }

    private func securityBadgeIcon(for secureType: String) -> String {
        let lower = secureType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lower.isEmpty || lower == "off" || lower == "disabled" || lower == "open" || lower == "none" {
            return "lock.open.fill"
        }
        return "lock.shield.fill"
    }
}
