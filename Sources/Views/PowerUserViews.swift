import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - 1. LED Stealth Control View

struct LEDControlView: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedMode: LEDStealthMode = .normal
    @State private var customLEDs: [String: Bool] = [:]

    private let previewLEDs: [(key: String, label: String, color: Color)] = [
        ("power", "PWR", CalixTheme.Colors.healthy),
        ("broadband", "PON", CalixTheme.Colors.healthy),
        ("internet", "INET", CalixTheme.Colors.band5GHz),
        ("wifi24", "2.4G", CalixTheme.Colors.band24GHz),
        ("wifi5", "5G", CalixTheme.Colors.band5GHz),
        ("ethernet", "LAN", CalixTheme.Colors.bandEthernet)
    ]

    private var sortedCustomKeys: [String] {
        customLEDs.keys.sorted()
    }

    var body: some View {
        ScrollView {
            VStack(spacing: CalixTheme.Spacing.lg) {
                if let err = store.errorMessage {
                    ErrorBanner(
                        message: err,
                        title: "LED Control Error",
                        onRetry: { Task { await refreshAndSync() } },
                        onDismiss: { store.clearError() }
                    )
                }

                gatewayBezelPreview
                modeSelectionSection

                if selectedMode == .custom {
                    customLEDsCard
                }
            }
            .padding(.horizontal, CalixTheme.Spacing.lg)
            .padding(.vertical, CalixTheme.Spacing.md)
        }
        .routerCanvasBackground()
        .navigationTitle("LED Stealth Mode")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await refreshAndSync()
        }
        .task {
            syncFromStore()
            if store.ledSuppression == nil {
                await store.refreshSystemExtras()
                syncFromStore()
            }
        }
        .onChange(of: store.ledSuppression) { _, _ in
            syncFromStore()
        }
    }

    private var gatewayBezelPreview: some View {
        let isStealth = selectedMode == .stealthAllOff

        return VStack(spacing: CalixTheme.Spacing.md) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.systemIdentity?.model ?? "Calix GigaCenter")
                        .font(CalixTheme.Typography.sectionTitle)
                        .foregroundStyle(.white)
                    Text(isStealth ? "Front-panel LEDs suppressed" : selectedMode.title)
                        .font(CalixTheme.Typography.caption)
                        .foregroundStyle(.white.opacity(0.68))
                }
                Spacer()
                HStack(spacing: 5) {
                    Image(systemName: isStealth ? "moon.stars.fill" : "lightbulb.fill")
                        .font(.caption.weight(.bold))
                    Text(selectedMode.shortTitle.uppercased())
                        .font(CalixTheme.Typography.badge)
                        .tracking(0.5)
                }
                .foregroundStyle(isStealth ? Color(red: 0.72, green: 0.78, blue: 1.0) : CalixTheme.Colors.healthy)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.10), in: Capsule())
            }

            // Stylized Calix front-panel LED strip
            HStack(spacing: CalixTheme.Spacing.md) {
                ForEach(previewLEDs, id: \.key) { led in
                    let isLit = previewLEDIsLit(led.key)
                    VStack(spacing: 6) {
                        ZStack {
                            if isLit {
                                Circle()
                                    .fill(led.color.opacity(0.38))
                                    .frame(width: 22, height: 22)
                                    .blur(radius: 4)
                            }
                            Circle()
                                .fill(isLit ? led.color : Color.white.opacity(0.14))
                                .frame(width: 9, height: 9)
                                .shadow(color: isLit ? led.color.opacity(0.85) : .clear, radius: 5)
                        }
                        .frame(width: 22, height: 22)

                        Text(led.label)
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(isLit ? Color.white.opacity(0.88) : Color.white.opacity(0.32))
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, CalixTheme.Spacing.md)
            .padding(.horizontal, CalixTheme.Spacing.sm)
            .background(
                Color.black.opacity(0.45),
                in: RoundedRectangle(cornerRadius: CalixTheme.Radius.md, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: CalixTheme.Radius.md, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8)
            )
            .animation(.easeInOut(duration: 0.35), value: selectedMode)
            .animation(.easeInOut(duration: 0.25), value: customLEDs)
        }
        .padding(CalixTheme.Spacing.lg)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.08, green: 0.11, blue: 0.18),
                    Color(red: 0.04, green: 0.06, blue: 0.10)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: CalixTheme.Radius.xl, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: CalixTheme.Radius.xl, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.45 : 0.16), radius: 14, x: 0, y: 6)
    }

    private var modeSelectionSection: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "Illumination Mode",
                systemImage: "sparkles",
                subtitle: "Applies immediately via ledSuppress.cmd"
            )

            VStack(spacing: CalixTheme.Spacing.sm) {
                ForEach(LEDStealthMode.allCases) { mode in
                    ledModeCard(for: mode)
                }
            }
        }
    }

    private func ledModeCard(for mode: LEDStealthMode) -> some View {
        let isSelected = selectedMode == mode
        let meta = modeMetadata(for: mode)

        return Button {
            Haptics.selection()
            selectedMode = mode
            if mode != .custom || sortedCustomKeys.isEmpty {
                Task {
                    await store.setLEDStealthMode(mode)
                    if store.errorMessage == nil {
                        Haptics.success()
                    }
                }
            }
        } label: {
            HStack(spacing: CalixTheme.Spacing.md) {
                Image(systemName: meta.icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(isSelected ? .white : meta.tint)
                    .frame(width: 40, height: 40)
                    .background(
                        isSelected
                            ? AnyShapeStyle(meta.tint)
                            : AnyShapeStyle(meta.tint.opacity(colorScheme == .dark ? 0.18 : 0.12)),
                        in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                    )

                VStack(alignment: .leading, spacing: 3) {
                    Text(mode.title)
                        .font(CalixTheme.Typography.cardTitle)
                        .foregroundStyle(CalixTheme.Colors.textPrimary)
                    Text(meta.description)
                        .font(CalixTheme.Typography.caption)
                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: CalixTheme.Spacing.xs)

                if store.isBusy && isSelected {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(isSelected ? meta.tint : CalixTheme.Colors.textTertiary)
                }
            }
            .routerCard(
                padding: CalixTheme.Spacing.md,
                cornerRadius: CalixTheme.Radius.md,
                style: isSelected ? .tinted(meta.tint) : .standard
            )
        }
        .buttonStyle(TactileCardButtonStyle())
        .disabled(store.isBusy)
    }

    private var customLEDsCard: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "Individual Hardware LEDs",
                systemImage: "slider.horizontal.3",
                subtitle: "Toggle specific front-panel indicators"
            )

            if sortedCustomKeys.isEmpty {
                Text("This gateway model reports global Normal/Stealth modes without individual LED channels. Selecting Custom preserves firmware defaults.")
                    .font(CalixTheme.Typography.cardSubtitle)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
            } else {
                VStack(spacing: CalixTheme.Spacing.sm) {
                    ForEach(sortedCustomKeys, id: \.self) { key in
                        Toggle(isOn: Binding(
                            get: { customLEDs[key] ?? true },
                            set: { newValue in
                                Haptics.light()
                                customLEDs[key] = newValue
                            }
                        )) {
                            HStack(spacing: CalixTheme.Spacing.sm) {
                                Circle()
                                    .fill((customLEDs[key] ?? true) ? CalixTheme.Colors.healthy : CalixTheme.Colors.textTertiary.opacity(0.4))
                                    .frame(width: 8, height: 8)
                                Text(formatLEDKey(key))
                                    .font(CalixTheme.Typography.cardTitle)
                            }
                        }
                        .tint(CalixTheme.Colors.healthy)

                        if key != sortedCustomKeys.last {
                            Divider().overlay(CalixTheme.Colors.cardBorder.opacity(0.5))
                        }
                    }
                }

                Button {
                    Haptics.medium()
                    let config = LEDSuppressionConfig(mode: .custom, individualLEDs: customLEDs)
                    Task {
                        await store.saveLEDSuppression(config)
                        if store.errorMessage == nil {
                            Haptics.success()
                        }
                    }
                } label: {
                    HStack {
                        if store.isBusy {
                            ProgressView().controlSize(.small).tint(.white)
                        } else {
                            Image(systemName: "checkmark.circle.fill")
                        }
                        Text("Apply Custom LED State")
                            .font(.subheadline.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(CalixTheme.Colors.accent)
                .disabled(store.isBusy)
            }
        }
        .routerCard()
    }

    private func previewLEDIsLit(_ key: String) -> Bool {
        switch selectedMode {
        case .normal:
            return true
        case .stealthAllOff:
            return false
        case .custom:
            if customLEDs.isEmpty {
                return key == "power"
            }
            if let direct = customLEDs.first(where: { $0.key.lowercased().contains(key) })?.value {
                return direct
            }
            return customLEDs.values.contains(true)
        }
    }

    private func modeMetadata(for mode: LEDStealthMode) -> (icon: String, tint: Color, description: String) {
        switch mode {
        case .normal:
            return ("sun.max.fill", CalixTheme.Colors.healthy, "All status indicators stay lit at normal brightness.")
        case .stealthAllOff:
            return ("moon.stars.fill", CalixTheme.Colors.bandEthernet, "Turns off front-panel LEDs for dark rooms and bedrooms.")
        case .custom:
            return ("slider.horizontal.3", CalixTheme.Colors.band5GHz, "Selectively enable or suppress individual status LEDs.")
        }
    }

    private func formatLEDKey(_ raw: String) -> String {
        let cleaned = raw
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "led", with: "", options: .caseInsensitive)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? raw.uppercased() : cleaned.capitalized
    }

    private func syncFromStore() {
        guard let config = store.ledSuppression else { return }
        selectedMode = config.mode
        customLEDs = config.individualLEDs
    }

    private func refreshAndSync() async {
        await store.refreshSystemExtras()
        syncFromStore()
    }
}

