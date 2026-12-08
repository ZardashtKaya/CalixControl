import SwiftUI

// MARK: - 1. Guest & Multiple SSIDs

struct MultiSSIDView: View {
    enum BandFilter: String, CaseIterable, Identifiable, Sendable {
        case all = "All"
        case band5 = "5 GHz"
        case band24 = "2.4 GHz"

        var id: String { rawValue }
    }

    @Environment(RouterStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var bandFilter: BandFilter = .all
    @State private var showOperatorSSIDs = false
    @State private var editingSSID: SSIDConfig?
    @State private var qrTarget: QRShareTarget?

    private struct QRShareTarget: Identifiable, Sendable {
        let id: Int
        let ssid: String
        let password: String
        let authMode: String
        let isHidden: Bool
        let band: NetworkBandKind
    }

    private var filteredSSIDs: [SSIDConfig] {
        switch bandFilter {
        case .all:
            return store.ssidConfigs5 + store.ssidConfigs24
        case .band5:
            return store.ssidConfigs5
        case .band24:
            return store.ssidConfigs24
        }
    }

    private var primaryAndGuestSSIDs: [SSIDConfig] {
        filteredSSIDs.filter { $0.isPrimary || $0.isGuest }
    }

    private var additionalSSIDs: [SSIDConfig] {
        filteredSSIDs.filter { !$0.isPrimary && !$0.isGuest }
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: CalixTheme.Spacing.lg) {
                if let error = store.errorMessage {
                    ErrorBanner(
                        message: error,
                        title: "SSID Configuration Error",
                        onRetry: { Task { await refreshSSIDs() } },
                        onDismiss: { store.clearError() }
                    )
                }

                guestMasterCard

                Picker("Band Filter", selection: $bandFilter) {
                    ForEach(BandFilter.allCases) { option in
                        Text(option.rawValue).tag(option)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: bandFilter) { _, _ in
                    Haptics.selection()
                }

                if filteredSSIDs.isEmpty {
                    EmptyStateCard(
                        title: "No SSIDs Loaded",
                        message: "Pull to refresh to fetch 2.4 GHz and 5 GHz SSID configurations from your gateway.",
                        systemImage: "wifi.exclamationmark",
                        actionTitle: "Reload SSIDs"
                    ) {
                        Task { await refreshSSIDs() }
                    }
                } else {
                    VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                        CalixSectionHeader(
                            "Primary & Guest Networks",
                            systemImage: "wifi",
                            subtitle: "Tap any network to edit SSID, visibility & isolation"
                        )

                        ForEach(primaryAndGuestSSIDs) { config in
                            ssidRowCard(config)
                        }
                    }

                    if !additionalSSIDs.isEmpty {
                        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                            Button {
                                Haptics.light()
                                withAnimation(.snappy(duration: 0.25)) {
                                    showOperatorSSIDs.toggle()
                                }
                            } label: {
                                HStack {
                                    CalixSectionHeader(
                                        "Operator, IPTV & Backhaul (\(additionalSSIDs.count))",
                                        systemImage: "server.rack",
                                        subtitle: "Advanced virtual AP instances"
                                    )
                                    Image(systemName: showOperatorSSIDs ? "chevron.up" : "chevron.down")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                                }
                            }
                            .buttonStyle(.plain)

                            if showOperatorSSIDs {
                                ForEach(additionalSSIDs) { config in
                                    ssidRowCard(config)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, CalixTheme.Spacing.lg)
            .padding(.vertical, CalixTheme.Spacing.md)
        }
        .routerCanvasBackground()
        .navigationTitle("Guest & SSIDs")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await refreshSSIDs()
        }
        .task {
            if store.allSSIDConfigs.isEmpty {
                await refreshSSIDs()
            }
        }
        .sheet(item: $editingSSID) { config in
            SSIDEditorSheet(config: config)
        }
        .sheet(item: $qrTarget) { target in
            WiFiQRCodeSheet(
                ssid: target.ssid,
                password: target.password,
                authMode: target.authMode,
                isHidden: target.isHidden,
                band: target.band
            )
        }
    }

    private var guestMasterCard: some View {
        let isOn = store.isGuestWiFiEnabled
        let tint = CalixTheme.Colors.bandGuest

        return VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            HStack(spacing: CalixTheme.Spacing.md) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(tint.opacity(colorScheme == .dark ? 0.22 : 0.14))
                        .frame(width: 44, height: 44)
                    Image(systemName: "person.2.wave.2.fill")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(tint)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("Guest Wi-Fi")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(CalixTheme.Colors.textPrimary)
                        StatusPulseDot(
                            color: isOn ? CalixTheme.Colors.healthy : CalixTheme.Colors.textTertiary,
                            size: 6,
                            animate: isOn
                        )
                    }
                    Text(isOn
                         ? "Active with client isolation & separate guest subnet"
                         : "Enable isolated 2.4 GHz & 5 GHz networks for visitors")
                        .font(CalixTheme.Typography.caption)
                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                }

                Spacer(minLength: 0)
            }

