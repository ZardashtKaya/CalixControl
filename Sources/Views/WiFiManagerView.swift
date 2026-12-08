import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Wi-Fi Manager Tab

struct WiFiManagerView: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedBand: WiFiBand = .band5

    // Editable Radio State
    @State private var instanceIndex = 9
    @State private var radioEnabled = true
    @State private var mode = "ac"
    @State private var bandwidth = 80
    @State private var channel = 0
    @State private var power = 100
    @State private var mimo = true
    @State private var dfs = false
    @State private var fcs = false
    @State private var pmf = false
    @State private var airtimeFairness = true
    @State private var frameBurst = true
    @State private var multicastForwarding = true

    // Editable Security State (supports selecting any SSID on the current band)
    @State private var selectedSecurityIndex: Int?
    @State private var authMode = "psk2"
    @State private var password = ""
    @State private var showPassword = false
    @State private var showQRCodeSheet = false

    // WMM State
    @State private var wmmEnabled = true
    @State private var wmmAPSD = false

    init() {}

    // MARK: - Derived Store Data

    private var currentRadioResponse: RadioSetupResponse? {
        selectedBand == .band24 ? store.radio24 : store.radio5
    }

    private var currentTelemetry: RadioRFTelemetry? {
        selectedBand == .band24 ? store.radioTelemetry24 : store.radioTelemetry5
    }

    private var currentSSIDConfigs: [SSIDConfig] {
        selectedBand == .band24 ? store.ssidConfigs24 : store.ssidConfigs5
    }

    private var currentSecurityList: [WirelessSecurityEntry] {
        selectedBand == .band24 ? store.security24 : store.security5
    }

    private var activeSecurityEntry: WirelessSecurityEntry? {
        if let idx = selectedSecurityIndex,
           let match = currentSecurityList.first(where: { $0.instanceIndex == idx }) {
            return match
        }
        return currentSecurityList.first
    }

    private var currentWMM: WMMConfig? {
        selectedBand == .band24 ? store.wmm24 : store.wmm5
    }

    private var bandKind: NetworkBandKind {
        selectedBand == .band5 ? .ghz5 : .ghz24
    }

    private var bandColor: Color {
        selectedBand == .band5 ? CalixTheme.Colors.band5GHz : CalixTheme.Colors.band24GHz
    }

    private var primarySSIDName: String {
        if let primary = currentSSIDConfigs.first(where: \.isPrimary), !primary.name.isEmpty {
            return primary.name
        }
        if let sec = currentSecurityList.first, !sec.name.isEmpty {
            return sec.name
        }
        return selectedBand.title
    }

    private var bandStationCount: Int {
        let bandSSIDNames = Set(
            currentSSIDConfigs.map { $0.name.lowercased() }
            + currentSecurityList.map { $0.name.lowercased() }
        )
        if bandSSIDNames.isEmpty {
            return store.associatedWiFi.count(where: { client in
                let is5 = client.ssid.localizedCaseInsensitiveContains("5g")
                    || (client.protocol?.localizedCaseInsensitiveContains("ac") ?? false)
                return selectedBand == .band5 ? is5 : !is5
            })
        }
        return store.associatedWiFi.count(where: { bandSSIDNames.contains($0.ssid.lowercased()) })
    }

    private var operatingChannelDisplay: String {
        if let op = currentTelemetry?.operatingChannel, op > 0 {
            let suffix = (currentTelemetry?.isAutoChannel ?? (channel == 0)) ? " (Auto)" : ""
            return "Ch \(op)\(suffix)"
        }
        if channel == 0 {
            if let live = store.ssidStatuses.first(where: { $0.is5GHz == (selectedBand == .band5) && $0.isEnabled }),
               live.channel > 0 {
                return "Ch \(live.channel) (Auto)"
            }
            return "Auto"
        }
        return "Ch \(channel)"
    }

    private var securitySummaryDisplay: String {
        let raw = activeSecurityEntry?.authMode ?? authMode
        switch raw {
        case "psk2": return "WPA2-AES"
        case "psk+psk2": return "WPA/WPA2"
        case "psk": return "WPA-PSK"
        case "8021x": return "WPA2-Ent"
        case "off", "disabled": return "Open"
        default: return raw.uppercased()
        }
    }

    private var availableModes: [(value: String, label: String)] {
        var list: [(String, String)]
        switch selectedBand {
        case .band24:
            list = [
                ("gn", "802.11g/n (Recommended)"),
                ("n", "802.11n Only"),
                ("bgn", "802.11b/g/n (Legacy)"),
                ("bg", "802.11b/g"),
                ("g", "802.11g Only"),
                ("b", "802.11b Only")
            ]
        case .band5:
            list = [
                ("ac", "802.11a/n/ac (Recommended)"),
                ("n", "802.11a/n Only")
            ]
        }
        if !list.contains(where: { $0.0 == mode }), !mode.isEmpty {
            list.append((mode, mode.uppercased()))
        }
        return list
    }

    private var availableBandwidths: [Int] {
        switch selectedBand {
        case .band24:
            return mode.contains("n") ? [20, 40] : [20]
        case .band5:
            return mode == "ac" ? [20, 40, 80] : [20, 40]
        }
    }

    private var availableChannels: [ChannelOption] {
        let fallback = [ChannelOption(label: "Auto", value: 0)]
        guard let map = currentRadioResponse?.options?.channel else {
            return fallback
        }
        let raw: [ChannelOption]?
        switch bandwidth {
        case 40:
            raw = (selectedBand == .band5 && dfs) ? (map.mhz40DFS ?? map.mhz40) : map.mhz40
        case 80:
            raw = (selectedBand == .band5 && dfs) ? (map.mhz80DFS ?? map.mhz80) : map.mhz80
        default:
            raw = (selectedBand == .band5 && dfs) ? (map.mhz20DFS ?? map.mhz20) : map.mhz20
        }
        let resolved = raw ?? fallback
        return resolved.isEmpty ? fallback : resolved
    }

    private var isPasswordValid: Bool {
        if authMode == "off" || authMode == "disabled" {
            return true
        }
        return password.count >= 8 && password.count <= 63
    }

    private var activeSSIDCount: Int {
        store.allSSIDConfigs.count(where: \.isEnabled)
    }

    private var activeMACFilterCount: Int {
        (store.macFilters24 + store.macFilters5).count(where: \.isEnabled)
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: CalixTheme.Spacing.lg) {
                    if let error = store.errorMessage {
                        ErrorBanner(
                            message: error,
                            title: "Wi-Fi Update Error",
                            onRetry: {
                                Task { await refreshAllWiFi() }
                            },
                            onDismiss: {
                                store.clearError()
                            }
                        )
                    }

                    bandSelectorHeader
                    liveStatusSummaryCard
                    quickToolsGrid
                    radioSetupCard
                    securityEditorCard
                    wmmCard
                }
                .padding(.horizontal, CalixTheme.Spacing.lg)
                .padding(.vertical, CalixTheme.Spacing.md)
            }
            .routerCanvasBackground()
            .navigationTitle("Wi-Fi")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Haptics.light()
                        Task { await refreshAllWiFi() }
                    } label: {
                        if store.isBusy {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .disabled(store.isBusy)
                    .accessibilityLabel("Refresh Wi-Fi settings")
                }
            }
            .refreshable {
                await refreshAllWiFi()
            }
            .sheet(isPresented: $showQRCodeSheet) {
                if let entry = activeSecurityEntry {
                    let matchingConfig = currentSSIDConfigs.first(where: { $0.instanceIndex == entry.instanceIndex })
                    let isHidden = !(matchingConfig?.isBroadcastEnabled ?? true)
                    let pillKind: NetworkBandKind = (matchingConfig?.isGuest == true) ? .guest : bandKind
                    WiFiQRCodeSheet(
                        ssid: entry.name.isEmpty ? primarySSIDName : entry.name,
                        password: password,
                        authMode: authMode,
                        isHidden: isHidden,
                        band: pillKind
                    )
                }
            }
            .onAppear {
                syncFromStore(resetSecuritySelection: false)
            }
            .task {
                if store.radio5 == nil || store.radio24 == nil {
                    await refreshAllWiFi()
                }
            }
            .onChange(of: selectedBand) { _, _ in
                Haptics.selection()
                syncFromStore(resetSecuritySelection: true)
            }
            .onChange(of: store.radio24?.status) { _, _ in
                if selectedBand == .band24 { syncFromStore(resetSecuritySelection: false) }
            }
            .onChange(of: store.radio5?.status) { _, _ in
                if selectedBand == .band5 { syncFromStore(resetSecuritySelection: false) }
            }
            .onChange(of: store.security24) { _, _ in
                if selectedBand == .band24 { syncSecurityFields() }
            }
            .onChange(of: store.security5) { _, _ in
                if selectedBand == .band5 { syncSecurityFields() }
            }
            .onChange(of: selectedSecurityIndex) { _, _ in
                syncSecurityFields()
            }
            .onChange(of: mode) { _, newMode in
                if selectedBand == .band24 && !newMode.contains("n") && bandwidth != 20 {
                    bandwidth = 20
                }
                if selectedBand == .band5 && newMode != "ac" && bandwidth == 80 {
                    bandwidth = 40
                }
                if selectedBand == .band5 && newMode == "n" {
                    mimo = false
                }
                validateSelectedChannel()
            }
            .onChange(of: bandwidth) { _, _ in
                validateSelectedChannel()
            }
            .onChange(of: dfs) { _, _ in
                validateSelectedChannel()
            }
        }
    }

    // MARK: - Band Selector

    private var bandSelectorHeader: some View {
        VStack(spacing: CalixTheme.Spacing.sm) {
            HStack {
                BandPill(bandKind)
                Spacer()
                HStack(spacing: 6) {
                    StatusPulseDot(
                        color: radioEnabled ? CalixTheme.Colors.healthy : CalixTheme.Colors.critical,
                        size: 6,
                        animate: radioEnabled
                    )
                    Text(radioEnabled ? "Radio Active" : "Radio Disabled")
                        .font(CalixTheme.Typography.caption)
                        .foregroundStyle(radioEnabled ? CalixTheme.Colors.healthy : CalixTheme.Colors.critical)
                }
            }

            Picker("Wi-Fi Band", selection: $selectedBand) {
                ForEach(WiFiBand.allCases) { band in
                    Text(band.title).tag(band)
                }
            }
            .pickerStyle(.segmented)
        }
        .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.md)
    }

    // MARK: - Live Status Summary Card

    private var liveStatusSummaryCard: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            HStack(alignment: .center, spacing: CalixTheme.Spacing.md) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(bandColor.opacity(colorScheme == .dark ? 0.22 : 0.14))
                        .frame(width: 44, height: 44)
                    Image(systemName: radioEnabled ? "wifi" : "wifi.slash")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(radioEnabled ? bandColor : CalixTheme.Colors.critical)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(primarySSIDName)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(CalixTheme.Colors.textPrimary)
                        .lineLimit(1)

                    HStack(spacing: CalixTheme.Spacing.xs) {
                        Text(selectedBand == .band5 ? "5 GHz High-Speed" : "2.4 GHz Extended Range")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)

                        if let telemetry = currentTelemetry {
                            Text("·")
                                .foregroundStyle(CalixTheme.Colors.textTertiary)
                            Text(String(format: "%.1f%% busy", telemetry.channelUtilizationPercent))
                                .font(CalixTheme.Typography.monoCaption)
                                .foregroundStyle(
                                    telemetry.channelUtilizationPercent > 50
                                        ? CalixTheme.Colors.warning
                                        : CalixTheme.Colors.healthy
                                )
                        }
                    }
                }

                Spacer(minLength: 0)

                if activeSecurityEntry != nil {
                    Button {
                        Haptics.light()
                        showQRCodeSheet = true
                    } label: {
                        Image(systemName: "qrcode")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(bandColor)
                            .frame(width: 36, height: 36)
                            .background(
                                bandColor.opacity(colorScheme == .dark ? 0.18 : 0.12),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Share Wi-Fi QR Code")
                }
            }

            Divider()
                .overlay(CalixTheme.Colors.cardBorder.opacity(0.6))

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: CalixTheme.Spacing.sm),
                    GridItem(.flexible(), spacing: CalixTheme.Spacing.sm),
                    GridItem(.flexible(), spacing: CalixTheme.Spacing.sm)
                ],
                spacing: CalixTheme.Spacing.sm
            ) {
                summaryChip(label: "CHANNEL", value: operatingChannelDisplay, tint: bandColor)
                summaryChip(label: "WIDTH", value: "\(bandwidth) MHz", tint: CalixTheme.Colors.textPrimary)
                summaryChip(label: "TX POWER", value: "\(power)%", tint: CalixTheme.Colors.textPrimary)
                summaryChip(label: "SECURITY", value: securitySummaryDisplay, tint: authMode == "off" ? CalixTheme.Colors.critical : CalixTheme.Colors.healthy)
                summaryChip(label: "STATIONS", value: "\(bandStationCount)", tint: bandColor)
                summaryChip(label: "MODE", value: "802.11\(mode)", tint: CalixTheme.Colors.textPrimary)
            }
        }
        .routerCard(
            padding: CalixTheme.Spacing.lg,
            cornerRadius: CalixTheme.Radius.lg,
            style: .tinted(bandColor)
        )
    }

    private func summaryChip(label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .tracking(0.5)
                .foregroundStyle(CalixTheme.Colors.textTertiary)
            Text(value)
                .font(.system(.footnote, design: .rounded, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, CalixTheme.Spacing.sm)
        .padding(.vertical, CalixTheme.Spacing.sm)
        .background(
            CalixTheme.Colors.cardSurfaceElevated.opacity(colorScheme == .dark ? 0.72 : 0.9),
            in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
        )
    }

    // MARK: - Quick Navigation Tiles

    private var quickToolsGrid: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "Wireless Suite",
                systemImage: "square.grid.2x2.fill",
                subtitle: "Guest networks, RF diagnostics & access control"
            )

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: CalixTheme.Spacing.md),
                    GridItem(.flexible(), spacing: CalixTheme.Spacing.md)
                ],
                spacing: CalixTheme.Spacing.md
            ) {
                NavigationLink {
                    MultiSSIDView()
                } label: {
                    WiFiNavTile(
                        title: "Guest & SSIDs",
                        subtitle: store.isGuestWiFiEnabled
                            ? "Guest On · \(activeSSIDCount) active"
                            : "Guest Off · \(activeSSIDCount) active",
                        systemImage: "person.2.wave.2.fill",
                        tint: CalixTheme.Colors.bandGuest,
                        isActive: store.isGuestWiFiEnabled
                    )
                }
                .buttonStyle(TactileCardButtonStyle())

                NavigationLink {
                    WirelessAnalyzerView()
                } label: {
                    WiFiNavTile(
                        title: "RF Analyzer",
                        subtitle: "\(store.associatedWiFi.count) station\(store.associatedWiFi.count == 1 ? "" : "s") live",
                        systemImage: "waveform.path.ecg.rectangle.fill",
                        tint: CalixTheme.Colors.band5GHz,
                        isActive: !store.associatedWiFi.isEmpty
                    )
                }
                .buttonStyle(TactileCardButtonStyle())

                NavigationLink {
                    WPSControlView()
                } label: {
                    WiFiNavTile(
                        title: "WPS Pairing",
                        subtitle: store.isWPSActive
                            ? "Listening…"
                            : (store.wpsEnabled ? "Push-Button Ready" : "Disabled"),
                        systemImage: "dot.radiowaves.left.and.right",
                        tint: store.isWPSActive ? CalixTheme.Colors.healthy : CalixTheme.Colors.warning,
                        isActive: store.isWPSActive || store.wpsEnabled
                    )
                }
                .buttonStyle(TactileCardButtonStyle())

                NavigationLink {
                    MACFilterView()
                } label: {
                    WiFiNavTile(
                        title: "MAC Filter",
                        subtitle: activeMACFilterCount > 0
                            ? "\(activeMACFilterCount) SSID filtered"
                            : "All Allowed",
                        systemImage: "lock.shield.fill",
                        tint: CalixTheme.Colors.bandEthernet,
                        isActive: activeMACFilterCount > 0
                    )
                }
                .buttonStyle(TactileCardButtonStyle())
            }

            NavigationLink {
                AdvancedRadioView()
            } label: {
                HStack(spacing: CalixTheme.Spacing.md) {
                    Image(systemName: "globe.americas.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(CalixTheme.Colors.accent)
                        .frame(width: 36, height: 36)
                        .background(
                            CalixTheme.Colors.accent.opacity(colorScheme == .dark ? 0.18 : 0.12),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Advanced Radio")
                            .font(CalixTheme.Typography.cardTitle)
                            .foregroundStyle(CalixTheme.Colors.textPrimary)
                        Text(advancedRadioSubtitle)
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                            .lineLimit(1)
                    }

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(CalixTheme.Colors.textTertiary)
                }
                .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.md)
            }
            .buttonStyle(TactileCardButtonStyle())
        }
    }

    private var advancedRadioSubtitle: String {
        let country = store.advancedRadio?.countryCode ?? "—"
        let steering = (store.advancedRadio?.isNon11vSteeringEnabled ?? false) ? "Non-11v Steering On" : "802.11v Standard"
        return "Country \(country) · \(steering)"
    }

    // MARK: - Radio Setup Editor Card

    private var radioSetupCard: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "Radio Setup (\(selectedBand.title))",
                systemImage: "antenna.radiowaves.left.and.right",
                subtitle: "Channel, bandwidth, transmit power & RF features"
            )

            VStack(spacing: CalixTheme.Spacing.md) {
                Toggle("Radio Enabled", isOn: $radioEnabled)
                    .tint(bandColor)

                Divider().overlay(CalixTheme.Colors.cardBorder.opacity(0.6))

                labeledPickerRow(title: "Wireless Mode") {
                    Picker("Wireless Mode", selection: $mode) {
                        ForEach(availableModes, id: \.value) { item in
                            Text(item.label).tag(item.value)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(bandColor)
                }

                labeledPickerRow(title: "Channel Width") {
                    Picker("Channel Width", selection: $bandwidth) {
                        ForEach(availableBandwidths, id: \.self) { bw in
                            Text("\(bw) MHz").tag(bw)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 210)
                }

                labeledPickerRow(title: "Channel") {
                    Picker("Channel", selection: $channel) {
                        ForEach(availableChannels) { opt in
                            Text(opt.value == 0 ? "Auto" : "Channel \(opt.label)").tag(opt.value)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(bandColor)
                }

                VStack(alignment: .leading, spacing: CalixTheme.Spacing.xs) {
                    HStack {
                        Text("Transmit Power")
                            .font(CalixTheme.Typography.body)
                            .foregroundStyle(CalixTheme.Colors.textPrimary)
                        Spacer()
                        Text("\(power)%")
                            .font(CalixTheme.Typography.mono)
                            .monospacedDigit()
                            .foregroundStyle(bandColor)
                    }
                    Slider(
                        value: Binding(
                            get: { Double(power) },
                            set: { newVal in
                                let stepped = Int((newVal / 10.0).rounded()) * 10
                                let clamped = min(max(stepped, 10), 100)
                                if clamped != power {
                                    power = clamped
                                    Haptics.rigid()
                                }
                            }
                        ),
                        in: 10...100,
                        step: 10
                    )
                    .tint(bandColor)
                }

                Divider().overlay(CalixTheme.Colors.cardBorder.opacity(0.6))

                if selectedBand == .band5 {
                    Toggle(isOn: $mimo) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("MU-MIMO")
                                .font(CalixTheme.Typography.body)
                            Text(mode == "ac" ? "Multi-user simultaneous streams" : "Requires 802.11ac mode")
                                .font(CalixTheme.Typography.caption)
                                .foregroundStyle(CalixTheme.Colors.textSecondary)
                        }
                    }
                    .disabled(mode != "ac")
                    .tint(bandColor)

                    Toggle(isOn: $dfs) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("DFS Channels (52–144)")
                                .font(CalixTheme.Typography.body)
                            Text("Unlocks less congested radar-monitored channels")
                                .font(CalixTheme.Typography.caption)
                                .foregroundStyle(CalixTheme.Colors.textSecondary)
                        }
                    }
                    .tint(bandColor)

                    Toggle(isOn: $pmf) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Protected Management Frames")
                                .font(CalixTheme.Typography.body)
                            Text("802.11w deauthentication spoofing protection")
                                .font(CalixTheme.Typography.caption)
                                .foregroundStyle(CalixTheme.Colors.textSecondary)
                        }
                    }
                    .tint(bandColor)

                    if store.boardCapabilities?.supportsFCSOn5G == true {
                        Toggle(isOn: $fcs) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Fast Channel Select")
                                    .font(CalixTheme.Typography.body)
                                Text(channel == 0 ? "Automatic interference evasion" : "Requires Auto channel")
                                    .font(CalixTheme.Typography.caption)
                                    .foregroundStyle(CalixTheme.Colors.textSecondary)
                            }
                        }
                        .disabled(channel != 0)
                        .tint(bandColor)
                    }
                } else {
                    Toggle(isOn: $airtimeFairness) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Airtime Fairness")
                                .font(CalixTheme.Typography.body)
                            Text("Prevents slow legacy clients from stalling fast ones")
                                .font(CalixTheme.Typography.caption)
                                .foregroundStyle(CalixTheme.Colors.textSecondary)
                        }
                    }
                    .tint(bandColor)

                    Toggle(isOn: $frameBurst) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Frame Burst")
                                .font(CalixTheme.Typography.body)
                            Text("Improves throughput for bursty 2.4 GHz traffic")
                                .font(CalixTheme.Typography.caption)
                                .foregroundStyle(CalixTheme.Colors.textSecondary)
                        }
                    }
                    .tint(bandColor)
                }

                Toggle(isOn: $multicastForwarding) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Multicast Forwarding")
                            .font(CalixTheme.Typography.body)
                        Text(selectedBand == .band5
                             ? "Enabled by gateway firmware for 5 GHz IPTV/AirPlay"
                             : "Forwards mDNS / AirPlay / IPTV multicast frames")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                    }
                }
                .disabled(selectedBand == .band5)
                .tint(bandColor)

                Button {
                    applyRadioSettings()
                } label: {
                    HStack(spacing: CalixTheme.Spacing.sm) {
                        if store.isBusy {
                            ProgressView().controlSize(.small).tint(.white)
                        } else {
                            Image(systemName: "checkmark.circle.fill")
                        }
                        Text("Apply Radio Settings")
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(bandColor)
                .disabled(store.isBusy)
            }
            .routerCard()
        }
    }

    // MARK: - Security & QR Code Card

    private var securityEditorCard: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "Security & Wi-Fi Share",
                systemImage: "key.fill",
                subtitle: "Encryption mode, passphrase & scannable QR code"
            )

            VStack(spacing: CalixTheme.Spacing.md) {
                if currentSecurityList.count > 1 {
                    labeledPickerRow(title: "Target SSID") {
                        Picker(
                            "Target SSID",
                            selection: Binding(
                                get: { activeSecurityEntry?.instanceIndex ?? currentSecurityList.first?.instanceIndex ?? selectedBand.defaultInstanceIndex },
                                set: { newIdx in
                                    selectedSecurityIndex = newIdx
                                    Haptics.selection()
                                }
                            )
                        ) {
                            ForEach(currentSecurityList) { entry in
                                Text(entry.name.isEmpty ? "SSID #\(entry.instanceIndex)" : entry.name)
                                    .tag(entry.instanceIndex)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(bandColor)
                    }

                    Divider().overlay(CalixTheme.Colors.cardBorder.opacity(0.6))
                } else if let entry = activeSecurityEntry {
                    HStack {
                        Text("Network Name")
                            .font(CalixTheme.Typography.body)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                        Spacer()
                        Text(entry.name)
                            .font(CalixTheme.Typography.cardTitle)
                            .foregroundStyle(CalixTheme.Colors.textPrimary)
                    }
                }

                labeledPickerRow(title: "Security Mode") {
                    Picker("Security Mode", selection: $authMode) {
                        Text("WPA2-PSK AES (Recommended)").tag("psk2")
                        Text("WPA/WPA2 Mixed").tag("psk+psk2")
                        Text("Open (No Security)").tag("off")
                        if authMode != "psk2" && authMode != "psk+psk2" && authMode != "off" {
                            Text(authMode.uppercased()).tag(authMode)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(authMode == "off" ? CalixTheme.Colors.critical : bandColor)
                }

                if authMode == "off" {
                    HStack(spacing: CalixTheme.Spacing.sm) {
                        Image(systemName: "exclamationmark.shield.fill")
                            .foregroundStyle(CalixTheme.Colors.critical)
                        Text("Open networks transmit traffic without Wi-Fi encryption. Use WPA2-PSK AES whenever possible.")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                    }
                    .padding(CalixTheme.Spacing.sm)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        CalixTheme.Colors.critical.opacity(colorScheme == .dark ? 0.16 : 0.10),
                        in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
                    )
                } else {
                    VStack(alignment: .leading, spacing: CalixTheme.Spacing.xs) {
                        HStack(spacing: CalixTheme.Spacing.sm) {
                            Group {
                                if showPassword {
                                    TextField("Wi-Fi Password (8–63 chars)", text: $password)
                                        .textInputAutocapitalization(.never)
                                        .autocorrectionDisabled()
                                        .font(CalixTheme.Typography.mono)
                                } else {
                                    SecureField("Wi-Fi Password (8–63 chars)", text: $password)
                                        .textInputAutocapitalization(.never)
                                        .autocorrectionDisabled()
                                }
                            }

                            Button {
                                Haptics.light()
                                showPassword.toggle()
                            } label: {
                                Image(systemName: showPassword ? "eye.slash.fill" : "eye.fill")
                                    .foregroundStyle(CalixTheme.Colors.textSecondary)
                                    .frame(width: 28, height: 28)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(showPassword ? "Hide password" : "Show password")

                            Button {
                                copyPasswordToClipboard()
                            } label: {
                                Image(systemName: "doc.on.doc")
                                    .foregroundStyle(CalixTheme.Colors.accent)
                                    .frame(width: 28, height: 28)
                            }
                            .buttonStyle(.plain)
                            .disabled(password.isEmpty)
                            .accessibilityLabel("Copy Wi-Fi password")
                        }
                        .padding(.horizontal, CalixTheme.Spacing.md)
                        .padding(.vertical, CalixTheme.Spacing.sm)
                        .background(
                            CalixTheme.Colors.cardSurfaceElevated,
                            in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
                        )

                        HStack {
                            Text(isPasswordValid ? "WPA2-Personal passphrase valid" : "Must be 8–63 printable characters")
                                .font(CalixTheme.Typography.caption)
                                .foregroundStyle(isPasswordValid ? CalixTheme.Colors.textSecondary : CalixTheme.Colors.warning)
                            Spacer()
                            Text("\(password.count)/63")
                                .font(CalixTheme.Typography.monoCaption)
                                .foregroundStyle(CalixTheme.Colors.textTertiary)
                        }
                    }
                }

                HStack(spacing: CalixTheme.Spacing.sm) {
                    Button {
                        Haptics.light()
                        showQRCodeSheet = true
                    } label: {
                        Label("Share QR", systemImage: "qrcode")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.bordered)
                    .tint(bandColor)
                    .disabled(activeSecurityEntry == nil)

                    Button {
                        applySecuritySettings()
                    } label: {
                        Label("Apply Security", systemImage: "lock.fill")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(bandColor)
                    .disabled(store.isBusy || activeSecurityEntry == nil || !isPasswordValid)
                }
            }
            .routerCard()
        }
    }

    // MARK: - WMM Card

    private var wmmCard: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "WMM (Wi-Fi Multimedia)",
                systemImage: "bolt.horizontal.fill",
                subtitle: "Voice & video wireless QoS prioritization"
            )

            VStack(spacing: CalixTheme.Spacing.md) {
                Toggle(isOn: $wmmEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("WMM QoS Enabled")
                            .font(CalixTheme.Typography.body)
                        Text("Required for full 802.11n/ac link speeds")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                    }
                }
                .tint(bandColor)
                .onChange(of: wmmEnabled) { _, enabled in
                    if !enabled {
                        wmmAPSD = false
                    }
                }

                Divider().overlay(CalixTheme.Colors.cardBorder.opacity(0.6))

                Toggle(isOn: $wmmAPSD) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("WMM Power Save (U-APSD)")
                            .font(CalixTheme.Typography.body)
                        Text("Reduces battery draw on mobile & IoT devices")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                    }
                }
                .disabled(!wmmEnabled)
                .tint(bandColor)

                Button {
                    applyWMMSettings()
                } label: {
                    Label("Apply WMM Settings", systemImage: "checkmark.circle")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                }
                .buttonStyle(.bordered)
                .tint(bandColor)
                .disabled(store.isBusy)
            }
            .routerCard()
        }
    }

    // MARK: - Helpers

    private func labeledPickerRow<Control: View>(
        title: String,
        @ViewBuilder control: () -> Control
    ) -> some View {
        HStack(spacing: CalixTheme.Spacing.sm) {
            Text(title)
                .font(CalixTheme.Typography.body)
                .foregroundStyle(CalixTheme.Colors.textPrimary)
            Spacer(minLength: CalixTheme.Spacing.sm)
            control()
        }
    }

    private func refreshAllWiFi() async {
        await store.refreshWiFi(band: selectedBand)
        await store.refreshWiFiExtras()
        syncFromStore(resetSecuritySelection: false)
    }

    private func syncFromStore(resetSecuritySelection: Bool) {
        if let st = currentRadioResponse?.status {
            instanceIndex = st.instanceIndex
            radioEnabled = st.enabled == 1
            mode = st.mode
            bandwidth = st.band
            channel = st.channel
            power = max(10, min(100, st.power))
            mimo = (st.mimo ?? 1) == 1
            dfs = (st.dfs ?? 0) == 1
            fcs = (st.fcs ?? 0) == 1
            pmf = (st.pmf ?? 0) == 1
            airtimeFairness = (st.airtimefairness ?? 1) == 1
            frameBurst = (st.frameburst ?? 1) == 1
            multicastForwarding = selectedBand == .band5 ? true : ((st.multicastForwarding ?? 1) == 1)
        } else {
            instanceIndex = selectedBand.defaultInstanceIndex
        }

        if resetSecuritySelection || selectedSecurityIndex == nil
            || !currentSecurityList.contains(where: { $0.instanceIndex == selectedSecurityIndex }) {
            selectedSecurityIndex = currentSecurityList.first?.instanceIndex
        }
        syncSecurityFields()

        if let wmm = currentWMM {
            wmmEnabled = wmm.wlWme == 1
            wmmAPSD = wmm.wlWme == 1 && wmm.wlWmeApsd == 1
        }
        validateSelectedChannel()
    }

    private func syncSecurityFields() {
        guard let sec = activeSecurityEntry else { return }
        authMode = (sec.authMode == "disabled" || sec.authMode == "open") ? "off" : sec.authMode
        password = sec.wpaPsk
    }

    private func validateSelectedChannel() {
        let validValues = Set(availableChannels.map(\.value))
        if !validValues.contains(channel) {
            channel = 0
        }
    }

    private func applyRadioSettings() {
        Haptics.medium()
        let status = RadioStatus(
            instanceIndex: instanceIndex,
            enabled: radioEnabled ? 1 : 0,
            mode: mode,
            band: bandwidth,
            channel: channel,
            power: power,
            multicastForwarding: selectedBand == .band5 ? 1 : (multicastForwarding ? 1 : 0),
            airtimefairness: airtimeFairness ? 1 : 0,
            frameburst: frameBurst ? 1 : 0,
            dfs: dfs ? 1 : 0,
            fcs: (channel == 0 && fcs) ? 1 : 0,
            mimo: (selectedBand == .band5 && mode == "ac" && mimo) ? 1 : 0,
            pmf: pmf ? 1 : 0
        )
        Task {
            await store.saveRadio(band: selectedBand, status: status)
            if store.errorMessage == nil {
                Haptics.success()
            } else {
                Haptics.error()
            }
        }
    }

    private func applySecuritySettings() {
        guard var entry = activeSecurityEntry else { return }
        Haptics.medium()
        entry.authMode = authMode
        entry.wpa = authMode == "psk2" ? "aes" : "tkip aes"
        entry.wpaPsk = password
        Task {
            await store.saveSecurity(band: selectedBand, entry: entry)
            if store.errorMessage == nil {
                Haptics.success()
            } else {
                Haptics.error()
            }
        }
    }

    private func applyWMMSettings() {
        Haptics.medium()
        let cfg = WMMConfig(
            wlWme: wmmEnabled ? 1 : 0,
            wlWmeApsd: (wmmEnabled && wmmAPSD) ? 1 : 0
        )
        Task {
            await store.saveWMM(band: selectedBand, config: cfg)
            if store.errorMessage == nil {
                Haptics.success()
            } else {
                Haptics.error()
            }
        }
    }

    private func copyPasswordToClipboard() {
        guard !password.isEmpty else { return }
        #if canImport(UIKit)
        UIPasteboard.general.string = password
        #endif
        Haptics.success()
        store.showToast("Wi-Fi password copied to clipboard.")
    }
}