// MARK: - 2. Advanced Protocols (SIP ALG, STP & IGMP/Multicast)

struct AdvancedProtocolsView: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var algDraft = ALGConfig(toggles: ["SIP": true])
    @State private var stpDraft = STPConfig(enable: 0, helloTime: 2, maxAge: 20, forwardDelay: 15)
    @State private var igmpDraft = IGMPConfig(
        igmpVer: 3,
        igmpQI: 125,
        igmpQRI: 10,
        igmpLMQI: 10,
        igmpRV: 2,
        igmpMaxGroups: 25,
        igmpMaxSources: 10,
        igmpMaxMembers: 25,
        igmpFastLeaveEnable: 1,
        igmpLan2LanMulticastEnable: 0,
        igmpJoinImmediateEnable: nil,
        enblIgmpSnp: 1,
        enblIgmpMode: 0
    )
    @State private var showAdvancedIGMPTimers = false
    @State private var showClearMCStatsConfirm = false

    var body: some View {
        ScrollView {
            VStack(spacing: CalixTheme.Spacing.lg) {
                if let err = store.errorMessage {
                    ErrorBanner(
                        message: err,
                        title: "Protocol Settings Error",
                        onRetry: { Task { await refreshAll() } },
                        onDismiss: { store.clearError() }
                    )
                }

                algCard
                stpCard
                igmpSettingsCard
                multicastStatsCard
            }
            .padding(.horizontal, CalixTheme.Spacing.lg)
            .padding(.vertical, CalixTheme.Spacing.md)
        }
        .routerCanvasBackground()
        .navigationTitle("ALG, STP & Multicast")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await refreshAll()
        }
        .task {
            syncDrafts()
            await refreshAll()
        }
        .confirmationDialog(
            "Clear Multicast Statistics?",
            isPresented: $showClearMCStatsConfirm,
            titleVisibility: .visible
        ) {
            Button("Clear Counters", role: .destructive) {
                Haptics.heavy()
                Task { await store.clearIGMPStats() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Resets all LAN and WAN IGMP multicast packet counters to zero.")
        }
    }

    // MARK: SIP ALG Card

    private var algCard: some View {
        let keys = algDraft.sortedProtocolKeys.isEmpty ? ["SIP"] : algDraft.sortedProtocolKeys
        return VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "Application-Level Gateway (ALG)",
                systemImage: "phone.connection",
                subtitle: "Protocol-aware NAT traversal helpers"
            )

            VStack(spacing: CalixTheme.Spacing.sm) {
                ForEach(keys, id: \.self) { protocolKey in
                    Toggle(isOn: Binding(
                        get: { algDraft.toggles[protocolKey] ?? true },
                        set: { newValue in
                            Haptics.light()
                            algDraft.toggles[protocolKey] = newValue
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(protocolKey) ALG")
                                .font(CalixTheme.Typography.cardTitle)
                            if protocolKey.uppercased() == "SIP" {
                                Text("Disable if VoIP or Wi-Fi Calling has one-way audio or drops.")
                                    .font(CalixTheme.Typography.caption)
                                    .foregroundStyle(CalixTheme.Colors.textSecondary)
                            }
                        }
                    }
                    .tint(CalixTheme.Colors.accent)

                    if protocolKey != keys.last {
                        Divider().overlay(CalixTheme.Colors.cardBorder.opacity(0.5))
                    }
                }
            }

            Button {
                Haptics.medium()
                let snapshot = algDraft
                Task {
                    await store.saveALGConfig(snapshot)
                    if store.errorMessage == nil { Haptics.success() }
                }
            } label: {
                Label("Save ALG Settings", systemImage: "checkmark.circle")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .tint(CalixTheme.Colors.accent)
            .disabled(store.isBusy)
        }
        .routerCard()
    }

    // MARK: Spanning Tree Protocol (STP) Card

    private var stpCard: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "Spanning Tree Protocol (STP)",
                systemImage: "point.3.connected.trianglepath.dotted",
                subtitle: "Prevents Layer-2 switching loops across Ethernet ports"
            )

            Toggle(isOn: Binding(
                get: { stpDraft.isEnabled },
                set: { newValue in
                    Haptics.light()
                    stpDraft.isEnabled = newValue
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Enable STP Bridge Control")
                        .font(CalixTheme.Typography.cardTitle)
                    Text(stpDraft.isEnabled ? "Loop protection active on LAN bridge" : "Disabled (default for simple flat LANs)")
                        .font(CalixTheme.Typography.caption)
                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                }
            }
            .tint(CalixTheme.Colors.accent)

            if stpDraft.isEnabled {
                Divider().overlay(CalixTheme.Colors.cardBorder.opacity(0.5))

                VStack(spacing: CalixTheme.Spacing.sm) {
                    Stepper("Hello Time: \(stpDraft.helloTime)s", value: $stpDraft.helloTime, in: 1...10)
                        .font(CalixTheme.Typography.body)
                        .monospacedDigit()
                    Stepper("Max Age: \(stpDraft.maxAge)s", value: $stpDraft.maxAge, in: 6...40)
                        .font(CalixTheme.Typography.body)
                        .monospacedDigit()
                    Stepper("Forward Delay: \(stpDraft.forwardDelay)s", value: $stpDraft.forwardDelay, in: 4...30)
                        .font(CalixTheme.Typography.body)
                        .monospacedDigit()
                }
            }

            Button {
                Haptics.medium()
                let snapshot = stpDraft
                Task {
                    await store.saveSTPConfig(snapshot)
                    if store.errorMessage == nil { Haptics.success() }
                }
            } label: {
                Label("Save STP Configuration", systemImage: "checkmark.circle")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.bordered)
            .tint(CalixTheme.Colors.accent)
            .disabled(store.isBusy)
        }
        .routerCard()
    }

    // MARK: IGMP / Multicast Settings Card

    private var igmpSettingsCard: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "IGMP & Multicast",
                systemImage: "dot.radiowaves.left.and.right",
                subtitle: "IPTV, mDNS & multicast forwarding behavior"
            )

            HStack {
                Text("IGMP Version")
                    .font(CalixTheme.Typography.cardTitle)
                Spacer()
                Picker("IGMP Version", selection: $igmpDraft.igmpVer) {
                    Text("v1").tag(1)
                    Text("v2").tag(2)
                    Text("v3").tag(3)
                }
                .pickerStyle(.segmented)
                .frame(width: 170)
                .onChange(of: igmpDraft.igmpVer) { _, newVer in
                    Haptics.selection()
                    if newVer == 1 {
                        igmpDraft.isFastLeaveEnabled = false
                    }
                }
            }

            Divider().overlay(CalixTheme.Colors.cardBorder.opacity(0.5))

            Toggle(isOn: Binding(
                get: { igmpDraft.isSnoopingEnabled },
                set: { newValue in
                    Haptics.light()
                    igmpDraft.isSnoopingEnabled = newValue
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("IGMP Snooping")
                        .font(CalixTheme.Typography.cardTitle)
                    Text("Restricts multicast streams only to subscribed LAN ports")
                        .font(CalixTheme.Typography.caption)
                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                }
            }
            .tint(CalixTheme.Colors.accent)

            if igmpDraft.isSnoopingEnabled {
                HStack {
                    Text("Snooping Mode")
                        .font(CalixTheme.Typography.cardTitle)
                    Spacer()
                    Picker("Snooping Mode", selection: $igmpDraft.enblIgmpMode) {
                        Text("Standard").tag(0)
                        Text("Blocking").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 185)
                    .onChange(of: igmpDraft.enblIgmpMode) { _, _ in
                        Haptics.selection()
                    }
                }
            }

            Toggle(isOn: Binding(
                get: { igmpDraft.isFastLeaveEnabled },
                set: { newValue in
                    Haptics.light()
                    igmpDraft.isFastLeaveEnabled = newValue
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Fast Leave")
                        .font(CalixTheme.Typography.cardTitle)
                    Text(igmpDraft.igmpVer == 1 ? "Requires IGMP v2 or v3" : "Immediately stops streams when a receiver leaves")
                        .font(CalixTheme.Typography.caption)
                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                }
            }
            .tint(CalixTheme.Colors.accent)
            .disabled(igmpDraft.igmpVer == 1)

            Toggle(isOn: Binding(
                get: { igmpDraft.igmpLan2LanMulticastEnable == 1 },
                set: { newValue in
                    Haptics.light()
                    igmpDraft.igmpLan2LanMulticastEnable = newValue ? 1 : 0
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("LAN-to-LAN Multicast")
                        .font(CalixTheme.Typography.cardTitle)
                    Text("Allows local multicast groups across internal interfaces")
                        .font(CalixTheme.Typography.caption)
                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                }
            }
            .tint(CalixTheme.Colors.accent)

            DisclosureGroup("Advanced Timers & Group Limits", isExpanded: $showAdvancedIGMPTimers) {
                VStack(spacing: CalixTheme.Spacing.sm) {
                    Stepper("Query Interval: \(igmpDraft.igmpQI)s", value: $igmpDraft.igmpQI, in: 10...600, step: 5)
                    Stepper("Query Response: \(igmpDraft.igmpQRI)s", value: $igmpDraft.igmpQRI, in: 1...60)
                    Stepper("Last Member Query: \(igmpDraft.igmpLMQI)s", value: $igmpDraft.igmpLMQI, in: 1...30)
                    Stepper("Robustness Value: \(igmpDraft.igmpRV)", value: $igmpDraft.igmpRV, in: 1...7)
                    Stepper("Max Groups: \(igmpDraft.igmpMaxGroups)", value: $igmpDraft.igmpMaxGroups, in: 1...256, step: 5)
                    Stepper("Max Sources: \(igmpDraft.igmpMaxSources)", value: $igmpDraft.igmpMaxSources, in: 1...128, step: 5)
                    Stepper("Max Members: \(igmpDraft.igmpMaxMembers)", value: $igmpDraft.igmpMaxMembers, in: 1...256, step: 5)
                }
                .font(CalixTheme.Typography.body)
                .monospacedDigit()
                .padding(.top, CalixTheme.Spacing.sm)
            }
            .font(CalixTheme.Typography.cardTitle)
            .tint(CalixTheme.Colors.accent)

            Button {
                Haptics.medium()
                let snapshot = igmpDraft
                Task {
                    await store.saveIGMPConfig(snapshot)
                    if store.errorMessage == nil { Haptics.success() }
                }
            } label: {
                Label("Save IGMP Settings", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
            }
            .buttonStyle(.borderedProminent)
            .tint(CalixTheme.Colors.accent)
            .disabled(store.isBusy)
        }
        .routerCard()
    }

    // MARK: Live Multicast Stats Card

    private var multicastStatsCard: some View {
        let stats = store.igmpStats
        let activeGroups = (stats?.lan?.ethEntries ?? []) + (stats?.lan?.wifiEntries ?? [])
        let ethCounters = stats?.lan?.ethernet ?? []
        let wifiCounters = stats?.lan?.wifi ?? []

        return VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "Live Multicast Telemetry",
                systemImage: "chart.bar.doc.horizontal",
                subtitle: "Active groups & IGMP report/query counters"
            ) {
                HStack(spacing: CalixTheme.Spacing.xs) {
                    Button {
                        Haptics.light()
                        Task { await store.refreshTablesAndLogs() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .accessibilityLabel("Refresh multicast stats")

                    Button(role: .destructive) {
                        Haptics.warning()
                        showClearMCStatsConfirm = true
                    } label: {
                        Image(systemName: "trash")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .tint(CalixTheme.Colors.critical)
                    .controlSize(.mini)
                    .disabled(stats == nil || store.isBusy)
                    .accessibilityLabel("Clear multicast stats")
                }
            }

            if let stats {
                // Active Groups
                VStack(alignment: .leading, spacing: CalixTheme.Spacing.xs) {
                    Text("ACTIVE MULTICAST GROUPS (\(activeGroups.count))")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .tracking(0.6)
                        .foregroundStyle(CalixTheme.Colors.textTertiary)

                    if activeGroups.isEmpty {
                        Text("No active multicast receivers currently joined.")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                    } else {
                        ForEach(activeGroups) { group in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(group.groupAddr)
                                        .font(CalixTheme.Typography.mono)
                                        .foregroundStyle(CalixTheme.Colors.textPrimary)
                                    Text("Reporter: \(group.repAddr) · \(group.lanPort ?? group.ssid ?? "LAN")")
                                        .font(CalixTheme.Typography.caption)
                                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                                }
                                Spacer()
                                if let timeout = group.timeout {
                                    Text("\(timeout)s")
                                        .font(CalixTheme.Typography.monoCaption)
                                        .foregroundStyle(CalixTheme.Colors.accent)
                                }
                            }
                            .padding(CalixTheme.Spacing.sm)
                            .background(
                                CalixTheme.Colors.cardSurfaceElevated,
                                in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
                            )
                        }
                    }
                }

                // Ethernet Port Counters
                if !ethCounters.isEmpty {
                    Divider().overlay(CalixTheme.Colors.cardBorder.opacity(0.5))
                    VStack(alignment: .leading, spacing: CalixTheme.Spacing.xs) {
                        Text("LAN ETHERNET COUNTERS")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .tracking(0.6)
                            .foregroundStyle(CalixTheme.Colors.textTertiary)

                        ForEach(ethCounters) { port in
                            counterRow(
                                name: port.portName,
                                v1: port.v1RepIn,
                                v2: port.v2RepIn,
                                v3: port.v3RepIn,
                                leaves: port.v2LeaveIn
                            )
                        }
                    }
                }

                // Wi-Fi SSID Counters
                if !wifiCounters.isEmpty {
                    Divider().overlay(CalixTheme.Colors.cardBorder.opacity(0.5))
                    VStack(alignment: .leading, spacing: CalixTheme.Spacing.xs) {
                        Text("WI-FI SSID COUNTERS")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .tracking(0.6)
                            .foregroundStyle(CalixTheme.Colors.textTertiary)

                        ForEach(wifiCounters) { ssid in
                            counterRow(
                                name: ssid.ssid,
                                v1: ssid.v1RepIn,
                                v2: ssid.v2RepIn,
                                v3: ssid.v3RepIn,
                                leaves: ssid.v2LeaveIn
                            )
                        }
                    }
                }

                // WAN / LAN Query Summary
                if let wan = stats.wan {
                    Divider().overlay(CalixTheme.Colors.cardBorder.opacity(0.5))
                    VStack(alignment: .leading, spacing: CalixTheme.Spacing.xs) {
                        Text("WAN UPSTREAM SUMMARY")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .tracking(0.6)
                            .foregroundStyle(CalixTheme.Colors.textTertiary)

                        HStack(spacing: CalixTheme.Spacing.sm) {
                            compactCounterPill(
                                label: "Queries In",
                                value: (wan.gnQueryInV1 ?? 0) + (wan.gnQueryInV2 ?? 0) + (wan.gnQueryInV3 ?? 0)
                            )
                            compactCounterPill(
                                label: "Reports Out",
                                value: (wan.v1ReportOut ?? 0) + (wan.v2ReportOut ?? 0) + (wan.v3ReportOut ?? 0)
                            )
                            compactCounterPill(
                                label: "Leaves Out",
                                value: wan.v2LeaveOut ?? 0
                            )
                        }
                    }
                }
            } else {
                Text("Pull down or tap refresh to load live IGMP multicast counters from the gateway.")
                    .font(CalixTheme.Typography.cardSubtitle)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
            }
        }
        .routerCard()
    }

    private func counterRow(name: String, v1: Int, v2: Int, v3: Int, leaves: Int) -> some View {
        HStack {
            Text(name)
                .font(CalixTheme.Typography.cardTitle)
                .foregroundStyle(CalixTheme.Colors.textPrimary)
                .lineLimit(1)
            Spacer()
            Text("v1:\(v1) · v2:\(v2) · v3:\(v3) · L:\(leaves)")
                .font(CalixTheme.Typography.monoCaption)
                .monospacedDigit()
                .foregroundStyle(CalixTheme.Colors.textSecondary)
        }
        .padding(.horizontal, CalixTheme.Spacing.sm)
        .padding(.vertical, 6)
        .background(
            CalixTheme.Colors.cardSurfaceElevated.opacity(colorScheme == .dark ? 0.65 : 0.85),
            in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
        )
    }

    private func compactCounterPill(label: String, value: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(CalixTheme.Typography.caption)
                .foregroundStyle(CalixTheme.Colors.textSecondary)
            Text(TelemetryFormatter.abbreviatedCount(value))
                .font(CalixTheme.Typography.metricCompact)
                .monospacedDigit()
                .foregroundStyle(CalixTheme.Colors.accent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(CalixTheme.Spacing.sm)
        .background(
            CalixTheme.Colors.cardSurfaceElevated,
            in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
        )
    }

    private func syncDrafts() {
        if let alg = store.algConfig {
            algDraft = alg
        }
        if let stp = store.stpConfig {
            stpDraft = stp
        }
        if let igmp = store.igmpConfig {
            igmpDraft = igmp
        }
    }

    private func refreshAll() async {
        await store.refreshSystemExtras()
        await store.refreshTablesAndLogs()
        syncDrafts()
    }
}

// MARK: - 3. Timezone & Gateway Clock View

struct TimezoneView: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedZoneName: String = TimezoneOption.commonZones.first?.name ?? "Coordinated Universal Time"
    @State private var selectedOffsetSeconds: Int = 0
    @State private var daylightSaving: Bool = true
    @State private var searchText: String = ""

    private var isWritable: Bool {
        store.timezoneConfig?.writable ?? true
    }

    private var availableZones: [TimezoneOption] {
        var zones = TimezoneOption.commonZones
        if let current = store.timezoneConfig?.timezone,
           !current.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           !zones.contains(where: { $0.name == current }) {
            zones.insert(TimezoneOption(name: current, offsetSeconds: selectedOffsetSeconds), at: 0)
        }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return zones }
        return zones.filter {
            $0.name.lowercased().contains(query) || formatUTCOffset($0.offsetSeconds).lowercased().contains(query)
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: CalixTheme.Spacing.lg) {
                if let err = store.errorMessage {
                    ErrorBanner(
                        message: err,
                        title: "Clock Update Error",
                        onRetry: { Task { await refreshAndSync() } },
                        onDismiss: { store.clearError() }
                    )
                }

                gatewayClockHeroCard
                optionsCard
                timezoneListCard
            }
            .padding(.horizontal, CalixTheme.Spacing.lg)
            .padding(.vertical, CalixTheme.Spacing.md)
        }
        .routerCanvasBackground()
        .navigationTitle("Timezone & Clock")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, prompt: "Search region or UTC offset")
        .refreshable {
            await refreshAndSync()
        }
        .task {
            syncFromStore()
            if store.timezoneConfig == nil || store.routerDateTime.isEmpty {
                await store.refreshSystemExtras()
                syncFromStore()
            }
        }
    }

    private var gatewayClockHeroCard: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        StatusPulseDot(color: CalixTheme.Colors.healthy, size: 6, animate: !store.routerDateTime.isEmpty)
                        Text("GATEWAY SYSTEM CLOCK")
                            .font(CalixTheme.Typography.badge)
                            .tracking(0.6)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                    }

                    Text(store.routerDateTime.isEmpty ? "Fetching gateway time…" : store.routerDateTime)
                        .font(.system(.title3, design: .monospaced, weight: .bold))
                        .foregroundStyle(CalixTheme.Colors.textPrimary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()

                Button {
                    Haptics.light()
                    Task { await refreshAndSync() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .accessibilityLabel("Refresh gateway clock")
            }

            Divider().overlay(CalixTheme.Colors.cardBorder.opacity(0.5))

            HStack {
                Label(
                    store.timezoneConfig?.timezone ?? selectedZoneName,
                    systemImage: "globe"
                )
                .font(CalixTheme.Typography.caption)
                .foregroundStyle(CalixTheme.Colors.textSecondary)
                .lineLimit(1)

                Spacer()

                if !isWritable {
                    Text("ISP-LOCKED")
                        .font(CalixTheme.Typography.badge)
                        .foregroundStyle(CalixTheme.Colors.warning)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(CalixTheme.Colors.warning.opacity(0.15), in: Capsule())
                }
            }
        }
        .routerCard(style: .tinted(CalixTheme.Colors.accent))
    }

    private var optionsCard: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            Toggle(isOn: $daylightSaving) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Daylight Saving Time (DST)")
                        .font(CalixTheme.Typography.cardTitle)
                    Text("Automatically adjust gateway clock for summer time")
                        .font(CalixTheme.Typography.caption)
                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                }
            }
            .tint(CalixTheme.Colors.accent)
            .disabled(!isWritable || store.isBusy)
            .onChange(of: daylightSaving) { _, _ in
                Haptics.light()
            }

            Divider().overlay(CalixTheme.Colors.cardBorder.opacity(0.5))

            HStack(spacing: CalixTheme.Spacing.sm) {
                Button {
                    matchDeviceTimezone()
                } label: {
                    Label("Match This Device", systemImage: "location.fill")
                        .font(.footnote.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .tint(CalixTheme.Colors.band5GHz)
                .disabled(!isWritable || store.isBusy)

                Spacer()

                Button {
                    Haptics.medium()
                    let name = selectedZoneName
                    let offset = selectedOffsetSeconds
                    let dst = daylightSaving
                    Task {
                        await store.setTimezone(name: name, offsetSeconds: offset, daylightSaving: dst)
                        if store.errorMessage == nil {
                            Haptics.success()
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        if store.isBusy {
                            ProgressView().controlSize(.small).tint(.white)
                        } else {
                            Image(systemName: "checkmark.circle.fill")
                        }
                        Text("Apply")
                            .font(.subheadline.weight(.semibold))
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(CalixTheme.Colors.accent)
                .disabled(!isWritable || store.isBusy)
            }
        }
        .routerCard()
    }

    private var timezoneListCard: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.sm) {
            CalixSectionHeader(
                "Select Timezone",
                systemImage: "clock.badge.checkmark",
                subtitle: isWritable ? "Choose a region and tap Apply above" : "Managed by service provider"
            )

            VStack(spacing: 0) {
                ForEach(availableZones) { zone in
                    let isSelected = zone.name == selectedZoneName
                    Button {
                        guard isWritable else { return }
                        Haptics.selection()
                        selectedZoneName = zone.name
                        selectedOffsetSeconds = zone.offsetSeconds
                    } label: {
                        HStack(spacing: CalixTheme.Spacing.md) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(zone.name)
                                    .font(CalixTheme.Typography.cardTitle)
                                    .foregroundStyle(CalixTheme.Colors.textPrimary)
                                    .multilineTextAlignment(.leading)
                                Text(formatUTCOffset(zone.offsetSeconds))
                                    .font(CalixTheme.Typography.monoCaption)
                                    .foregroundStyle(CalixTheme.Colors.textSecondary)
                            }
                            Spacer()
                            if isSelected {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(CalixTheme.Colors.accent)
                            }
                        }
                        .padding(.vertical, 10)
                        .padding(.horizontal, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!isWritable)

                    if zone.id != availableZones.last?.id {
                        Divider().overlay(CalixTheme.Colors.cardBorder.opacity(0.45))
                    }
                }
            }
            .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.lg)
        }
    }

    private func matchDeviceTimezone() {
        let localOffset = TimeZone.current.secondsFromGMT() - Int(TimeZone.current.daylightSavingTimeOffset())
        if let closest = TimezoneOption.commonZones.min(by: {
            abs($0.offsetSeconds - localOffset) < abs($1.offsetSeconds - localOffset)
        }) {
            Haptics.selection()
            selectedZoneName = closest.name
            selectedOffsetSeconds = closest.offsetSeconds
            daylightSaving = TimeZone.current.isDaylightSavingTime()
            store.showToast("Matched \(closest.name) (\(formatUTCOffset(closest.offsetSeconds))).")
        }
    }

    private func formatUTCOffset(_ seconds: Int) -> String {
        let sign = seconds >= 0 ? "+" : "-"
        let absSeconds = abs(seconds)
        let hours = absSeconds / 3600
        let minutes = (absSeconds % 3600) / 60
        return String(format: "UTC%@%02d:%02d", sign, hours, minutes)
    }

    private func syncFromStore() {
        guard let cfg = store.timezoneConfig else { return }
        selectedZoneName = cfg.timezone
        daylightSaving = cfg.isDaylightSavingEnabled
        if let known = TimezoneOption.commonZones.first(where: { $0.name == cfg.timezone }) {
            selectedOffsetSeconds = known.offsetSeconds
        }
    }

    private func refreshAndSync() async {
        await store.refreshSystemExtras()
        syncFromStore()
    }
}