            HStack(spacing: CalixTheme.Spacing.sm) {
                Button {
                    Haptics.medium()
                    Task {
                        await store.setGuestWiFiEnabled(!isOn, band: nil)
                        if store.errorMessage == nil { Haptics.success() } else { Haptics.error() }
                    }
                } label: {
                    Label(isOn ? "Disable Guest Wi-Fi" : "Enable Guest Wi-Fi", systemImage: isOn ? "wifi.slash" : "wifi")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                }
                .buttonStyle(.borderedProminent)
                .tint(isOn ? CalixTheme.Colors.critical : tint)
                .disabled(store.isBusy || store.guestSSIDs.isEmpty)
            }
        }
        .routerCard(
            padding: CalixTheme.Spacing.lg,
            cornerRadius: CalixTheme.Radius.lg,
            style: isOn ? .tinted(tint) : .standard
        )
    }

    private func ssidRowCard(_ config: SSIDConfig) -> some View {
        let bandPillKind: NetworkBandKind = config.band == .band5 ? .ghz5 : .ghz24
        let secEntry = securityEntry(for: config)

        return Button {
            Haptics.light()
            editingSSID = config
        } label: {
            VStack(alignment: .leading, spacing: CalixTheme.Spacing.sm) {
                HStack(alignment: .center, spacing: CalixTheme.Spacing.sm) {
                    StatusPulseDot(
                        color: config.isEnabled ? CalixTheme.Colors.healthy : CalixTheme.Colors.textTertiary,
                        size: 7,
                        animate: config.isEnabled
                    )

                    VStack(alignment: .leading, spacing: 2) {
                        Text(config.name.isEmpty ? "SSID #\(config.instanceIndex)" : config.name)
                            .font(CalixTheme.Typography.cardTitle)
                            .foregroundStyle(CalixTheme.Colors.textPrimary)
                            .lineLimit(1)

                        Text("\(config.roleLabel) · Index #\(config.instanceIndex)")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                    }

                    Spacer(minLength: CalixTheme.Spacing.xs)

                    if config.isEnabled, let secEntry {
                        Button {
                            Haptics.light()
                            qrTarget = QRShareTarget(
                                id: config.instanceIndex,
                                ssid: config.name,
                                password: secEntry.wpaPsk,
                                authMode: secEntry.authMode,
                                isHidden: !config.isBroadcastEnabled,
                                band: config.isGuest ? .guest : bandPillKind
                            )
                        } label: {
                            Image(systemName: "qrcode")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(CalixTheme.Colors.accent)
                                .frame(width: 32, height: 32)
                                .background(
                                    CalixTheme.Colors.accent.opacity(colorScheme == .dark ? 0.16 : 0.10),
                                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Share QR code for \(config.name)")
                    }

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(CalixTheme.Colors.textTertiary)
                }

                // Attribute badge strip
                HStack(spacing: CalixTheme.Spacing.xs) {
                    BandPill(bandPillKind, compact: true)

                    if config.isGuest {
                        BandPill(.guest, compact: true)
                    }

                    if !config.isEnabled {
                        attributePill("Disabled", color: CalixTheme.Colors.textSecondary)
                    } else {
                        if !config.isBroadcastEnabled {
                            attributePill("Hidden", color: CalixTheme.Colors.warning)
                        }
                        if config.isClientIsolationEnabled {
                            attributePill("Isolated", color: CalixTheme.Colors.bandGuest)
                        }
                        if !config.isPrimary && config.isSeparateGuestSubnetEnabled {
                            attributePill("Guest Subnet", color: CalixTheme.Colors.bandEthernet)
                        }
                        if (config.rateLimitEnabled ?? 0) == 1 {
                            attributePill("Rate Limited", color: CalixTheme.Colors.warning)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.md)
        }
        .buttonStyle(TactileCardButtonStyle())
    }

    private func attributePill(_ text: String, color: Color) -> some View {
        Text(text)
            .font(CalixTheme.Typography.badge)
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(color.opacity(colorScheme == .dark ? 0.18 : 0.11), in: Capsule())
    }

    private func securityEntry(for config: SSIDConfig) -> WirelessSecurityEntry? {
        let list = config.band == .band24 ? store.security24 : store.security5
        return list.first(where: { $0.instanceIndex == config.instanceIndex })
    }

    private func refreshSSIDs() async {
        await store.refreshWiFi(band: .band24)
        await store.refreshWiFi(band: .band5)
    }
}

// MARK: - SSID Editor Sheet

private struct SSIDEditorSheet: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var draft: SSIDConfig
    @State private var gateway: String
    @State private var startIP: String
    @State private var endIP: String
    @State private var mask: String
    @State private var upstreamKbps: Int
    @State private var downstreamKbps: Int
    @State private var clientLimit: Int

    init(config: SSIDConfig) {
        _draft = State(initialValue: config)
        _gateway = State(initialValue: config.trimmedGateway)
        _startIP = State(initialValue: config.trimmedStartIP)
        _endIP = State(initialValue: config.trimmedEndIP)
        _mask = State(initialValue: config.trimmedMask)
        _upstreamKbps = State(initialValue: config.upstreamLimit ?? 0)
        _downstreamKbps = State(initialValue: config.downstreamLimit ?? 0)
        _clientLimit = State(initialValue: max(1, config.clientLimits ?? 32))
    }

    private var trimmedName: String {
        draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isValid: Bool {
        if !draft.isEnabled { return true }
        return !trimmedName.isEmpty && trimmedName.count <= 32
    }

    private var isWAPMode: Bool {
        store.systemIdentity?.isWAPMode ?? false
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text("Role")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(draft.roleLabel) · \(draft.band.title)")
                            .fontWeight(.medium)
                    }

                    Toggle("SSID Enabled", isOn: $draft.isEnabled)
                } header: {
                    Text("Network Status")
                }

                if draft.isEnabled {
                    Section {
                        TextField("SSID Name (1–32 characters)", text: $draft.name)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()

                        Toggle("Broadcast SSID Name", isOn: $draft.isBroadcastEnabled)
                    } header: {
                        Text("Identity & Visibility")
                    } footer: {
                        Text(draft.isBroadcastEnabled
                             ? "Network name is visible to nearby Wi-Fi devices (\(trimmedName.count)/32 chars)."
                             : "Hidden SSID — clients must enter the exact network name manually.")
                    }

                    Section {
                        // Uses SSIDConfig.isClientIsolationEnabled which handles Calix inverted polarity
                        // (clientsIsolation == 0 => isolated ON, clientsIsolation == 1 => stations can talk).
                        Toggle("Client Isolation", isOn: $draft.isClientIsolationEnabled)

                        if draft.splitHorizon != nil {
                            Toggle(
                                "Split Horizon (WAN Only)",
                                isOn: Binding(
                                    get: { (draft.splitHorizon ?? 0) == 1 },
                                    set: { draft.splitHorizon = $0 ? 1 : 0 }
                                )
                            )
                        }
                    } header: {
                        Text("Station Isolation")
                    } footer: {
                        Text("When Client Isolation is enabled, wireless clients on this SSID cannot communicate directly with each other.")
                    }

                    if !draft.isPrimary {
                        Section {
                            Toggle(
                                "Separate Guest Subnet",
                                isOn: Binding(
                                    get: { draft.isSeparateGuestSubnetEnabled },
                                    set: { newVal in
                                        draft.isSeparateGuestSubnetEnabled = newVal
                                        if newVal {
                                            draft.l2bridge = 0
                                            if gateway.isEmpty { gateway = "192.168.9.1" }
                                            if startIP.isEmpty { startIP = "192.168.9.2" }
                                            if endIP.isEmpty { endIP = "192.168.9.254" }
                                            if mask.isEmpty { mask = "255.255.255.0" }
                                        }
                                    }
                                )
                            )
                            .disabled(isWAPMode || draft.l2bridge == 1)

                            if draft.isSeparateGuestSubnetEnabled && draft.l2bridge == 0 {
                                TextField("Gateway IP (e.g. 192.168.9.1)", text: $gateway)
                                    .keyboardType(.decimalPad)
                                    .font(CalixTheme.Typography.mono)
                                TextField("DHCP Start IP", text: $startIP)
                                    .keyboardType(.decimalPad)
                                    .font(CalixTheme.Typography.mono)
                                TextField("DHCP End IP", text: $endIP)
                                    .keyboardType(.decimalPad)
                                    .font(CalixTheme.Typography.mono)
                                TextField("Subnet Mask", text: $mask)
                                    .keyboardType(.decimalPad)
                                    .font(CalixTheme.Typography.mono)
                            }

                            Toggle(
                                "L2 Bridge Mode",
                                isOn: Binding(
                                    get: { draft.l2bridge == 1 },
                                    set: { newVal in
                                        draft.l2bridge = newVal ? 1 : 0
                                        if newVal {
                                            draft.isSeparateGuestSubnetEnabled = false
                                            if draft.communitywifi != nil {
                                                draft.communitywifi = 0
                                            }
                                        }
                                    }
                                )
                            )
                        } header: {
                            Text("Guest Subnet & Routing")
                        } footer: {
                            Text(isWAPMode
                                 ? "Separate Guest Subnet is unavailable while the gateway operates in WAP mode."
                                 : "Isolates guest devices onto a dedicated LAN subnet separate from your main network.")
                        }
                    }

                    if !draft.isPrimary && draft.communitywifi != nil {
                        Section {
                            Toggle(
                                "Community Wi-Fi / Rate Controls",
                                isOn: Binding(
                                    get: { (draft.communitywifi ?? 0) == 1 },
                                    set: { newVal in
                                        draft.communitywifi = newVal ? 1 : 0
                                        if newVal { draft.l2bridge = 0 }
                                    }
                                )
                            )

                            if (draft.communitywifi ?? 0) == 1 {
                                Stepper("Max Clients: \(clientLimit)", value: $clientLimit, in: 1...64)

                                Toggle(
                                    "Enable Bandwidth Rate Limit",
                                    isOn: Binding(
                                        get: { (draft.rateLimitEnabled ?? 0) == 1 },
                                        set: { draft.rateLimitEnabled = $0 ? 1 : 0 }
                                    )
                                )

                                if (draft.rateLimitEnabled ?? 0) == 1 {
                                    HStack {
                                        Text("Downstream (Kbps)")
                                        Spacer()
                                        TextField("0", value: $downstreamKbps, format: .number)
                                            .keyboardType(.numberPad)
                                            .multilineTextAlignment(.trailing)
                                            .font(CalixTheme.Typography.mono)
                                    }
                                    HStack {
                                        Text("Upstream (Kbps)")
                                        Spacer()
                                        TextField("0", value: $upstreamKbps, format: .number)
                                            .keyboardType(.numberPad)
                                            .multilineTextAlignment(.trailing)
                                            .font(CalixTheme.Typography.mono)
                                    }
                                }
                            }
                        } header: {
                            Text("Bandwidth & Client Limits")
                        }
                    }
                }
            }
            .navigationTitle("Edit SSID")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saveChanges()
                    }
                    .fontWeight(.semibold)
                    .disabled(store.isBusy || !isValid)
                }
            }
        }
    }

    private func saveChanges() {
        Haptics.medium()
        var updated = draft
        updated.name = trimmedName
        if !updated.isPrimary && updated.isSeparateGuestSubnetEnabled {
            updated.gateway = gateway.trimmingCharacters(in: .whitespacesAndNewlines)
            updated.startIP = startIP.trimmingCharacters(in: .whitespacesAndNewlines)
            updated.endIP = endIP.trimmingCharacters(in: .whitespacesAndNewlines)
            updated.mask = mask.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if updated.communitywifi == 1 {
            updated.clientLimits = clientLimit
            updated.upstreamLimit = max(0, upstreamKbps)
            updated.downstreamLimit = max(0, downstreamKbps)
        }
        Task {
            await store.saveSSIDConfig(updated)
            if store.errorMessage == nil {
                Haptics.success()
                dismiss()
            } else {
                Haptics.error()
            }
        }
    }
}