// MARK: - Tactile Navigation Tile

private struct WiFiNavTile: View {
    @Environment(\.colorScheme) private var colorScheme

    let title: String
    let subtitle: String
    let systemImage: String
    let tint: Color
    var isActive: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            HStack(alignment: .top) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(tint.opacity(colorScheme == .dark ? 0.20 : 0.13))
                        .frame(width: 36, height: 36)
                    Image(systemName: systemImage)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(tint)
                }

                Spacer(minLength: CalixTheme.Spacing.xs)

                HStack(spacing: 4) {
                    if isActive {
                        Circle()
                            .fill(tint)
                            .frame(width: 6, height: 6)
                    }
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(CalixTheme.Colors.textTertiary)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(CalixTheme.Typography.cardTitle)
                    .foregroundStyle(CalixTheme.Colors.textPrimary)
                    .lineLimit(1)
                Text(subtitle)
                    .font(CalixTheme.Typography.caption)
                    .foregroundStyle(isActive ? tint : CalixTheme.Colors.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .routerCard(
            padding: CalixTheme.Spacing.md,
            cornerRadius: CalixTheme.Radius.md,
            style: isActive ? .tinted(tint) : .standard
        )
    }
}

// MARK: - Wi-Fi QR Code Share Sheet

struct WiFiQRCodeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    let ssid: String
    let password: String
    let authMode: String
    let isHidden: Bool
    let band: NetworkBandKind

    @State private var copied = false

    private var isOpenNetwork: Bool {
        authMode == "off" || authMode == "disabled" || password.isEmpty
    }

    private var qrPayload: String {
        let escapedSSID = Self.escapeWiFiQRField(ssid)
        let escapedPass = Self.escapeWiFiQRField(password)
        let type = isOpenNetwork ? "nopass" : "WPA"
        let hiddenFlag = isHidden ? "H:true;" : ""
        if isOpenNetwork {
            return "WIFI:T:\(type);S:\(escapedSSID);\(hiddenFlag);"
        }
        return "WIFI:T:\(type);S:\(escapedSSID);P:\(escapedPass);\(hiddenFlag);"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: CalixTheme.Spacing.xl) {
                    VStack(spacing: CalixTheme.Spacing.sm) {
                        BandPill(band)
                        Text(ssid)
                            .font(.title2.weight(.bold))
                            .foregroundStyle(CalixTheme.Colors.textPrimary)
                            .multilineTextAlignment(.center)
                        Text("Point any iPhone or Android camera at this code to join automatically.")
                            .font(CalixTheme.Typography.cardSubtitle)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                            .multilineTextAlignment(.center)
                    }

                    // High-contrast crisp QR frame (always white backing for reliable camera scan)
                    VStack(spacing: CalixTheme.Spacing.md) {
                        #if canImport(UIKit)
                        if let qrImage = Self.generateQRImage(from: qrPayload) {
                            Image(uiImage: qrImage)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 224, height: 224)
                                .padding(CalixTheme.Spacing.lg)
                                .background(Color.white, in: RoundedRectangle(cornerRadius: CalixTheme.Radius.lg, style: .continuous))
                                .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.35 : 0.08), radius: 14, y: 6)
                                .accessibilityLabel("Wi-Fi QR code for \(ssid)")
                        } else {
                            ContentUnavailableView(
                                "QR Unavailable",
                                systemImage: "qrcode",
                                description: Text("Could not encode Wi-Fi credentials.")
                            )
                        }
                        #endif

                        HStack(spacing: CalixTheme.Spacing.md) {
                            Label(isOpenNetwork ? "Open" : "WPA2-Personal", systemImage: isOpenNetwork ? "lock.open" : "lock.fill")
                                .font(CalixTheme.Typography.caption)
                                .foregroundStyle(isOpenNetwork ? CalixTheme.Colors.warning : CalixTheme.Colors.healthy)

                            if isHidden {
                                Label("Hidden SSID", systemImage: "eye.slash")
                                    .font(CalixTheme.Typography.caption)
                                    .foregroundStyle(CalixTheme.Colors.textSecondary)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .routerCard(padding: CalixTheme.Spacing.xl, cornerRadius: CalixTheme.Radius.xl)

                    if !isOpenNetwork {
                        VStack(spacing: CalixTheme.Spacing.sm) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("PASSWORD")
                                        .font(.system(size: 10, weight: .bold, design: .rounded))
                                        .tracking(0.6)
                                        .foregroundStyle(CalixTheme.Colors.textTertiary)
                                    Text(password)
                                        .font(CalixTheme.Typography.mono)
                                        .foregroundStyle(CalixTheme.Colors.textPrimary)
                                        .textSelection(.enabled)
                                }
                                Spacer()
                                Button {
                                    #if canImport(UIKit)
                                    UIPasteboard.general.string = password
                                    #endif
                                    Haptics.success()
                                    copied = true
                                    Task {
                                        try? await Task.sleep(for: .seconds(2))
                                        copied = false
                                    }
                                } label: {
                                    Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                                        .font(.caption.weight(.semibold))
                                }
                                .buttonStyle(.bordered)
                                .tint(copied ? CalixTheme.Colors.healthy : CalixTheme.Colors.accent)
                            }
                        }
                        .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.md)
                    }
                }
                .padding(CalixTheme.Spacing.xl)
            }
            .routerCanvasBackground()
            .navigationTitle("Share Wi-Fi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        Haptics.soft()
                        dismiss()
                    }
                }
            }
        }
    }

    private static func escapeWiFiQRField(_ value: String) -> String {
        var result = ""
        result.reserveCapacity(value.count)
        for ch in value {
            if ch == "\\" || ch == ";" || ch == "," || ch == "\"" || ch == ":" {
                result.append("\\")
            }
            result.append(ch)
        }
        return result
    }

    #if canImport(UIKit)
    private static func generateQRImage(from string: String) -> UIImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"

        guard let outputImage = filter.outputImage else { return nil }
        let scaled = outputImage.transformed(by: CGAffineTransform(scaleX: 12, y: 12))
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
    #endif
}