// MARK: - 4. Support Inspector (TR-069, Firmware, Community Wi-Fi & Board Capabilities)

struct SupportInspectorView: View {
    private enum InspectorSection: String, CaseIterable, Identifiable {
        case firmware = "Firmware"
        case tr069 = "TR-069"
        case communityWiFi = "Community Wi-Fi"
        case capabilities = "Board Caps"
        var id: String { rawValue }
    }

    @Environment(RouterStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedSection: InspectorSection = .firmware
    @State private var selectedACSManager: TR069Manager = .main
    @State private var supplementalTR069: TR069Status?
    @State private var isLoadingSupplemental = false
    @State private var showRawCapabilitiesJSON = false

    private var activeTR069: TR069Status? {
        selectedACSManager == .main ? store.tr069Status : supplementalTR069
    }

    var body: some View {
        ScrollView {
            VStack(spacing: CalixTheme.Spacing.lg) {
                if let err = store.errorMessage {
                    ErrorBanner(
                        message: err,
                        title: "Inspector Error",
                        onRetry: { Task { await refreshInspectorData() } },
                        onDismiss: { store.clearError() }
                    )
                }

                sectionPickerBar

                switch selectedSection {
                case .firmware:
                    firmwareAndIdentityContent
                case .tr069:
                    tr069Content
                case .communityWiFi:
                    communityWiFiContent
                case .capabilities:
                    boardCapabilitiesContent
                }
            }
            .padding(.horizontal, CalixTheme.Spacing.lg)
            .padding(.vertical, CalixTheme.Spacing.md)
        }
        .routerCanvasBackground()
        .navigationTitle("Support Inspector")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Haptics.light()
                    Task { await refreshInspectorData() }
                } label: {
                    if store.isBusy || isLoadingSupplemental {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .disabled(store.isBusy || isLoadingSupplemental)
                .accessibilityLabel("Refresh inspector telemetry")
            }
        }
        .refreshable {
            await refreshInspectorData()
        }
        .task {
            await refreshInspectorData()
        }
    }