// MARK: - 2. Wireless Analyzer View

struct WirelessAnalyzerView: View {
    enum AnalyzerBandFilter: String, CaseIterable, Identifiable, Sendable {
        case all = "All Bands"
        case band5 = "5 GHz"
        case band24 = "2.4 GHz"

        var id: String { rawValue }
    }

    @Environment(RouterStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var bandFilter: AnalyzerBandFilter = .all

    private var deviceNameByMAC: [String: String] {
        Dictionary(
            store.devices.map { ($0.macAddress.lowercased(), $0.displayName) },
            uniquingKeysWith: { first, _ in first }
        )
    }

    private var ssidBandLookup: [String: NetworkBandKind] {
        var map: [String: NetworkBandKind] = [:]
        for status in store.ssidStatuses {
            map[status.ssid.lowercased()] = status.is5GHz ? .ghz5 : .ghz24
        }
        for cfg in store.allSSIDConfigs {
            if cfg.isGuest {
                map[cfg.name.lowercased()] = .guest
            } else {
                map[cfg.name.lowercased()] = cfg.band == .band5 ? .ghz5 : .ghz24
            }
        }
        return map
    }

    private func bandKind(for client: AssociatedWiFiClient) -> NetworkBandKind {
        if let known = ssidBandLookup[client.ssid.lowercased()] {
            return known
        }
        if client.ssid.localizedCaseInsensitiveContains("guest") {
            return .guest
        }
        if client.ssid.localizedCaseInsensitiveContains("5g")
            || (client.protocol?.localizedCaseInsensitiveContains("ac") ?? false) {
            return .ghz5
        }
        return .ghz24
    }

    private func is5GHzClient(_ client: AssociatedWiFiClient) -> Bool {
        if let status = store.ssidStatuses.first(where: { $0.ssid.caseInsensitiveCompare(client.ssid) == .orderedSame }) {
            return status.is5GHz
        }
        if let cfg = store.allSSIDConfigs.first(where: { $0.name.caseInsensitiveCompare(client.ssid) == .orderedSame }) {
            return cfg.band == .band5
        }
        return client.ssid.localizedCaseInsensitiveContains("5g")
            || (client.protocol?.localizedCaseInsensitiveContains("ac") ?? false)
    }

    private func displayName(for client: AssociatedWiFiClient) -> String {
        if let raw = client.name?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty {
            return raw
        }
        if let matched = deviceNameByMAC[client.mac.lowercased()], !matched.isEmpty {
            return matched
        }
        return client.ip.isEmpty ? client.mac.uppercased() : client.ip
    }

    private var filteredClients: [AssociatedWiFiClient] {
        let base = store.associatedWiFi.filter { client in
            switch bandFilter {
            case .all: return true
            case .band5: return is5GHzClient(client)
            case .band24: return !is5GHzClient(client)
            }
        }
        return base.sorted { ($0.sigStrength ?? -100) > ($1.sigStrength ?? -100) }
    }

    private var chartSamples: [SignalClientSample] {
        filteredClients.compactMap { client in
            guard let rssi = client.sigStrength else { return nil }
            return SignalClientSample(
                id: client.id,
                name: displayName(for: client),
                rssi: rssi,
                band: bandKind(for: client)
            )
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: CalixTheme.Spacing.lg) {
                Picker("Band Filter", selection: $bandFilter) {
                    ForEach(AnalyzerBandFilter.allCases) { option in
                        Text(option.rawValue).tag(option)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: bandFilter) { _, _ in
                    Haptics.selection()
                }

                // Radio RF Telemetry Summary Cards
                if bandFilter != .band24, let rf5 = store.radioTelemetry5 {
                    radioRFTelemetryCard(title: "5 GHz Radio RF Telemetry", band: .ghz5, telemetry: rf5)
                }
                if bandFilter != .band5, let rf24 = store.radioTelemetry24 {
                    radioRFTelemetryCard(title: "2.4 GHz Radio RF Telemetry", band: .ghz24, telemetry: rf24)
                }

                // Signal Histogram Chart from DesignSystem
                SignalHistogramChart(
                    title: "Client Signal Quality",
                    subtitle: "\(filteredClients.count) associated wireless station\(filteredClients.count == 1 ? "" : "s")",
                    clients: chartSamples
                )

                // Per-Client Analyzer Cards
                VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                    CalixSectionHeader(
                        "Associated Stations (\(filteredClients.count))",
                        systemImage: "antenna.radiowaves.left.and.right",
                        subtitle: "Live PHY rates, airtime utilization & 802.11v telemetry"
                    )

                    if filteredClients.isEmpty {
                        EmptyStateCard(
                            title: "No Associated Wi-Fi Clients",
                            message: "No wireless devices are currently associated on the selected band.",
                            systemImage: "wifi.slash",
                            actionTitle: "Refresh Analyzer"
                        ) {
                            Task { await refreshAnalyzer() }
                        }
                    } else {
                        ForEach(filteredClients) { client in
                            analyzerClientCard(client)
                        }
                    }
                }
            }
            .padding(.horizontal, CalixTheme.Spacing.lg)
            .padding(.vertical, CalixTheme.Spacing.md)
        }
        .routerCanvasBackground()
        .navigationTitle("Wireless Analyzer")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Haptics.light()
                    Task { await refreshAnalyzer() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .disabled(store.isBusy)
                .accessibilityLabel("Refresh wireless analyzer")
            }
        }
        .refreshable {
            await refreshAnalyzer()
        }
        .task {
            if store.radioTelemetry5 == nil || store.radioTelemetry24 == nil {
                await refreshAnalyzer()
            }
        }
    }

    private func radioRFTelemetryCard(title: String, band: NetworkBandKind, telemetry: RadioRFTelemetry) -> some View {
        let freePct = max(0, min(100, telemetry.channelFreePercent))
        let utilPct = max(0, min(100, telemetry.channelUtilizationPercent))
        let interfPct = max(0, min(100, telemetry.channelInterferencePercent))
        let total = max(freePct + utilPct + interfPct, 1)

        return VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            HStack {
                BandPill(band)
                Spacer()
                Text("Ch \(telemetry.operatingChannel ?? 0)\(telemetry.isAutoChannel ? " Auto" : "") · \(telemetry.channelBandwidth ?? 20) MHz · 802.11\(telemetry.wirelessMode ?? "n")")
                    .font(CalixTheme.Typography.monoCaption)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
            }

            // Segmented Airtime Bar
            VStack(alignment: .leading, spacing: CalixTheme.Spacing.xs) {
                GeometryReader { geo in
                    HStack(spacing: 2) {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(CalixTheme.Colors.healthy)
                            .frame(width: max(4, geo.size.width * (freePct / total)))
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(band.color)
                            .frame(width: max(utilPct > 0 ? 4 : 0, geo.size.width * (utilPct / total)))
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(CalixTheme.Colors.critical)
                            .frame(width: max(interfPct > 0 ? 4 : 0, geo.size.width * (interfPct / total)))
                    }
                }
                .frame(height: 10)
                .clipShape(Capsule())

                HStack(spacing: CalixTheme.Spacing.md) {
                    airtimeLegend(label: "Free", value: freePct, color: CalixTheme.Colors.healthy)
                    airtimeLegend(label: "Utilized", value: utilPct, color: band.color)
                    airtimeLegend(label: "Interference", value: interfPct, color: CalixTheme.Colors.critical)
                }
            }

            HStack(spacing: CalixTheme.Spacing.sm) {
                rfCounterChip(label: "TX PKTS", value: TelemetryFormatter.abbreviatedCount(telemetry.wirelessPacketsSent ?? 0))
                rfCounterChip(label: "RX PKTS", value: TelemetryFormatter.abbreviatedCount(telemetry.wirelessPacketsReceived ?? 0))
                rfCounterChip(
                    label: "DROPPED",
                    value: TelemetryFormatter.abbreviatedCount(telemetry.wirelessPacketsDropped ?? 0),
                    tint: (telemetry.wirelessPacketsDropped ?? 0) > 1000 ? CalixTheme.Colors.warning : CalixTheme.Colors.textPrimary
                )
            }
        }
        .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.md, style: .tinted(band.color))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), channel \(telemetry.operatingChannel ?? 0), \(String(format: "%.1f", freePct)) percent free, \(String(format: "%.1f", utilPct)) percent utilized")
    }

    private func airtimeLegend(label: String, value: Double, color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text("\(label) \(String(format: "%.1f%%", value))")
                .font(CalixTheme.Typography.monoCaption)
                .foregroundStyle(CalixTheme.Colors.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private func rfCounterChip(label: String, value: String, tint: Color = CalixTheme.Colors.textPrimary) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .tracking(0.5)
                .foregroundStyle(CalixTheme.Colors.textTertiary)
            Text(value)
                .font(.system(.footnote, design: .rounded, weight: .semibold))
                .monospacedDigit()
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

    private func analyzerClientCard(_ client: AssociatedWiFiClient) -> some View {
        let name = displayName(for: client)
        let kind = bandKind(for: client)
        let retries = client.txRetries ?? 0

        return VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            HStack(alignment: .top, spacing: CalixTheme.Spacing.sm) {
                Image(systemName: client.iconType.systemImage)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(kind.color)
                    .frame(width: 36, height: 36)
                    .background(
                        kind.color.opacity(colorScheme == .dark ? 0.18 : 0.12),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(CalixTheme.Typography.cardTitle)
                        .foregroundStyle(CalixTheme.Colors.textPrimary)
                        .lineLimit(1)
                    Text("\(client.ip) · \(client.mac.uppercased())")
                        .font(CalixTheme.Typography.monoCaption)
                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: CalixTheme.Spacing.xs)

                SignalStrengthBadge(rssi: client.sigStrength, style: .detailed)
            }

            // SSID / Protocol / 802.11v Badges
            HStack(spacing: CalixTheme.Spacing.xs) {
                BandPill(kind, compact: true)

                Text(client.ssid)
                    .font(CalixTheme.Typography.badge)
                    .foregroundStyle(CalixTheme.Colors.textPrimary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(CalixTheme.Colors.cardSurfaceElevated, in: Capsule())
                    .lineLimit(1)

                if let proto = client.protocol, !proto.isEmpty {
                    Text("802.11\(proto)")
                        .font(CalixTheme.Typography.badge)
                        .foregroundStyle(CalixTheme.Colors.accent)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(CalixTheme.Colors.accent.opacity(colorScheme == .dark ? 0.18 : 0.11), in: Capsule())
                }

                if client.supports80211v {
                    Label("802.11v", systemImage: "arrow.left.arrow.right.circle.fill")
                        .font(CalixTheme.Typography.badge)
                        .foregroundStyle(CalixTheme.Colors.healthy)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(CalixTheme.Colors.healthy.opacity(colorScheme == .dark ? 0.18 : 0.11), in: Capsule())
                }
            }

            // Telemetry Metrics Grid
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: CalixTheme.Spacing.xs),
                    GridItem(.flexible(), spacing: CalixTheme.Spacing.xs),
                    GridItem(.flexible(), spacing: CalixTheme.Spacing.xs)
                ],
                spacing: CalixTheme.Spacing.xs
            ) {
                rfCounterChip(
                    label: "PHY DOWN / UP",
                    value: "↓\(client.dsDataRate ?? 0) / ↑\(client.usDataRate ?? 0)M",
                    tint: kind.color
                )
                rfCounterChip(
                    label: "AIRTIME",
                    value: client.channelUtilizationPercent.map { String(format: "%.1f%%", $0) } ?? "—"
                )
                rfCounterChip(
                    label: "TX RETRIES",
                    value: "\(retries)",
                    tint: retries > 25 ? CalixTheme.Colors.warning : CalixTheme.Colors.textPrimary
                )
                if let mbps = client.throughputMbps {
                    rfCounterChip(
                        label: "LIVE RATE",
                        value: mbps >= 1.0 ? String(format: "%.1f Mbps", mbps) : String(format: "%.0f Kbps", mbps * 1000)
                    )
                }
                if let uptime = client.uptime {
                    rfCounterChip(label: "SESSION", value: Self.formatDuration(seconds: uptime))
                }
                rfCounterChip(
                    label: "BSS TRANS",
                    value: client.supports80211v ? "Supported" : "Legacy",
                    tint: client.supports80211v ? CalixTheme.Colors.healthy : CalixTheme.Colors.textSecondary
                )
            }
        }
        .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.md)
    }

    private func refreshAnalyzer() async {
        await store.refreshWiFi(band: .band5)
        await store.refreshWiFi(band: .band24)
        await store.refreshDevices()
    }

    private static func formatDuration(seconds: Int) -> String {
        let clamped = max(0, seconds)
        let days = clamped / 86_400
        let hours = (clamped % 86_400) / 3_600
        let mins = (clamped % 3_600) / 60
        let secs = clamped % 60
        if days > 0 { return "\(days)d \(hours)h" }
        if hours > 0 { return "\(hours)h \(mins)m" }
        if mins > 0 { return "\(mins)m \(secs)s" }
        return "\(secs)s"
    }
}

