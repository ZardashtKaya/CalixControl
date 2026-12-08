import SwiftUI

struct ToolsView: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var showRebootStep1Dialog = false
    @State private var showRebootStep2Alert = false
    @State private var showClearKeychainConfirm = false
    @State private var isExportingBackup = false
    @State private var isVerifyingBiometrics = false

    private var ledMode: LEDStealthMode {
        store.ledSuppression?.mode ?? .normal
    }

    private var protocolSummaryText: String {
        var parts: [String] = []
        if let alg = store.algConfig {
            parts.append("SIP \(alg.sipEnabled ? "On" : "Off")")
        }
        if let stp = store.stpConfig {
            parts.append("STP \(stp.isEnabled ? "On" : "Off")")
        }
        if let igmp = store.igmpConfig {
            parts.append("IGMP v\(igmp.igmpVer)")
        }
        return parts.isEmpty ? "SIP ALG, STP & Multicast" : parts.joined(separator: " · ")
    }

    private var totalLogCount: Int {
        (store.systemLogs?.entries.count ?? 0)
            + store.firewallLogs.count
            + (store.webActivityLogs?.entries.count ?? 0)
            + store.igmpLogs.count
    }

    private var liveLatencyBadge: String? {
        guard let ms = store.latencySummary.latestGatewayMs else { return nil }
        return "\(TelemetryFormatter.latencyMs(ms)) ms"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: CalixTheme.Spacing.xl) {
                    if let err = store.errorMessage {
                        ErrorBanner(
                            message: err,
                            title: "Gateway Notice",
                            onRetry: { Task { await refreshToolsData() } },
                            onDismiss: { store.clearError() }
                        )
                    }

                    statusTilesGrid
                    diagnosticsAndLogsSection
                    hardwareAndPowerUserSection
                    configBackupCard
                    appSecurityAndSessionSection
                    gatewayPowerSection
                }
                .padding(.horizontal, CalixTheme.Spacing.lg)
                .padding(.vertical, CalixTheme.Spacing.md)
            }
            .routerCanvasBackground()
            .navigationTitle("System & Tools")
            .refreshable {
                await refreshToolsData()
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Haptics.light()
                        Task { await refreshToolsData() }
                    } label: {
                        if store.isBusy {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .disabled(store.isBusy)
                    .accessibilityLabel("Refresh system tools")
                }
            }
            .task {
                if store.ledSuppression == nil && store.timezoneConfig == nil {
                    await store.refreshSystemExtras()
                }
            }
            // Reboot Confirmation Step 1
            .confirmationDialog(
                "Reboot Calix Gateway?",
                isPresented: $showRebootStep1Dialog,
                titleVisibility: .visible
            ) {
                Button("Continue to Final Confirmation", role: .destructive) {
                    Haptics.heavy()
                    showRebootStep2Alert = true
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Rebooting \(store.systemIdentity?.model ?? store.host) will disconnect all Wi-Fi and Ethernet devices for approximately 60–90 seconds.")
            }
            // Reboot Confirmation Step 2 (Double Confirmation)
            .alert("Final Confirmation", isPresented: $showRebootStep2Alert) {
                Button("Cancel", role: .cancel) {}
                Button("Reboot Gateway Now", role: .destructive) {
                    Haptics.heavy()
                    Task { await store.rebootRouter() }
                }
            } message: {
                Text("Are you sure you want to send the immediate reboot command to \(store.host)? Active calls and downloads will drop.")
            }
            // Sign Out & Clear Keychain Confirmation
            .confirmationDialog(
                "Sign Out & Erase Saved Password?",
                isPresented: $showClearKeychainConfirm,
                titleVisibility: .visible
            ) {
                Button("Sign Out & Clear Keychain", role: .destructive) {
                    Haptics.warning()
                    store.signOut(clearSaved: true)
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This signs out of the gateway and removes your saved router password from iOS Keychain.")
            }
        }
    }

    // MARK: Top Overview Metric Grid

    private var statusTilesGrid: some View {
        LazyVGrid(
            columns: [
                GridItem(.flexible(), spacing: CalixTheme.Spacing.md),
                GridItem(.flexible(), spacing: CalixTheme.Spacing.md)
            ],
            spacing: CalixTheme.Spacing.md
        ) {
            MetricTile(
                title: "LED Mode",
                value: ledMode.shortTitle,
                subtitle: store.isLEDStealthEnabled ? "Front panel dark" : "Indicators lit",
                systemImage: store.isLEDStealthEnabled ? "moon.stars.fill" : "lightbulb.fill",
                tint: store.isLEDStealthEnabled ? CalixTheme.Colors.bandEthernet : CalixTheme.Colors.healthy
            )

            MetricTile(
                title: "App Lock",
                value: store.biometricLockEnabled ? "On" : "Off",
                subtitle: store.availableBiometry.displayName,
                systemImage: store.availableBiometry.systemImage,
                tint: store.biometricLockEnabled ? CalixTheme.Colors.accent : .secondary
            )

            MetricTile(
                title: "Firmware",
                value: store.systemIdentity?.softwareVersion.isEmpty == false
                    ? (store.systemIdentity?.softwareVersion ?? "—")
                    : (store.softwareImages?.activeImage ?? "—"),
                subtitle: store.systemIdentity?.model ?? "Calix Gateway",
                systemImage: "cpu",
                tint: CalixTheme.Colors.band5GHz
            )

            MetricTile(
                title: "Gateway Clock",
                value: compactClockValue,
                subtitle: store.timezoneConfig?.timezone ?? "Tap Timezone",
                systemImage: "clock.fill",
                tint: CalixTheme.Colors.band24GHz
            )
        }
    }

    private var compactClockValue: String {
        let raw = store.routerDateTime.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return "—" }
        // Extract HH:MM token if present, otherwise return compact prefix
        let tokens = raw.split(whereSeparator: \.isWhitespace).map(String.init)
        if let timeToken = tokens.first(where: { $0.contains(":") }) {
            let parts = timeToken.split(separator: ":")
            if parts.count >= 2 {
                return "\(parts[0]):\(parts[1])"
            }
            return timeToken
        }
        return String(raw.prefix(10))
    }

    // MARK: 1. Diagnostics & Logs Section

    private var diagnosticsAndLogsSection: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.sm) {
            CalixSectionHeader(
                "Diagnostics & Logs",
                systemImage: "stethoscope",
                subtitle: "Router-originated network tests & live logs"
            )

            VStack(spacing: 0) {
                NavigationLink {
                    PingTracerouteView()
                } label: {
                    ToolsNavigationRow(
                        title: "Ping & Traceroute",
                        subtitle: "Run IPv4/IPv6 probes on the gateway + live RTT chart",
                        systemImage: "waveform.path.ecg",
                        tint: CalixTheme.Colors.band5GHz,
                        badge: liveLatencyBadge
                    )
                }
                .buttonStyle(.plain)

                rowDivider

                NavigationLink {
                    LogsHubView()
                } label: {
                    ToolsNavigationRow(
                        title: "Logs Hub",
                        subtitle: "System, Firewall, Web Activity, IGMP & Device Logs",
                        systemImage: "doc.text.magnifyingglass",
                        tint: CalixTheme.Colors.accent,
                        badge: totalLogCount > 0 ? "\(totalLogCount)" : nil
                    )
                }
                .buttonStyle(.plain)
            }
            .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.lg)
        }
    }

    // MARK: 2. Hardware & Power-User Controls

    private var hardwareAndPowerUserSection: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.sm) {
            CalixSectionHeader(
                "Hardware & Power-User Controls",
                systemImage: "wrench.and.screwdriver.fill",
                subtitle: "LED stealth, advanced protocols, clock & support telemetry"
            )

            // Quick inline LED Stealth Mode control card
            VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                HStack {
                    Label("LED Stealth Mode", systemImage: store.isLEDStealthEnabled ? "moon.stars.fill" : "lightbulb.led.fill")
                        .font(CalixTheme.Typography.cardTitle)
                        .foregroundStyle(CalixTheme.Colors.textPrimary)
                    Spacer()
                    NavigationLink {
                        LEDControlView()
                    } label: {
                        HStack(spacing: 3) {
                            Text("Preview & Per-LED")
                                .font(CalixTheme.Typography.caption)
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                        }
                        .foregroundStyle(CalixTheme.Colors.accent)
                    }
                }

                Picker(
                    "LED Stealth Mode",
                    selection: Binding(
                        get: { ledMode },
                        set: { newMode in
                            Haptics.selection()
                            Task {
                                await store.setLEDStealthMode(newMode)
                                if store.errorMessage == nil {
                                    Haptics.success()
                                }
                            }
                        }
                    )
                ) {
                    ForEach(LEDStealthMode.allCases) { mode in
                        Text(mode.shortTitle).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .disabled(store.isBusy)

                Text(ledMode.title)
                    .font(CalixTheme.Typography.caption)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
            }
            .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.lg)

            // Grouped NavigationLinks for Power-User screens
            VStack(spacing: 0) {
                NavigationLink {
                    AdvancedProtocolsView()
                } label: {
                    ToolsNavigationRow(
                        title: "SIP ALG, STP & Multicast",
                        subtitle: protocolSummaryText,
                        systemImage: "point.3.connected.trianglepath.dotted",
                        tint: CalixTheme.Colors.band24GHz
                    )
                }
                .buttonStyle(.plain)

                rowDivider

                NavigationLink {
                    TimezoneView()
                } label: {
                    ToolsNavigationRow(
                        title: "Timezone & Gateway Clock",
                        subtitle: store.routerDateTime.isEmpty
                            ? (store.timezoneConfig?.timezone ?? "Inspect & configure NTP timezone")
                            : store.routerDateTime,
                        systemImage: "clock.badge.checkmark",
                        tint: CalixTheme.Colors.band5GHz
                    )
                }
                .buttonStyle(.plain)

                rowDivider

                NavigationLink {
                    SupportInspectorView()
                } label: {
                    ToolsNavigationRow(
                        title: "TR-069, Community Wi-Fi & Firmware",
                        subtitle: "CWMP ACS, dual-bank images, upgrade history & board JSON",
                        systemImage: "server.rack",
                        tint: CalixTheme.Colors.bandGuest
                    )
                }
                .buttonStyle(.plain)
            }
            .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.lg)
        }
    }

    // MARK: 3. Config Backup Export Card

    private var configBackupCard: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "Configuration Backup",
                systemImage: "externaldrive.badge.icloud",
                subtitle: "Downloads backupsettings.conf to save in iCloud Drive or Files"
            )

            if let backup = store.lastConfigBackup {
                HStack(spacing: CalixTheme.Spacing.sm) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.title3)
                        .foregroundStyle(CalixTheme.Colors.healthy)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(backup.filename)
                            .font(CalixTheme.Typography.monoCaption)
                            .foregroundStyle(CalixTheme.Colors.textPrimary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text(
                            "Ready · \(ByteCountFormatter.string(fromByteCount: Int64(backup.data.count), countStyle: .file))"
                        )
                        .font(CalixTheme.Typography.caption)
                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                    }
                    Spacer()
                }
                .padding(CalixTheme.Spacing.sm)
                .background(
                    CalixTheme.Colors.healthy.opacity(colorScheme == .dark ? 0.14 : 0.09),
                    in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
                )

                HStack(spacing: CalixTheme.Spacing.sm) {
                    ShareLink(
                        item: backup,
                        preview: SharePreview(backup.filename, image: Image(systemName: "doc.zipper"))
                    ) {
                        Label("Save / Share Backup", systemImage: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(CalixTheme.Colors.healthy)

                    Button {
                        triggerBackupDownload()
                    } label: {
                        if isExportingBackup {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .buttonStyle(.bordered)
                    .tint(CalixTheme.Colors.accent)
                    .disabled(isExportingBackup || store.isBusy)
                    .accessibilityLabel("Re-download fresh config backup")
                }
            } else {
                Button {
                    triggerBackupDownload()
                } label: {
                    HStack(spacing: CalixTheme.Spacing.sm) {
                        if isExportingBackup {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.white)
                        } else {
                            Image(systemName: "arrow.down.doc.fill")
                        }
                        Text(isExportingBackup ? "Downloading Config Backup…" : "Export Config Backup (.conf)")
                            .font(.subheadline.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
                }
                .buttonStyle(.borderedProminent)
                .tint(CalixTheme.Colors.accent)
                .disabled(isExportingBackup || store.isBusy)
            }
        }
        .routerCard()
    }

    // MARK: 4. App Security & Session Section

    private var appSecurityAndSessionSection: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.sm) {
            CalixSectionHeader(
                "App Security & Session",
                systemImage: "lock.shield.fill",
                subtitle: "Biometric protection & active gateway credentials"
            )

            VStack(spacing: CalixTheme.Spacing.md) {
                Toggle(isOn: Binding(
                    get: { store.biometricLockEnabled },
                    set: { newValue in
                        handleBiometricToggle(newValue)
                    }
                )) {
                    HStack(spacing: CalixTheme.Spacing.md) {
                        Image(systemName: store.availableBiometry.systemImage)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(CalixTheme.Colors.accent)
                            .frame(width: 34, height: 34)
                            .background(
                                CalixTheme.Colors.accent.opacity(colorScheme == .dark ? 0.20 : 0.12),
                                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                            )

                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(store.availableBiometry.displayName) App Lock")
                                .font(CalixTheme.Typography.cardTitle)
                            Text(
                                store.canUseBiometrics
                                    ? "Require \(store.availableBiometry.displayName) when reopening CalixControl"
                                    : "Biometrics or passcode unavailable on this device"
                            )
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                        }
                    }
                }
                .tint(CalixTheme.Colors.accent)
                .disabled((!store.canUseBiometrics && !store.biometricLockEnabled) || isVerifyingBiometrics)

                Divider().overlay(CalixTheme.Colors.cardBorder.opacity(0.45))

                VStack(spacing: 8) {
                    sessionInfoRow("Gateway Host", value: store.host, mono: true)
                    sessionInfoRow("Account", value: store.username, mono: true)
                    if let identity = store.systemIdentity {
                        sessionInfoRow(
                            "Access Level",
                            value: identity.isSupportSession
                                ? "Support (Full)"
                                : (identity.isReadOnlySession ? "Read-Only" : "Standard")
                        )
                    }
                    sessionInfoRow(
                        "Keychain Credentials",
                        value: store.hasSavedCredentials ? "Saved" : "Not Saved"
                    )
                }

                Divider().overlay(CalixTheme.Colors.cardBorder.opacity(0.45))

                VStack(spacing: CalixTheme.Spacing.sm) {
                    Button {
                        Haptics.light()
                        store.signOut(clearSaved: false)
                    } label: {
                        Label("Sign Out", systemImage: "rectangle.portrait.and.arrow.right")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(.bordered)
                    .tint(CalixTheme.Colors.accent)

                    Button(role: .destructive) {
                        Haptics.warning()
                        showClearKeychainConfirm = true
                    } label: {
                        Label("Sign Out & Clear Keychain Password", systemImage: "key.slash.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(.bordered)
                    .tint(CalixTheme.Colors.critical)
                }
            }
            .routerCard()
        }
    }

    // MARK: 5. Gateway Power Section (Double-Confirmation Reboot)

    private var gatewayPowerSection: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.sm) {
            CalixSectionHeader(
                "Gateway Power",
                systemImage: "power.circle.fill",
                subtitle: "Explicit double confirmation required"
            )

            VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                HStack(alignment: .top, spacing: CalixTheme.Spacing.md) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.title3)
                        .foregroundStyle(CalixTheme.Colors.critical)
                        .padding(.top, 2)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Restart Residential Gateway")
                            .font(CalixTheme.Typography.cardTitle)
                            .foregroundStyle(CalixTheme.Colors.textPrimary)
                        Text("Temporarily disconnects all Wi-Fi, Ethernet, and VoIP clients for 60–90 seconds while the router reboots.")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Button(role: .destructive) {
                    Haptics.warning()
                    showRebootStep1Dialog = true
                } label: {
                    Label("Reboot Gateway", systemImage: "power")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(CalixTheme.Colors.critical)
                .disabled(store.isBusy)
            }
            .routerCard(style: .tinted(CalixTheme.Colors.critical))
        }
    }

    // MARK: Helpers & Actions

    private var rowDivider: some View {
        Divider()
            .overlay(CalixTheme.Colors.cardBorder.opacity(0.45))
            .padding(.leading, 48)
    }

    private func sessionInfoRow(_ title: String, value: String, mono: Bool = false) -> some View {
        HStack {
            Text(title)
                .font(CalixTheme.Typography.cardSubtitle)
                .foregroundStyle(CalixTheme.Colors.textSecondary)
            Spacer()
            Text(value.isEmpty ? "—" : value)
                .font(mono ? CalixTheme.Typography.monoCaption : CalixTheme.Typography.cardTitle)
                .foregroundStyle(CalixTheme.Colors.textPrimary)
                .textSelection(.enabled)
        }
    }

    private func handleBiometricToggle(_ enable: Bool) {
        if !enable {
            Haptics.light()
            store.setBiometricLockEnabled(false)
            store.showToast("\(store.availableBiometry.displayName) App Lock disabled.")
            return
        }

        Haptics.light()
        isVerifyingBiometrics = true
        Task {
            defer { isVerifyingBiometrics = false }
            let verified = await store.unlockWithBiometrics(
                reason: "Verify \(store.availableBiometry.displayName) to enable App Lock"
            )
            if verified {
                store.setBiometricLockEnabled(true)
                Haptics.success()
                store.showToast("\(store.availableBiometry.displayName) App Lock enabled.")
            } else {
                Haptics.error()
            }
        }
    }

    private func triggerBackupDownload() {
        Haptics.medium()
        isExportingBackup = true
        Task {
            defer { isExportingBackup = false }
            let file = await store.exportConfigBackup()
            if file != nil {
                Haptics.success()
            } else {
                Haptics.error()
            }
        }
    }

    private func refreshToolsData() async {
        await store.refreshSystemExtras()
        await store.refreshDashboard()
        await store.refreshWiFiExtras()
    }
}

// MARK: - Private Grouped Navigation Row

private struct ToolsNavigationRow: View {
    @Environment(\.colorScheme) private var colorScheme

    let title: String
    let subtitle: String
    let systemImage: String
    let tint: Color
    var badge: String? = nil

    var body: some View {
        HStack(spacing: CalixTheme.Spacing.md) {
            Image(systemName: systemImage)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 36, height: 36)
                .background(
                    tint.opacity(colorScheme == .dark ? 0.20 : 0.12),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(CalixTheme.Typography.cardTitle)
                    .foregroundStyle(CalixTheme.Colors.textPrimary)
                    .lineLimit(1)

                Text(subtitle)
                    .font(CalixTheme.Typography.caption)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }

            Spacer(minLength: CalixTheme.Spacing.xs)

            if let badge, !badge.isEmpty {
                Text(badge)
                    .font(CalixTheme.Typography.badge)
                    .monospacedDigit()
                    .foregroundStyle(tint)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(tint.opacity(colorScheme == .dark ? 0.20 : 0.12), in: Capsule())
                    .lineLimit(1)
            }

            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(CalixTheme.Colors.textTertiary)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 4)
        .contentShape(Rectangle())
    }
}