    private var sectionPickerBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: CalixTheme.Spacing.sm) {
                ForEach(InspectorSection.allCases) { section in
                    let isSelected = selectedSection == section
                    Button {
                        Haptics.selection()
                        selectedSection = section
                    } label: {
                        Text(section.rawValue)
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(isSelected ? .white : CalixTheme.Colors.textPrimary)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 8)
                            .background(
                                isSelected
                                    ? AnyShapeStyle(CalixTheme.Colors.accent)
                                    : AnyShapeStyle(CalixTheme.Colors.cardSurface),
                                in: Capsule()
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(
                                        isSelected ? CalixTheme.Colors.accent : CalixTheme.Colors.cardBorder.opacity(0.75),
                                        lineWidth: 0.85
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: Firmware & Identity Tab

    private var firmwareAndIdentityContent: some View {
        VStack(spacing: CalixTheme.Spacing.lg) {
            if let identity = store.systemIdentity {
                VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                    CalixSectionHeader(
                        "Gateway Identity",
                        systemImage: "cpu",
                        subtitle: identity.isWAPMode ? "Wireless Access Point Mode" : "Residential Gateway Mode"
                    ) {
                        badgePill(
                            identity.isSupportSession ? "SUPPORT" : (identity.isReadOnlySession ? "READ-ONLY" : "STANDARD"),
                            tint: identity.isSupportSession ? CalixTheme.Colors.healthy : CalixTheme.Colors.accent
                        )
                    }

                    VStack(spacing: 0) {
                        inspectorRow("Model", value: identity.model, mono: true)
                        rowDivider
                        inspectorRow("Software Version", value: identity.softwareVersion, mono: true)
                        rowDivider
                        inspectorRow("Serial Number", value: identity.serialNumber, mono: true)
                        rowDivider
                        inspectorRow("FSAN", value: identity.fsan, mono: true)
                        rowDivider
                        inspectorRow("WAN MAC", value: identity.wanMACAddress, mono: true)
                        rowDivider
                        inspectorRow("WAN Type", value: identity.wanType)
                        rowDivider
                        inspectorRow("Operational Mode", value: identity.operationalMode)
                        rowDivider
                        inspectorRow("Mgmt Protocol", value: identity.managementProtocol)
                        rowDivider
                        inspectorRow("Smart Activate", value: identity.supportsSmartActivate ? "Supported" : "Unavailable")
                    }
                }
                .routerCard()
            }

            if let sw = store.softwareImages {
                VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                    CalixSectionHeader(
                        "Dual-Bank Firmware Images",
                        systemImage: "externaldrive.badge.checkmark",
                        subtitle: "Active Boot Partition: \(sw.activeImage)"
                    )

                    let isBank1Active = sw.activeImage.contains("1")
                    HStack(spacing: CalixTheme.Spacing.sm) {
                        firmwareBankCard(
                            title: "Image Bank 1",
                            version: sw.image1Version,
                            status: sw.image1Status,
                            isActive: isBank1Active
                        )
                        firmwareBankCard(
                            title: "Image Bank 2",
                            version: sw.image2Version,
                            status: sw.image2Status,
                            isActive: !isBank1Active && sw.activeImage.contains("2")
                        )
                    }
                }
                .routerCard()
            }

            VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                CalixSectionHeader(
                    "Firmware Upgrade History",
                    systemImage: "clock.arrow.circlepath",
                    subtitle: "\(store.upgradeHistory.count) recorded update\(store.upgradeHistory.count == 1 ? "" : "s")"
                )

                if store.upgradeHistory.isEmpty {
                    EmptyStateCard(
                        title: "No Upgrade History",
                        message: "No previous firmware flash events were reported by the gateway.",
                        systemImage: "arrow.down.circle"
                    )
                } else {
                    VStack(spacing: CalixTheme.Spacing.sm) {
                        ForEach(store.upgradeHistory) { entry in
                            let isSuccess = entry.status.localizedCaseInsensitiveContains("success")
                                || entry.status.localizedCaseInsensitiveContains("ok")
                                || entry.status.localizedCaseInsensitiveContains("complete")
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(entry.version)
                                        .font(CalixTheme.Typography.mono)
                                        .foregroundStyle(CalixTheme.Colors.textPrimary)
                                        .textSelection(.enabled)
                                    Spacer()
                                    badgePill(
                                        entry.status.isEmpty ? "Recorded" : entry.status,
                                        tint: isSuccess ? CalixTheme.Colors.healthy : CalixTheme.Colors.warning
                                    )
                                }

                                HStack(spacing: CalixTheme.Spacing.md) {
                                    Label("\(entry.date) \(entry.time)", systemImage: "calendar")
                                    Label("Bank \(entry.image)", systemImage: "internaldrive")
                                    if !entry.type.isEmpty {
                                        Label(entry.type, systemImage: "tag")
                                    }
                                }
                                .font(CalixTheme.Typography.caption)
                                .foregroundStyle(CalixTheme.Colors.textSecondary)
                                .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.md)
                        }
                    }
                }
            }
        }
    }

    private func firmwareBankCard(title: String, version: String, status: String, isActive: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(CalixTheme.Typography.cardTitle)
                    .foregroundStyle(CalixTheme.Colors.textPrimary)
                Spacer()
                if isActive {
                    badgePill("ACTIVE", tint: CalixTheme.Colors.healthy)
                }
            }
            Text(version.isEmpty ? "—" : version)
                .font(CalixTheme.Typography.monoCaption)
                .foregroundStyle(CalixTheme.Colors.textPrimary)
                .textSelection(.enabled)
                .lineLimit(2)
            Text(status.isEmpty ? "Standby" : status)
                .font(CalixTheme.Typography.caption)
                .foregroundStyle(CalixTheme.Colors.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(CalixTheme.Spacing.md)
        .background(
            isActive
                ? CalixTheme.Colors.healthy.opacity(colorScheme == .dark ? 0.14 : 0.08)
                : CalixTheme.Colors.cardSurfaceElevated,
            in: RoundedRectangle(cornerRadius: CalixTheme.Radius.md, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: CalixTheme.Radius.md, style: .continuous)
                .strokeBorder(
                    isActive ? CalixTheme.Colors.healthy.opacity(0.5) : CalixTheme.Colors.cardBorder.opacity(0.6),
                    lineWidth: 1
                )
        )
    }

    // MARK: TR-069 / CWMP Inspector Tab

    private var tr069Content: some View {
        VStack(spacing: CalixTheme.Spacing.lg) {
            VStack(alignment: .leading, spacing: CalixTheme.Spacing.sm) {
                HStack {
                    Label("Read-Only CWMP Inspector", systemImage: "lock.shield.fill")
                        .font(CalixTheme.Typography.cardTitle)
                        .foregroundStyle(CalixTheme.Colors.textPrimary)
                    Spacer()
                    badgePill("SECRETS REDACTED", tint: CalixTheme.Colors.bandEthernet)
                }
                Text("ACS, Connection Request, and STUN passwords are intentionally omitted by the client.")
                    .font(CalixTheme.Typography.caption)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)

                Picker("ACS Manager", selection: $selectedACSManager) {
                    ForEach(TR069Manager.allCases) { mgr in
                        Text(mgr.title).tag(mgr)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: selectedACSManager) { _, newValue in
                    Haptics.selection()
                    if newValue == .supplemental && supplementalTR069 == nil {
                        Task { await loadSupplementalTR069() }
                    }
                }
            }
            .routerCard()

            if isLoadingSupplemental && selectedACSManager == .supplemental {
                ProgressView("Loading Supplemental ACS…")
                    .frame(maxWidth: .infinity, minHeight: 120)
                    .routerCard()
            } else if let tr = activeTR069 {
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: CalixTheme.Spacing.sm),
                        GridItem(.flexible(), spacing: CalixTheme.Spacing.sm)
                    ],
                    spacing: CalixTheme.Spacing.sm
                ) {
                    MetricTile(
                        title: "Bootstrap",
                        value: tr.isBootstrapped ? "Active" : "Pending",
                        subtitle: tr.manager.title,
                        systemImage: tr.isBootstrapped ? "checkmark.seal.fill" : "clock",
                        tint: tr.isBootstrapped ? CalixTheme.Colors.healthy : CalixTheme.Colors.warning
                    )
                    MetricTile(
                        title: "Auth Failures",
                        value: "\(tr.authenticationFailures)",
                        subtitle: tr.authenticationFailures == 0 ? "Clean handshake" : "Check ACS creds",
                        systemImage: "exclamationmark.shield",
                        tint: tr.authenticationFailures == 0 ? CalixTheme.Colors.healthy : CalixTheme.Colors.critical
                    )
                    MetricTile(
                        title: "Periodic Inform",
                        value: tr.periodicInformEnabled ? "\(tr.periodicInformIntervalSeconds)s" : "Off",
                        subtitle: tr.lastPeriodicInform.isEmpty ? "No timestamp" : tr.lastPeriodicInform,
                        systemImage: "timer",
                        tint: CalixTheme.Colors.band5GHz
                    )
                    MetricTile(
                        title: "STUN / NAT",
                        value: tr.stunEnabled ? (tr.natDetected ? "NAT" : "Direct") : "Off",
                        subtitle: "IP Stack: \(tr.ipVersion)",
                        systemImage: "network.badge.shield.half.filled",
                        tint: tr.stunEnabled ? CalixTheme.Colors.bandEthernet : .secondary
                    )
                }

                VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                    CalixSectionHeader("ACS & Connection Request", systemImage: "server.rack")
                    VStack(spacing: 0) {
                        inspectorRow("ACS URL", value: tr.acsURL, mono: true)
                        rowDivider
                        inspectorRow("ACS Username", value: tr.acsUsername, mono: true)
                        if !tr.otherACSURL.isEmpty {
                            rowDivider
                            inspectorRow("Alternate ACS", value: tr.otherACSURL, mono: true)
                        }
                        rowDivider
                        inspectorRow("Conn Req URL", value: tr.connectionRequestURL, mono: true)
                        rowDivider
                        inspectorRow("Conn Req User", value: tr.connectionRequestUsername, mono: true)
                        rowDivider
                        inspectorRow("Bound WAN IF", value: tr.boundWANInterface, mono: true)
                        rowDivider
                        inspectorRow("Last Inform", value: tr.lastPeriodicInform, mono: true)
                    }
                }
                .routerCard()

                VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                    CalixSectionHeader("STUN Traversal", systemImage: "arrow.left.arrow.right.circle")
                    VStack(spacing: 0) {
                        inspectorRow("STUN Enabled", value: tr.stunEnabled ? "Yes" : "No")
                        rowDivider
                        inspectorRow(
                            "STUN Server",
                            value: tr.stunServerAddress.isEmpty ? "—" : "\(tr.stunServerAddress):\(tr.stunServerPort)",
                            mono: true
                        )
                        rowDivider
                        inspectorRow("Keep-Alive Window", value: "\(tr.stunMinKeepAliveSeconds)s – \(tr.stunMaxKeepAliveSeconds)s", mono: true)
                        rowDivider
                        inspectorRow("NAT Detected", value: tr.natDetected ? "Yes" : "No")
                        rowDivider
                        inspectorRow("UDP Conn Req Addr", value: tr.udpConnectionRequestAddress, mono: true)
                    }
                }
                .routerCard()
            } else {
                EmptyStateCard(
                    title: "TR-069 Status Unavailable",
                    message: "This gateway may use OMCI provisioning or restrict CWMP inspection for the current account.",
                    systemImage: "server.rack",
                    actionTitle: "Reload TR-069",
                    action: {
                        Task {
                            if selectedACSManager == .main {
                                await store.refreshSystemExtras()
                            } else {
                                await loadSupplementalTR069()
                            }
                        }
                    }
                )
            }
        }
    }

    // MARK: Community Wi-Fi Tab

    private var communityWiFiContent: some View {
        VStack(spacing: CalixTheme.Spacing.lg) {
            if let status = store.communityWiFiStatus {
                let tunnelHealth = HealthStatus(routerColor: status.primaryTunnelState)
                VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                    CalixSectionHeader("Community Wi-Fi Tunnel Status", systemImage: "wifi.circle.fill") {
                        badgePill(status.primaryTunnelState.isEmpty ? "Unknown" : status.primaryTunnelState, tint: tunnelHealth.color)
                    }

                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: CalixTheme.Spacing.sm),
                            GridItem(.flexible(), spacing: CalixTheme.Spacing.sm)
                        ],
                        spacing: CalixTheme.Spacing.sm
                    ) {
                        MetricTile(
                            title: "Active Users",
                            value: "\(status.numOfUsers)",
                            subtitle: "Connected hotspot clients",
                            systemImage: "person.2.wave.2.fill",
                            tint: CalixTheme.Colors.bandGuest
                        )
                        MetricTile(
                            title: "Tunnel Uptime",
                            value: status.primaryTunnelUptime.isEmpty ? "—" : status.primaryTunnelUptime,
                            subtitle: "GRE / L2TP primary",
                            systemImage: "clock.fill",
                            tint: CalixTheme.Colors.band5GHz
                        )
                        MetricTile(
                            title: "RX Packets",
                            value: TelemetryFormatter.abbreviatedCount(status.rxPackets),
                            subtitle: "Inbound tunnel traffic",
                            systemImage: "arrow.down.circle.fill",
                            tint: CalixTheme.Colors.healthy
                        )
                        MetricTile(
                            title: "TX Packets",
                            value: TelemetryFormatter.abbreviatedCount(status.txPackets),
                            subtitle: "Outbound tunnel traffic",
                            systemImage: "arrow.up.circle.fill",
                            tint: CalixTheme.Colors.bandEthernet
                        )
                    }
                }
                .routerCard()
            }

            if let cfg = store.communityWiFiConfig {
                VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                    CalixSectionHeader("Community Wi-Fi Provisioning", systemImage: "antenna.radiowaves.left.and.right") {
                        badgePill(cfg.enabled == 1 ? "ENABLED" : "DISABLED", tint: cfg.enabled == 1 ? CalixTheme.Colors.healthy : .secondary)
                    }

                    VStack(spacing: 0) {
                        inspectorRow("Tunnel Destination IP", value: cfg.primaryTunnelDestinationIP, mono: true)
                        rowDivider
                        inspectorRow("Circuit ID Type", value: cfg.circuitIdType, mono: true)
                        rowDivider
                        inspectorRow("Remote ID Type", value: cfg.remoteIdType, mono: true)
                        rowDivider
                        inspectorRow("Unique String", value: cfg.uniqueString, mono: true)
                        rowDivider
                        inspectorRow("Available SSIDs", value: cfg.availableSSIDs.isEmpty ? "None" : cfg.availableSSIDs.joined(separator: ", "))
                    }
                }
                .routerCard()
            }

            if store.communityWiFiStatus == nil && store.communityWiFiConfig == nil {
                EmptyStateCard(
                    title: "Community Wi-Fi Not Provisioned",
                    message: "This Calix gateway does not expose active ISP hotspot / Community Wi-Fi configuration.",
                    systemImage: "wifi.slash",
                    actionTitle: "Refresh",
                    action: { Task { await store.refreshWiFiExtras() } }
                )
            }
        }
    }

    // MARK: Board Capabilities Tab

    private var boardCapabilitiesContent: some View {
        VStack(spacing: CalixTheme.Spacing.lg) {
            if let caps = store.boardCapabilities {
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: CalixTheme.Spacing.sm),
                        GridItem(.flexible(), spacing: CalixTheme.Spacing.sm)
                    ],
                    spacing: CalixTheme.Spacing.sm
                ) {
                    MetricTile(
                        title: "Gigabit LAN",
                        value: "\(caps.gethPorts)",
                        subtitle: "Eth \(caps.ethPorts) · Fast \(caps.fethPorts)",
                        systemImage: "cable.connector",
                        tint: CalixTheme.Colors.bandEthernet
                    )
                    MetricTile(
                        title: "Wi-Fi Radios",
                        value: "\(caps.wlPorts)",
                        subtitle: "2.4G: \(caps.wl24Ports) · 5G: \(caps.wl5Ports)",
                        systemImage: "wifi",
                        tint: CalixTheme.Colors.band5GHz
                    )
                    MetricTile(
                        title: "5 GHz Chipset",
                        value: caps.wl5Type.isEmpty ? "—" : caps.wl5Type.uppercased(),
                        subtitle: caps.supportsFCSOn5G ? "FCS Supported" : "Standard PHY",
                        systemImage: "cpu.fill",
                        tint: CalixTheme.Colors.accent
                    )
                    MetricTile(
                        title: "Aux Ports",
                        value: "\(caps.potsPorts + caps.usbPorts + caps.rfPorts)",
                        subtitle: "POTS \(caps.potsPorts) · USB \(caps.usbPorts) · RF \(caps.rfPorts)",
                        systemImage: "point.topleft.down.to.point.bottomright.curvepath",
                        tint: CalixTheme.Colors.band24GHz
                    )
                }

                VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                    CalixSectionHeader("Hardware Feature Matrix", systemImage: "checklist")
                    VStack(spacing: 0) {
                        inspectorRow("Gateway Routing Support", value: caps.gwSupport == 1 ? "Supported" : "No")
                        rowDivider
                        inspectorRow("Power over Ethernet (PoE)", value: caps.supportsPoE ? "Supported" : "No")
                        rowDivider
                        inspectorRow("Battery Backup (UPS)", value: caps.supportsUPS ? "Supported" : "No")
                        rowDivider
                        inspectorRow("5 GHz Fast Channel Switch", value: caps.supportsFCSOn5G ? "Supported (Broadcom)" : "No")
                        rowDivider
                        inspectorRow("Voice / POTS Ports", value: "\(caps.potsPorts)")
                        rowDivider
                        inspectorRow("USB Ports", value: "\(caps.usbPorts)")
                        rowDivider
                        inspectorRow("RF Video Overlay Ports", value: "\(caps.rfPorts)")
                    }
                }
                .routerCard()

                // Raw JSON Inspector
                VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                    let jsonText = prettyCapabilitiesJSON(caps)
                    DisclosureGroup("Raw Board Capabilities JSON", isExpanded: $showRawCapabilitiesJSON) {
                        VStack(alignment: .trailing, spacing: CalixTheme.Spacing.sm) {
                            Button {
                                #if canImport(UIKit)
                                UIPasteboard.general.string = jsonText
                                #endif
                                Haptics.success()
                                store.showToast("Board capabilities JSON copied.")
                            } label: {
                                Label("Copy JSON", systemImage: "doc.on.doc")
                                    .font(.caption.weight(.semibold))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)

                            ScrollView(.horizontal, showsIndicators: false) {
                                Text(jsonText)
                                    .font(CalixTheme.Typography.monoCaption)
                                    .foregroundStyle(CalixTheme.Colors.textPrimary)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(CalixTheme.Spacing.md)
                            .background(
                                CalixTheme.Colors.cardSurfaceElevated,
                                in: RoundedRectangle(cornerRadius: CalixTheme.Radius.md, style: .continuous)
                            )
                        }
                        .padding(.top, CalixTheme.Spacing.sm)
                    }
                    .font(CalixTheme.Typography.cardTitle)
                    .tint(CalixTheme.Colors.accent)
                }
                .routerCard()
            } else {
                EmptyStateCard(
                    title: "Board Capabilities Not Loaded",
                    message: "Pull down to query hardware port counts and radio chipset capabilities from board_capabilities.cmd.",
                    systemImage: "cpu",
                    actionTitle: "Load Capabilities",
                    action: { Task { await store.refreshDashboard() } }
                )
            }
        }
    }

    // MARK: Shared Inspector Helpers

    private var rowDivider: some View {
        Divider().overlay(CalixTheme.Colors.cardBorder.opacity(0.45))
    }

    private func inspectorRow(_ title: String, value: String, mono: Bool = false) -> some View {
        let display = value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "—" : value
        return HStack(alignment: .firstTextBaseline, spacing: CalixTheme.Spacing.md) {
            Text(title)
                .font(CalixTheme.Typography.cardSubtitle)
                .foregroundStyle(CalixTheme.Colors.textSecondary)
            Spacer(minLength: CalixTheme.Spacing.sm)
            Text(display)
                .font(mono ? CalixTheme.Typography.monoCaption : CalixTheme.Typography.cardTitle)
                .foregroundStyle(CalixTheme.Colors.textPrimary)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
        .padding(.vertical, 8)
    }

    private func badgePill(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(CalixTheme.Typography.badge)
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(tint.opacity(colorScheme == .dark ? 0.20 : 0.12), in: Capsule())
    }

    private func prettyCapabilitiesJSON(_ caps: BoardCapabilities) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(caps),
              let string = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return string
    }

    private func loadSupplementalTR069() async {
        isLoadingSupplemental = true
        defer { isLoadingSupplemental = false }
        supplementalTR069 = try? await store.client.fetchTR069Status(manager: .supplemental)
    }

    private func refreshInspectorData() async {
        await store.refreshDashboard()
        await store.refreshSystemExtras()
        await store.refreshWiFiExtras()
        if selectedACSManager == .supplemental {
            await loadSupplementalTR069()
        }
    }
}