// MARK: - 3. WPS Push-Button Control View

struct WPSControlView: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var ringPulse = false

    private var statusColor: Color {
        if store.isWPSActive {
            return CalixTheme.Colors.band5GHz
        }
        switch store.wpsSessionStatus {
        case .attached: return CalixTheme.Colors.healthy
        case .idleOrInProgress: return CalixTheme.Colors.band5GHz
        case .overlapError: return CalixTheme.Colors.warning
        case .failedOrTimeout: return CalixTheme.Colors.critical
        case nil: return store.wpsEnabled ? CalixTheme.Colors.accent : CalixTheme.Colors.textSecondary
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: CalixTheme.Spacing.lg) {
                if let error = store.errorMessage {
                    ErrorBanner(
                        message: error,
                        title: "WPS Error",
                        onDismiss: { store.clearError() }
                    )
                }

                // Master Enable Card
                VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                    CalixSectionHeader(
                        "Wi-Fi Protected Setup",
                        systemImage: "dot.radiowaves.left.and.right",
                        subtitle: "Control push-button pairing availability"
                    )

                    Toggle(
                        isOn: Binding(
                            get: { store.wpsEnabled },
                            set: { newValue in
                                Haptics.medium()
                                Task {
                                    await store.setWPSEnabled(newValue)
                                    if store.errorMessage == nil { Haptics.success() } else { Haptics.error() }
                                }
                            }
                        )
                    ) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Enable WPS Service")
                                .font(CalixTheme.Typography.body)
                            Text(store.wpsEnabled
                                 ? "Push-button pairing is enabled on this gateway"
                                 : "Disabled (recommended when not actively pairing devices)")
                                .font(CalixTheme.Typography.caption)
                                .foregroundStyle(CalixTheme.Colors.textSecondary)
                        }
                    }
                    .tint(CalixTheme.Colors.accent)
                    .disabled(store.isBusy || store.isWPSActive)
                }
                .routerCard()

                // Push-Button Pairing Hero Card
                VStack(spacing: CalixTheme.Spacing.lg) {
                    ZStack {
                        if store.isWPSActive && !reduceMotion {
                            Circle()
                                .stroke(statusColor.opacity(0.35), lineWidth: 3)
                                .frame(width: 112, height: 112)
                                .scaleEffect(ringPulse ? 1.28 : 0.85)
                                .opacity(ringPulse ? 0.0 : 0.85)
                                .animation(.easeOut(duration: 1.6).repeatForever(autoreverses: false), value: ringPulse)
                        }

                        Circle()
                            .fill(statusColor.opacity(colorScheme == .dark ? 0.22 : 0.12))
                            .frame(width: 96, height: 96)

                        Image(systemName: wpsStatusSymbol)
                            .font(.system(size: 38, weight: .semibold))
                            .foregroundStyle(statusColor)
                            .symbolEffect(.pulse, isActive: store.isWPSActive && !reduceMotion)
                    }
                    .padding(.top, CalixTheme.Spacing.sm)
                    .onChange(of: store.isWPSActive) { _, active in
                        ringPulse = active
                    }
                    .onAppear {
                        ringPulse = store.isWPSActive
                    }

                    VStack(spacing: CalixTheme.Spacing.xs) {
                        Text(store.isWPSActive ? "Listening for WPS Device…" : (store.wpsSessionStatus?.label ?? (store.wpsEnabled ? "Ready to Pair" : "WPS Disabled")))
                            .font(.title3.weight(.bold))
                            .foregroundStyle(CalixTheme.Colors.textPrimary)
                            .multilineTextAlignment(.center)

                        Text(store.isWPSActive
                             ? "Press the physical WPS button on your wireless printer, extender, or client device now (2-minute window)."
                             : "Use Push-Button Configuration (PBC) to connect WPS-compatible devices without typing a passphrase.")
                            .font(CalixTheme.Typography.cardSubtitle)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                            .multilineTextAlignment(.center)
                    }

                    Button {
                        Haptics.heavy()
                        Task {
                            await store.startWPSSession()
                            if store.wpsSessionStatus == .attached {
                                Haptics.success()
                            } else if store.wpsSessionStatus == .failedOrTimeout || store.wpsSessionStatus == .overlapError {
                                Haptics.warning()
                            }
                        }
                    } label: {
                        HStack(spacing: CalixTheme.Spacing.sm) {
                            if store.isWPSActive {
                                ProgressView().controlSize(.small).tint(.white)
                                Text("Pairing Window Active…")
                            } else {
                                Image(systemName: "button.programmable")
                                Text("Start WPS Push-Button")
                            }
                        }
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(statusColor)
                    .disabled(!store.wpsEnabled || store.isWPSActive || store.isBusy)
                }
                .routerCard(
                    padding: CalixTheme.Spacing.xl,
                    cornerRadius: CalixTheme.Radius.xl,
                    style: store.isWPSActive ? .tinted(statusColor) : .standard
                )

                // Security Note
                HStack(alignment: .top, spacing: CalixTheme.Spacing.sm) {
                    Image(systemName: "shield.lefthalf.filled")
                        .foregroundStyle(CalixTheme.Colors.warning)
                        .padding(.top, 2)
                    Text("Security tip: Turn WPS off after pairing legacy printers or extenders to minimize your wireless attack surface.")
                        .font(CalixTheme.Typography.caption)
                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.md, style: .elevated)
            }
            .padding(.horizontal, CalixTheme.Spacing.lg)
            .padding(.vertical, CalixTheme.Spacing.md)
        }
        .routerCanvasBackground()
        .navigationTitle("WPS Pairing")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await store.refreshWiFiExtras()
        }
        .task {
            await store.refreshWiFiExtras()
        }
    }

    private var wpsStatusSymbol: String {
        if store.isWPSActive { return "dot.radiowaves.left.and.right" }
        switch store.wpsSessionStatus {
        case .attached: return "checkmark.circle.fill"
        case .overlapError: return "exclamationmark.triangle.fill"
        case .failedOrTimeout: return "xmark.circle.fill"
        default: return store.wpsEnabled ? "wifi.circle.fill" : "wifi.slash"
        }
    }
}

// MARK: - 4. MAC Authentication Filter View

struct MACFilterView: View {
    enum UIFilterMode: String, CaseIterable, Identifiable, Sendable {
        case disabled = "Disabled"
        case allow = "Allow Only"
        case deny = "Block Listed"

        var id: String { rawValue }
    }

    @Environment(RouterStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedBand: WiFiBand = .band5
    @State private var selectedInstanceIndex: Int?
    @State private var filterMode: UIFilterMode = .disabled
    @State private var configuredMACs: [String] = []
    @State private var hasUnsavedChanges = false
    @State private var showAddSheet = false

    private var bandConfigs: [MACFilterSSIDConfig] {
        selectedBand == .band24 ? store.macFilters24 : store.macFilters5
    }

    private var activeConfig: MACFilterSSIDConfig? {
        if let idx = selectedInstanceIndex,
           let match = bandConfigs.first(where: { $0.instanceIndex == idx }) {
            return match
        }
        return bandConfigs.first
    }

    private var deviceMetadataByMAC: [String: (name: String, ip: String, icon: DeviceIconType)] {
        var map: [String: (String, String, DeviceIconType)] = [:]
        if let cfg = activeConfig {
            for dev in cfg.devices {
                let icon = DeviceIconType(rawValue: dev.iconIndex) ?? .computer
                map[dev.macAddress.lowercased()] = (dev.displayName, dev.ipAddress, icon)
            }
        }
        for dev in store.devices {
            map[dev.macAddress.lowercased()] = (dev.displayName, dev.ipAddress, dev.iconType)
        }
        return map
    }

    private var canApply: Bool {
        guard activeConfig != nil else { return false }
        if filterMode == .disabled { return true }
        return !configuredMACs.isEmpty
    }

    var body: some View {
        List {
            if let error = store.errorMessage {
                Section {
                    ErrorBanner(
                        message: error,
                        title: "MAC Filter Error",
                        onDismiss: { store.clearError() }
                    )
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }

            Section {
                Picker("Band", selection: $selectedBand) {
                    ForEach(WiFiBand.allCases) { band in
                        Text(band.title).tag(band)
                    }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))

                if bandConfigs.count > 1 {
                    Picker(
                        "Target SSID",
                        selection: Binding(
                            get: { activeConfig?.instanceIndex ?? bandConfigs.first?.instanceIndex ?? selectedBand.defaultInstanceIndex },
                            set: { newIdx in
                                selectedInstanceIndex = newIdx
                                Haptics.selection()
                                syncFromActiveConfig()
                            }
                        )
                    ) {
                        ForEach(bandConfigs) { cfg in
                            Text(cfg.ssidName.isEmpty ? "SSID #\(cfg.instanceIndex)" : cfg.ssidName)
                                .tag(cfg.instanceIndex)
                        }
                    }
                } else if let cfg = activeConfig {
                    LabeledContent("SSID", value: cfg.ssidName)
                }
            } header: {
                Text("Band & Network")
            }

            Section {
                Picker("Filter Mode", selection: $filterMode) {
                    ForEach(UIFilterMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: filterMode) { _, newMode in
                    Haptics.selection()
                    hasUnsavedChanges = true
                    if let cfg = activeConfig, configuredMACs.isEmpty {
                        switch newMode {
                        case .allow:
                            configuredMACs = cfg.devices.filter { $0.inAllowList == 1 }.map { $0.macAddress.lowercased() }
                        case .deny:
                            configuredMACs = cfg.devices.filter { $0.inDenyList == 1 }.map { $0.macAddress.lowercased() }
                        case .disabled:
                            break
                        }
                    }
                }

                if filterMode == .allow {
                    HStack(alignment: .top, spacing: CalixTheme.Spacing.sm) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(CalixTheme.Colors.warning)
                        Text("Allow Only (Whitelist) blocks every wireless device not listed below. Ensure your own phone or Mac is included before applying.")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                    }
                } else if filterMode == .deny {
                    Text("Listed MAC addresses will be prevented from associating with this SSID.")
                        .font(CalixTheme.Typography.caption)
                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                } else {
                    Text("MAC address filtering is disabled for this SSID.")
                        .font(CalixTheme.Typography.caption)
                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                }
            } header: {
                Text("Access Policy")
            }

            if filterMode != .disabled {
                Section {
                    if configuredMACs.isEmpty {
                        VStack(spacing: CalixTheme.Spacing.xs) {
                            Text("No MAC Addresses Listed")
                                .font(CalixTheme.Typography.cardTitle)
                            Text("Add at least one MAC address to enable \(filterMode.rawValue) filtering.")
                                .font(CalixTheme.Typography.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, CalixTheme.Spacing.md)
                    } else {
                        ForEach(configuredMACs, id: \.self) { mac in
                            let meta = deviceMetadataByMAC[mac.lowercased()]
                            HStack(spacing: CalixTheme.Spacing.md) {
                                Image(systemName: meta?.icon.systemImage ?? "network")
                                    .foregroundStyle(filterMode == .allow ? CalixTheme.Colors.healthy : CalixTheme.Colors.critical)
                                    .frame(width: 24)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(meta?.name ?? mac.uppercased())
                                        .font(CalixTheme.Typography.cardTitle)
                                    HStack(spacing: 6) {
                                        Text(mac.uppercased())
                                            .font(CalixTheme.Typography.monoCaption)
                                            .foregroundStyle(.secondary)
                                        if let ip = meta?.ip, !ip.isEmpty {
                                            Text("· \(ip)")
                                                .font(CalixTheme.Typography.monoCaption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }

                                Spacer()
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    Haptics.light()
                                    configuredMACs.removeAll { $0.caseInsensitiveCompare(mac) == .orderedSame }
                                    hasUnsavedChanges = true
                                } label: {
                                    Label("Remove", systemImage: "trash")
                                }
                            }
                        }
                    }

                    Button {
                        Haptics.light()
                        showAddSheet = true
                    } label: {
                        Label("Add Device or MAC Address", systemImage: "plus.circle.fill")
                            .fontWeight(.medium)
                    }
                } header: {
                    HStack {
                        Text(filterMode == .allow ? "Allowed Devices (\(configuredMACs.count))" : "Blocked Devices (\(configuredMACs.count))")
                        Spacer()
                    }
                }
            }

            Section {
                Button {
                    applyMACFilter()
                } label: {
                    HStack {
                        Spacer()
                        if store.isBusy {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "checkmark.shield.fill")
                        }
                        Text(hasUnsavedChanges ? "Apply MAC Filter Changes" : "Apply MAC Filter")
                            .fontWeight(.semibold)
                        Spacer()
                    }
                }
                .disabled(store.isBusy || !canApply)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .routerCanvasBackground()
        .navigationTitle("MAC Filter / ACL")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Haptics.light()
                    showAddSheet = true
                } label: {
                    Image(systemName: "plus")
                }
                .disabled(activeConfig == nil)
                .accessibilityLabel("Add MAC address")
            }
        }
        .refreshable {
            await store.refreshWiFi(band: selectedBand)
            syncFromActiveConfig()
        }
        .onAppear {
            syncFromActiveConfig()
        }
        .task {
            if bandConfigs.isEmpty {
                await store.refreshWiFi(band: selectedBand)
                syncFromActiveConfig()
            }
        }
        .onChange(of: selectedBand) { _, _ in
            Haptics.selection()
            selectedInstanceIndex = nil
            Task {
                if bandConfigs.isEmpty {
                    await store.refreshWiFi(band: selectedBand)
                }
                syncFromActiveConfig()
            }
        }
        .sheet(isPresented: $showAddSheet) {
            AddMACFilterSheet(
                existingMACs: Set(configuredMACs.map { $0.lowercased() }),
                filterDevices: activeConfig?.devices ?? []
            ) { newMAC in
                let normalized = newMAC.lowercased()
                if !configuredMACs.contains(where: { $0.lowercased() == normalized }) {
                    configuredMACs.append(normalized)
                    if filterMode == .disabled {
                        filterMode = .deny
                    }
                    hasUnsavedChanges = true
                }
            }
        }
    }

    private func syncFromActiveConfig() {
        guard let cfg = activeConfig else {
            filterMode = .disabled
            configuredMACs = []
            hasUnsavedChanges = false
            return
        }
        if !cfg.isEnabled {
            filterMode = .disabled
            configuredMACs = cfg.activeMACAddresses.map { $0.lowercased() }
        } else {
            filterMode = cfg.mode == .allow ? .allow : .deny
            configuredMACs = cfg.activeMACAddresses.map { $0.lowercased() }
        }
        hasUnsavedChanges = false
    }

    private func applyMACFilter() {
        guard let cfg = activeConfig else { return }
        Haptics.medium()
        let enabled = filterMode != .disabled && !configuredMACs.isEmpty
        let apiMode: MACFilterMode = filterMode == .allow ? .allow : .deny
        let macsToSend = enabled ? configuredMACs : []

        Task {
            await store.saveMACFilter(
                band: selectedBand,
                instanceIndex: cfg.instanceIndex,
                enabled: enabled,
                mode: apiMode,
                macAddresses: macsToSend
            )
            if store.errorMessage == nil {
                Haptics.success()
                hasUnsavedChanges = false
                syncFromActiveConfig()
            } else {
                Haptics.error()
            }
        }
    }
}

// MARK: - Add MAC Filter Sheet

private struct AddMACFilterSheet: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let existingMACs: Set<String>
    let filterDevices: [MACFilterDeviceEntry]
    let onAdd: (String) -> Void

    @State private var manualMAC = ""
    @State private var searchText = ""

    private struct CandidateDevice: Identifiable, Sendable {
        let mac: String
        let name: String
        let ip: String
        let icon: DeviceIconType
        let isOnline: Bool

        var id: String { mac.lowercased() }
    }

    private var candidateDevices: [CandidateDevice] {
        var byMAC: [String: CandidateDevice] = [:]
        for dev in filterDevices {
            let key = dev.macAddress.lowercased()
            guard !existingMACs.contains(key) else { continue }
            byMAC[key] = CandidateDevice(
                mac: key,
                name: dev.displayName,
                ip: dev.ipAddress,
                icon: DeviceIconType(rawValue: dev.iconIndex) ?? .computer,
                isOnline: false
            )
        }
        for dev in store.devices {
            let key = dev.macAddress.lowercased()
            guard !existingMACs.contains(key) else { continue }
            byMAC[key] = CandidateDevice(
                mac: key,
                name: dev.displayName,
                ip: dev.ipAddress,
                icon: dev.iconType,
                isOnline: dev.isOnline
            )
        }
        let all = Array(byMAC.values).sorted { lhs, rhs in
            if lhs.isOnline != rhs.isOnline { return lhs.isOnline }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
        guard !searchText.isEmpty else { return all }
        let q = searchText.lowercased()
        return all.filter {
            $0.name.lowercased().contains(q)
                || $0.mac.contains(q)
                || $0.ip.contains(q)
        }
    }

    private var normalizedManualMAC: String? {
        let hex = manualMAC
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ":", with: "")
            .replacingOccurrences(of: "-", with: "")
            .lowercased()
        guard hex.count == 12, hex.allSatisfy({ $0.isHexDigit }) else { return nil }
        var pairs: [String] = []
        var idx = hex.startIndex
        for _ in 0..<6 {
            let next = hex.index(idx, offsetBy: 2)
            pairs.append(String(hex[idx..<next]))
            idx = next
        }
        return pairs.joined(separator: ":")
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("AA:BB:CC:DD:EE:FF", text: $manualMAC)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .font(CalixTheme.Typography.mono)

                        Button("Add") {
                            guard let valid = normalizedManualMAC else { return }
                            Haptics.success()
                            onAdd(valid)
                            dismiss()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(normalizedManualMAC == nil)
                    }
                } header: {
                    Text("Manual MAC Address")
                } footer: {
                    Text("Accepts colon-separated, dash-separated, or 12-character hex MAC addresses.")
                }

                Section("Quick-Pick Connected Device (\(candidateDevices.count))") {
                    if candidateDevices.isEmpty {
                        Text("No additional devices available to pick.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(candidateDevices) { device in
                            Button {
                                Haptics.success()
                                onAdd(device.mac)
                                dismiss()
                            } label: {
                                HStack(spacing: CalixTheme.Spacing.md) {
                                    Image(systemName: device.icon.systemImage)
                                        .foregroundStyle(device.isOnline ? CalixTheme.Colors.accent : .secondary)
                                        .frame(width: 24)

                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(device.name)
                                                .font(CalixTheme.Typography.cardTitle)
                                                .foregroundStyle(CalixTheme.Colors.textPrimary)
                                            if device.isOnline {
                                                Circle()
                                                    .fill(CalixTheme.Colors.healthy)
                                                    .frame(width: 6, height: 6)
                                            }
                                        }
                                        Text("\(device.mac.uppercased()) · \(device.ip)")
                                            .font(CalixTheme.Typography.monoCaption)
                                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                                    }

                                    Spacer()

                                    Image(systemName: "plus.circle.fill")
                                        .foregroundStyle(CalixTheme.Colors.accent)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .searchable(text: $searchText, prompt: "Filter devices by name, IP, or MAC")
            .navigationTitle("Add MAC Entry")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

// MARK: - 5. Advanced Radio View (Country Code, 802.11v & Quick Wireless / Soniq)

struct AdvancedRadioView: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var countryCode = "US"
    @State private var non11vSteering = false
    @State private var showCountryConfirm = false

    private var availableCountries: [String] {
        let list = store.advancedRadio?.supportedCountryList ?? ["US", "CA", "AU"]
        if !list.contains(countryCode), !countryCode.isEmpty {
            return list + [countryCode]
        }
        return list
    }

    private var countryChanged: Bool {
        guard let current = store.advancedRadio?.countryCode else { return false }
        return current != countryCode
    }

    var body: some View {
        ScrollView {
            VStack(spacing: CalixTheme.Spacing.lg) {
                if let error = store.errorMessage {
                    ErrorBanner(
                        message: error,
                        title: "Advanced Radio Error",
                        onDismiss: { store.clearError() }
                    )
                }

                // Country Code & Regulatory Domain Card
                VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                    CalixSectionHeader(
                        "Regulatory Domain & 802.11v",
                        systemImage: "globe.americas.fill",
                        subtitle: "Country channel rules & client band steering"
                    )

                    VStack(spacing: CalixTheme.Spacing.md) {
                        HStack {
                            Text("Country Code")
                                .font(CalixTheme.Typography.body)
                            Spacer()
                            Picker("Country Code", selection: $countryCode) {
                                ForEach(availableCountries, id: \.self) { code in
                                    Text(Self.countryDisplayName(for: code)).tag(code)
                                }
                            }
                            .pickerStyle(.menu)
                            .tint(CalixTheme.Colors.accent)
                        }

                        if countryChanged {
                            HStack(alignment: .top, spacing: CalixTheme.Spacing.sm) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(CalixTheme.Colors.warning)
                                Text("Changing the country code re-initializes both 2.4 GHz and 5 GHz radios and momentarily disconnects Wi-Fi clients.")
                                    .font(CalixTheme.Typography.caption)
                                    .foregroundStyle(CalixTheme.Colors.textSecondary)
                            }
                            .padding(CalixTheme.Spacing.sm)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                CalixTheme.Colors.warning.opacity(colorScheme == .dark ? 0.16 : 0.10),
                                in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
                            )
                        }

                        Divider().overlay(CalixTheme.Colors.cardBorder.opacity(0.6))

                        Toggle(isOn: $non11vSteering) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Non-802.11v Band Steering")
                                    .font(CalixTheme.Typography.body)
                                Text("Actively steer legacy devices that lack 802.11v BSS Transition support between bands.")
                                    .font(CalixTheme.Typography.caption)
                                    .foregroundStyle(CalixTheme.Colors.textSecondary)
                            }
                        }
                        .tint(CalixTheme.Colors.accent)

                        Button {
                            if countryChanged {
                                Haptics.warning()
                                showCountryConfirm = true
                            } else {
                                saveAdvancedSettings()
                            }
                        } label: {
                            Label("Apply Advanced Radio", systemImage: "checkmark.circle.fill")
                                .fontWeight(.semibold)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(CalixTheme.Colors.accent)
                        .disabled(store.isBusy || store.advancedRadio == nil)
                    }
                    .routerCard()
                }

                // Quick Wireless & Calix Soniq Status Card (Read-Only Telemetry)
                if let quick = store.quickWireless {
                    VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                        CalixSectionHeader(
                            "Quick Wi-Fi & Calix Soniq",
                            systemImage: "sparkles",
                            subtitle: "Gateway wireless mesh & operational mode telemetry"
                        )

                        VStack(spacing: CalixTheme.Spacing.sm) {
                            statusRow(
                                label: "Calix Soniq Mesh",
                                value: (quick.soniqEnable ?? 0) == 1 ? "Enabled" : "Disabled",
                                tint: (quick.soniqEnable ?? 0) == 1 ? CalixTheme.Colors.healthy : CalixTheme.Colors.textSecondary
                            )
                            Divider().overlay(CalixTheme.Colors.cardBorder.opacity(0.5))
                            statusRow(
                                label: "Gateway Mode",
                                value: Self.wapModeLabel(quick.wapMode),
                                tint: CalixTheme.Colors.textPrimary
                            )
                            Divider().overlay(CalixTheme.Colors.cardBorder.opacity(0.5))
                            statusRow(
                                label: "Primary Quick SSID",
                                value: quick.wlSsid.isEmpty ? "—" : quick.wlSsid,
                                tint: CalixTheme.Colors.textPrimary
                            )
                            Divider().overlay(CalixTheme.Colors.cardBorder.opacity(0.5))
                            statusRow(
                                label: "Master Radio State",
                                value: quick.wlRadioEnbl == 1 ? "Active" : "Off",
                                tint: quick.wlRadioEnbl == 1 ? CalixTheme.Colors.healthy : CalixTheme.Colors.critical
                            )
                        }
                        .routerCard()
                    }
                }
            }
            .padding(.horizontal, CalixTheme.Spacing.lg)
            .padding(.vertical, CalixTheme.Spacing.md)
        }
        .routerCanvasBackground()
        .navigationTitle("Advanced Radio")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await store.refreshWiFiExtras()
            syncFromStore()
        }
        .onAppear {
            syncFromStore()
        }
        .task {
            if store.advancedRadio == nil {
                await store.refreshWiFiExtras()
                syncFromStore()
            }
        }
        .onChange(of: store.advancedRadio) { _, _ in
            syncFromStore()
        }
        .alert("Change Regulatory Country Code?", isPresented: $showCountryConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Apply & Re-Initialize Radios", role: .destructive) {
                saveAdvancedSettings()
            }
        } message: {
            Text("Switching country code to \(countryCode) will briefly restart both Wi-Fi radios and reconnect wireless clients.")
        }
    }

    private func statusRow(label: String, value: String, tint: Color) -> some View {
        HStack {
            Text(label)
                .font(CalixTheme.Typography.body)
                .foregroundStyle(CalixTheme.Colors.textSecondary)
            Spacer()
            Text(value)
                .font(CalixTheme.Typography.cardTitle)
                .foregroundStyle(tint)
        }
    }

    private func syncFromStore() {
        guard let adv = store.advancedRadio else { return }
        countryCode = adv.countryCode
        non11vSteering = adv.isNon11vSteeringEnabled
    }

    private func saveAdvancedSettings() {
        guard var updated = store.advancedRadio else { return }
        Haptics.medium()
        updated.countryCode = countryCode
        updated.isNon11vSteeringEnabled = non11vSteering
        Task {
            await store.saveAdvancedRadio(updated)
            if store.errorMessage == nil {
                Haptics.success()
            } else {
                Haptics.error()
            }
        }
    }

    private static func countryDisplayName(for code: String) -> String {
        if let localized = Locale.current.localizedString(forRegionCode: code) {
            return "\(localized) (\(code))"
        }
        return code
    }

    private static func wapModeLabel(_ wapMode: Int) -> String {
        switch wapMode {
        case 0: return "Residential Gateway (RG)"
        case 1: return "Wireless Access Point (WAP)"
        case 2: return "WAP + IGMP Bridge"
        default: return "Mode \(wapMode)"
        }
    }
}
