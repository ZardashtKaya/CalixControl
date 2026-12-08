import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Network, Routing & Security Hub Tab

struct NetworkSettingsView: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var applyingPresetID: String?

    private let metricColumns: [GridItem] = [
        GridItem(.flexible(), spacing: CalixTheme.Spacing.md),
        GridItem(.flexible(), spacing: CalixTheme.Spacing.md)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: CalixTheme.Spacing.xl) {
                    if let errorMessage = store.errorMessage {
                        ErrorBanner(
                            message: errorMessage,
                            title: "Gateway Sync Error",
                            onRetry: {
                                Task { await refreshAllNetworkDomains() }
                            },
                            onDismiss: {
                                store.clearError()
                            }
                        )
                    }

                    statusMetricsSection
                    dhcpQuickControlSection
                    securitySuiteSection
                    routingAndQoSSuiteSection
                }
                .padding(.horizontal, CalixTheme.Spacing.lg)
                .padding(.vertical, CalixTheme.Spacing.md)
            }
            .routerCanvasBackground()
            .navigationTitle("Network")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Haptics.light()
                        Task { await refreshAllNetworkDomains() }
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
                    .accessibilityLabel("Refresh network and security settings")
                }
            }
            .refreshable {
                await refreshAllNetworkDomains()
            }
            .task {
                if store.dhcpSettings == nil || store.firewallConfig == nil {
                    await refreshAllNetworkDomains()
                }
            }
        }
    }

    // MARK: - Live Status Metric Grid

    private var statusMetricsSection: some View {
        LazyVGrid(columns: metricColumns, spacing: CalixTheme.Spacing.md) {
            MetricTile(
                title: "Active DNS",
                value: activeDNSValue,
                subtitle: activeDNSSubtitle,
                systemImage: "globe",
                tint: CalixTheme.Colors.band5GHz,
                badge: store.dhcpSettings?.isCustomDNS == true ? "CUSTOM" : "ISP"
            )

            MetricTile(
                title: "Firewall",
                value: activeFirewallLevel.rawValue,
                subtitle: isStealthModeActive ? "Stealth Mode On" : "Stealth Off",
                systemImage: "flame.fill",
                tint: firewallTint(for: activeFirewallLevel),
                badge: isStealthModeActive ? "STEALTH" : nil
            )

            MetricTile(
                title: "UPnP & DMZ",
                value: upnpDMZValue,
                subtitle: upnpDMZSubtitle,
                systemImage: store.dmzConfig.isEnabled
                    ? "exclamationmark.shield.fill"
                    : "arrow.left.arrow.right.circle.fill",
                tint: upnpDMZTint,
                badge: upnpDMZBadge
            )

            MetricTile(
                title: "QoS Engine",
                value: store.qosEnabled ? "Active" : "Off",
                unit: store.qosEnabled && !store.qosRules.isEmpty ? "(\(store.qosRules.count))" : nil,
                subtitle: "\(store.qosRules.count) classification rule\(store.qosRules.count == 1 ? "" : "s")",
                systemImage: "speedometer",
                tint: store.qosEnabled ? CalixTheme.Colors.healthy : .secondary,
                badge: store.qosEnabled ? "ON" : "OFF"
            )
        }
    }

    // MARK: - DHCP & Quick DNS Server Card

    private var dhcpQuickControlSection: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "DHCP & DNS Server",
                systemImage: "server.rack",
                subtitle: "One-tap DNS resolver presets and LAN subnet pool"
            )

            VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                HStack(spacing: CalixTheme.Spacing.md) {
                    dhcpStatBadge(
                        label: "LAN POOL",
                        value: dhcpPoolDisplay,
                        tint: store.dhcpSettings?.isDHCPEnabled == false
                            ? CalixTheme.Colors.warning
                            : CalixTheme.Colors.accent
                    )
                    dhcpStatBadge(
                        label: "LEASE",
                        value: NetworkInputValidator.formatLeaseDuration(store.dhcpSettings?.dhcpLeasedTime),
                        tint: CalixTheme.Colors.bandEthernet
                    )
                }

                VStack(alignment: .leading, spacing: CalixTheme.Spacing.xs) {
                    Text("Quick DNS Presets")
                        .font(CalixTheme.Typography.caption)
                        .foregroundStyle(CalixTheme.Colors.textSecondary)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: CalixTheme.Spacing.sm) {
                            ForEach(quickDNSPresets) { preset in
                                dnsPresetChip(preset)
                            }
                            ispDefaultDNSChip
                        }
                        .padding(.vertical, 2)
                    }
                }

                Divider()
                    .overlay(CalixTheme.Colors.cardBorder.opacity(0.6))

                NavigationLink {
                    DHCPAndDNSView()
                } label: {
                    HStack(spacing: CalixTheme.Spacing.md) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(CalixTheme.Colors.accent)
                            .frame(width: 30, height: 30)
                            .background(
                                CalixTheme.Colors.accent.opacity(colorScheme == .dark ? 0.20 : 0.12),
                                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                            )

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Full DHCP & DNS Editor")
                                .font(CalixTheme.Typography.cardTitle)
                                .foregroundStyle(CalixTheme.Colors.textPrimary)
                            Text(dhcpSummarySubtitle)
                                .font(CalixTheme.Typography.caption)
                                .foregroundStyle(CalixTheme.Colors.textSecondary)
                                .lineLimit(1)
                        }

                        Spacer(minLength: CalixTheme.Spacing.xs)

                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(CalixTheme.Colors.textTertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.lg)
        }
    }

    private func dhcpStatBadge(label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .tracking(0.5)
                .foregroundStyle(CalixTheme.Colors.textTertiary)
            Text(value)
                .font(CalixTheme.Typography.mono)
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

    private func dnsPresetChip(_ preset: DNSPreset) -> some View {
        let isSelected = store.dhcpSettings?.isCustomDNS == true
            && store.dhcpSettings?.dhcpPrimaryDNS == preset.primary
        let isLoading = applyingPresetID == preset.id

        return Button {
            Haptics.medium()
            applyingPresetID = preset.id
            Task {
                await store.applyDNSPreset(preset)
                applyingPresetID = nil
                if store.errorMessage == nil {
                    Haptics.success()
                } else {
                    Haptics.error()
                }
            }
        } label: {
            HStack(spacing: 6) {
                if isLoading {
                    ProgressView()
                        .controlSize(.mini)
                } else if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(CalixTheme.Colors.healthy)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(preset.name)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(CalixTheme.Colors.textPrimary)
                    Text(preset.primary)
                        .font(CalixTheme.Typography.monoCaption)
                        .foregroundStyle(isSelected ? CalixTheme.Colors.accent : CalixTheme.Colors.textSecondary)
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(
                (isSelected ? CalixTheme.Colors.accent : CalixTheme.Colors.cardSurfaceElevated)
                    .opacity(isSelected ? (colorScheme == .dark ? 0.22 : 0.12) : 1.0),
                in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
                    .strokeBorder(
                        isSelected
                            ? CalixTheme.Colors.accent.opacity(0.65)
                            : CalixTheme.Colors.cardBorder.opacity(0.75),
                        lineWidth: isSelected ? 1.25 : 0.75
                    )
            )
        }
        .buttonStyle(TactileCardButtonStyle())
        .disabled(store.isBusy || store.dhcpSettings == nil)
    }

    private var ispDefaultDNSChip: some View {
        let isSelected = store.dhcpSettings?.isCustomDNS == false
        let isLoading = applyingPresetID == "isp_default"

        return Button {
            guard var settings = store.dhcpSettings else { return }
            Haptics.medium()
            applyingPresetID = "isp_default"
            settings.dnsType = "default"
            Task {
                await store.saveDHCP(settings)
                applyingPresetID = nil
                if store.errorMessage == nil {
                    Haptics.success()
                } else {
                    Haptics.error()
                }
            }
        } label: {
            HStack(spacing: 6) {
                if isLoading {
                    ProgressView()
                        .controlSize(.mini)
                } else if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(CalixTheme.Colors.healthy)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text("ISP Default")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(CalixTheme.Colors.textPrimary)
                    Text("Automatic")
                        .font(CalixTheme.Typography.monoCaption)
                        .foregroundStyle(isSelected ? CalixTheme.Colors.accent : CalixTheme.Colors.textSecondary)
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(
                (isSelected ? CalixTheme.Colors.accent : CalixTheme.Colors.cardSurfaceElevated)
                    .opacity(isSelected ? (colorScheme == .dark ? 0.22 : 0.12) : 1.0),
                in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
                    .strokeBorder(
                        isSelected
                            ? CalixTheme.Colors.accent.opacity(0.65)
                            : CalixTheme.Colors.cardBorder.opacity(0.75),
                        lineWidth: isSelected ? 1.25 : 0.75
                    )
            )
        }
        .buttonStyle(TactileCardButtonStyle())
        .disabled(store.isBusy || store.dhcpSettings == nil)
    }

    // MARK: - Security & NAT Suite

    private var securitySuiteSection: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "Security & NAT Suite",
                systemImage: "lock.shield.fill",
                subtitle: "Inbound exposure, firewall policies & gateway access"
            )

            VStack(spacing: 0) {
                NavigationLink {
                    PortForwardingView()
                } label: {
                    NetworkNavRow(
                        title: "Port Forwarding",
                        subtitle: "TCP & UDP inbound port rules",
                        systemImage: "arrow.forward.circle.fill",
                        tint: CalixTheme.Colors.band5GHz,
                        badgeText: "\(store.portForwardRules.count)",
                        badgeTint: store.portForwardRules.isEmpty ? .secondary : CalixTheme.Colors.band5GHz
                    )
                }
                .buttonStyle(.plain)

                rowDivider

                NavigationLink {
                    AppForwardingView()
                } label: {
                    NetworkNavRow(
                        title: "Application Forwarding",
                        subtitle: "Preset gaming, server & VPN service profiles",
                        systemImage: "app.connected.to.app.below.fill",
                        tint: CalixTheme.Colors.bandEthernet,
                        badgeText: "\(store.appForwardAssociations.count)",
                        badgeTint: store.appForwardAssociations.isEmpty ? .secondary : CalixTheme.Colors.bandEthernet
                    )
                }
                .buttonStyle(.plain)

                rowDivider

                NavigationLink {
                    FirewallSettingsView()
                } label: {
                    NetworkNavRow(
                        title: "Firewall & Stealth Mode",
                        subtitle: isStealthModeActive
                            ? "Stealth active · 52 service filters"
                            : "Security profile & 52 service rules",
                        systemImage: "flame.fill",
                        tint: firewallTint(for: activeFirewallLevel),
                        badgeText: activeFirewallLevel.rawValue,
                        badgeTint: firewallTint(for: activeFirewallLevel)
                    )
                }
                .buttonStyle(.plain)

                rowDivider

                NavigationLink {
                    DMZHostingView()
                } label: {
                    NetworkNavRow(
                        title: "DMZ Hosting",
                        subtitle: store.dmzConfig.isEnabled
                            ? "Exposed host: \(store.dmzConfig.hostIP)"
                            : "No exposed DMZ host",
                        systemImage: "shield.slash.fill",
                        tint: store.dmzConfig.isEnabled ? CalixTheme.Colors.warning : .secondary,
                        badgeText: store.dmzConfig.isEnabled ? "ACTIVE" : "Off",
                        badgeTint: store.dmzConfig.isEnabled ? CalixTheme.Colors.warning : .secondary
                    )
                }
                .buttonStyle(.plain)

                rowDivider

                NavigationLink {
                    UPnPView()
                } label: {
                    let upnpOn = store.upnpConfig?.enabled ?? store.securityOverview?.isUPnPEnabled ?? false
                    let mapCount = store.upnpConfig?.activeMappings.count
                        ?? store.securityOverview?.activeUPnPMappings.count ?? 0
                    NetworkNavRow(
                        title: "UPnP & Active Mappings",
                        subtitle: upnpOn
                            ? "\(mapCount) active dynamic port mapping\(mapCount == 1 ? "" : "s")"
                            : "Automatic port forwarding disabled",
                        systemImage: "arrow.triangle.2.circlepath.circle.fill",
                        tint: upnpOn ? CalixTheme.Colors.bandGuest : .secondary,
                        badgeText: upnpOn ? "\(mapCount) Maps" : "Off",
                        badgeTint: upnpOn ? CalixTheme.Colors.bandGuest : .secondary
                    )
                }
                .buttonStyle(.plain)

                rowDivider

                NavigationLink {
                    ARPSpoofView()
                } label: {
                    let arpOn = store.arpSpoofConfig?.isEnabled ?? false
                    NetworkNavRow(
                        title: "ARP Spoof Protection",
                        subtitle: "Defends LAN traffic against ARP poisoning",
                        systemImage: "checkmark.shield.fill",
                        tint: arpOn ? CalixTheme.Colors.healthy : CalixTheme.Colors.warning,
                        badgeText: arpOn ? "Protected" : "Off",
                        badgeTint: arpOn ? CalixTheme.Colors.healthy : CalixTheme.Colors.warning
                    )
                }
                .buttonStyle(.plain)

                rowDivider

                NavigationLink {
                    AdminRemoteView()
                } label: {
                    let remoteOn = store.adminRemoteConfig?.remoteGUIEnabled ?? false
                    NetworkNavRow(
                        title: "Admin & Remote GUI",
                        subtitle: remoteOn
                            ? "WAN remote access enabled on port \(store.adminRemoteConfig?.remoteGUIPort ?? "8080")"
                            : "Local LAN administration only",
                        systemImage: "person.badge.key.fill",
                        tint: remoteOn ? CalixTheme.Colors.critical : CalixTheme.Colors.accent,
                        badgeText: remoteOn ? "WAN ON" : "LAN Only",
                        badgeTint: remoteOn ? CalixTheme.Colors.critical : CalixTheme.Colors.healthy
                    )
                }
                .buttonStyle(.plain)
            }
            .routerCard(padding: 0, cornerRadius: CalixTheme.Radius.lg)
        }
    }

    // MARK: - Advanced Routing & QoS Suite

    private var routingAndQoSSuiteSection: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "Advanced Routing & QoS",
                systemImage: "point.3.connected.trianglepath.dotted",
                subtitle: "Traffic prioritization, IPv6, split-horizon DNS & live tables"
            )

            VStack(spacing: 0) {
                NavigationLink {
                    QoSSettingsView()
                } label: {
                    NetworkNavRow(
                        title: "QoS Engine & Rules",
                        subtitle: "Upstream & downstream DSCP priority queues",
                        systemImage: "speedometer",
                        tint: store.qosEnabled ? CalixTheme.Colors.healthy : .secondary,
                        badgeText: store.qosEnabled ? "\(store.qosRules.count) Rules" : "Off",
                        badgeTint: store.qosEnabled ? CalixTheme.Colors.healthy : .secondary
                    )
                }
                .buttonStyle(.plain)

                rowDivider

                NavigationLink {
                    LANIPv6View()
                } label: {
                    let v6Status = store.lanIPv6?.status.capitalized ?? "Unknown"
                    let v6Mode = store.lanIPv6?.dhcpv6Server?.capitalized ?? "Stateless"
                    NetworkNavRow(
                        title: "LAN IPv6",
                        subtitle: "DHCPv6 \(v6Mode) & IPv6 name servers",
                        systemImage: "6.circle.fill",
                        tint: CalixTheme.Colors.band5GHz,
                        badgeText: v6Status,
                        badgeTint: v6Status.lowercased() == "enabled"
                            ? CalixTheme.Colors.healthy
                            : .secondary
                    )
                }
                .buttonStyle(.plain)

                rowDivider

                NavigationLink {
                    DNSHostMappingView()
                } label: {
                    NetworkNavRow(
                        title: "DNS Host Mapping",
                        subtitle: "Local split-horizon hostname records",
                        systemImage: "list.bullet.rectangle.portrait.fill",
                        tint: CalixTheme.Colors.accent,
                        badgeText: "\(store.dnsHostMappings.count)",
                        badgeTint: store.dnsHostMappings.isEmpty ? .secondary : CalixTheme.Colors.accent
                    )
                }
                .buttonStyle(.plain)

                rowDivider

                NavigationLink {
                    DDNSView()
                } label: {
                    let ddnsOn = store.dynamicDNS?.enabled ?? false
                    NetworkNavRow(
                        title: "Dynamic DNS (DDNS)",
                        subtitle: ddnsOn && !(store.dynamicDNS?.hostname.isEmpty ?? true)
                            ? (store.dynamicDNS?.hostname ?? "Active")
                            : "Automatic WAN hostname updates",
                        systemImage: "arrow.triangle.branch",
                        tint: ddnsOn ? CalixTheme.Colors.healthy : .secondary,
                        badgeText: ddnsOn ? "Active" : "Off",
                        badgeTint: ddnsOn ? CalixTheme.Colors.healthy : .secondary
                    )
                }
                .buttonStyle(.plain)

                rowDivider

                NavigationLink {
                    StaticRoutesView()
                } label: {
                    NetworkNavRow(
                        title: "Static Routes",
                        subtitle: "Custom LAN/WAN gateway route entries",
                        systemImage: "signpost.right.and.left.fill",
                        tint: CalixTheme.Colors.band24GHz,
                        badgeText: "\(store.staticRoutes.count)",
                        badgeTint: store.staticRoutes.isEmpty ? .secondary : CalixTheme.Colors.band24GHz
                    )
                }
                .buttonStyle(.plain)

                rowDivider

                NavigationLink {
                    IPTVDNSView()
                } label: {
                    NetworkNavRow(
                        title: "IPTV DNS",
                        subtitle: "Dedicated IPTV domain suffix forwarding",
                        systemImage: "tv.and.mediabox",
                        tint: CalixTheme.Colors.bandEthernet,
                        badgeText: "\(store.iptvDNSSuffixes.count)",
                        badgeTint: store.iptvDNSSuffixes.isEmpty ? .secondary : CalixTheme.Colors.bandEthernet
                    )
                }
                .buttonStyle(.plain)

                rowDivider

                NavigationLink {
                    NATAndRoutingTablesView()
                } label: {
                    NetworkNavRow(
                        title: "Live NAT & Routing Tables",
                        subtitle: "Searchable active sessions & kernel routes",
                        systemImage: "tablecells.fill",
                        tint: CalixTheme.Colors.bandGuest,
                        badgeText: store.natTable.isEmpty && store.routingTable.isEmpty
                            ? "Inspect"
                            : "\(store.natTable.count) NAT",
                        badgeTint: CalixTheme.Colors.bandGuest
                    )
                }
                .buttonStyle(.plain)
            }
            .routerCard(padding: 0, cornerRadius: CalixTheme.Radius.lg)
        }
    }

    private var rowDivider: some View {
        Divider()
            .padding(.leading, 58)
            .overlay(CalixTheme.Colors.cardBorder.opacity(0.45))
    }

    // MARK: - Computed Telemetry Helpers

    private var quickDNSPresets: [DNSPreset] {
        DNSPreset.presets.filter { ["cloudflare", "google", "quad9", "adguard"].contains($0.id) }
    }

    private var activeDNSValue: String {
        guard let dhcp = store.dhcpSettings else { return "—" }
        if !dhcp.isCustomDNS { return "ISP Auto" }
        return dhcp.dhcpPrimaryDNS.isEmpty ? "Custom" : dhcp.dhcpPrimaryDNS
    }

    private var activeDNSSubtitle: String {
        guard let dhcp = store.dhcpSettings else { return "Pull to load" }
        if !dhcp.isCustomDNS { return "Gateway upstream DNS" }
        if let preset = DNSPreset.presets.first(where: { $0.primary == dhcp.dhcpPrimaryDNS }) {
            return "\(preset.name) · \(dhcp.dhcpSecondaryDNS)"
        }
        return dhcp.dhcpSecondaryDNS.isEmpty ? "Custom resolver" : "Alt \(dhcp.dhcpSecondaryDNS)"
    }

    private var activeFirewallLevel: FirewallLevel {
        store.firewallConfig?.level ?? store.securityOverview?.firewallLevel ?? .basic
    }

    private var isStealthModeActive: Bool {
        store.firewallConfig?.stealthMode ?? false
    }

    private var upnpDMZValue: String {
        if store.dmzConfig.isEnabled { return "DMZ On" }
        let upnpOn = store.upnpConfig?.enabled ?? store.securityOverview?.isUPnPEnabled ?? false
        if upnpOn {
            let count = store.upnpConfig?.activeMappings.count
                ?? store.securityOverview?.activeUPnPMappings.count ?? 0
            return "\(count) Map\(count == 1 ? "" : "s")"
        }
        return "Strict"
    }

    private var upnpDMZSubtitle: String {
        if store.dmzConfig.isEnabled {
            return "Host \(store.dmzConfig.hostIP)"
        }
        let upnpOn = store.upnpConfig?.enabled ?? store.securityOverview?.isUPnPEnabled ?? false
        return upnpOn ? "UPnP active · DMZ off" : "UPnP off · DMZ off"
    }

    private var upnpDMZTint: Color {
        if store.dmzConfig.isEnabled { return CalixTheme.Colors.warning }
        let upnpOn = store.upnpConfig?.enabled ?? store.securityOverview?.isUPnPEnabled ?? false
        return upnpOn ? CalixTheme.Colors.bandGuest : CalixTheme.Colors.healthy
    }

    private var upnpDMZBadge: String {
        if store.dmzConfig.isEnabled { return "DMZ" }
        let upnpOn = store.upnpConfig?.enabled ?? store.securityOverview?.isUPnPEnabled ?? false
        return upnpOn ? "UPnP" : "LOCKED"
    }

    private var dhcpPoolDisplay: String {
        guard let s = store.dhcpSettings else { return "—" }
        if !s.isDHCPEnabled { return "DHCP Disabled" }
        let endSuffix = s.dhcpEthEnd.split(separator: ".").last.map(String.init) ?? s.dhcpEthEnd
        return "\(s.dhcpEthStart) – .\(endSuffix)"
    }

    private var dhcpSummarySubtitle: String {
        guard let s = store.dhcpSettings else { return "Configure IPv4 subnet, pool & resolvers" }
        return "Gateway \(s.ethIpAddress) · \(s.isCustomDNS ? "DNS \(s.dhcpPrimaryDNS)" : "ISP Default DNS")"
    }

    private func firewallTint(for level: FirewallLevel) -> Color {
        switch level {
        case .basic: return CalixTheme.Colors.critical
        case .low: return CalixTheme.Colors.warning
        case .medium: return CalixTheme.Colors.healthy
        case .high: return CalixTheme.Colors.accent
        }
    }

    private func refreshAllNetworkDomains() async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await store.refreshNetwork() }
            group.addTask { await store.refreshSecurity() }
            if store.devices.isEmpty {
                group.addTask { await store.refreshDevices() }
            }
        }
    }
}

// MARK: - Shared Internal Network & Security UI Components

struct NetworkNavRow: View {
    @Environment(\.colorScheme) private var colorScheme

    let title: String
    let subtitle: String
    let systemImage: String
    let tint: Color
    var badgeText: String? = nil
    var badgeTint: Color? = nil

    var body: some View {
        HStack(spacing: CalixTheme.Spacing.md) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 34, height: 34)
                .background(
                    tint.opacity(colorScheme == .dark ? 0.20 : 0.12),
                    in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(CalixTheme.Typography.cardTitle)
                    .foregroundStyle(CalixTheme.Colors.textPrimary)
                    .lineLimit(1)
                Text(subtitle)
                    .font(CalixTheme.Typography.caption)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: CalixTheme.Spacing.xs)

            if let badgeText, !badgeText.isEmpty {
                StatusBadgePill(text: badgeText, tint: badgeTint ?? tint)
            }

            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(CalixTheme.Colors.textTertiary)
        }
        .padding(.horizontal, CalixTheme.Spacing.md)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}

struct StatusBadgePill: View {
    @Environment(\.colorScheme) private var colorScheme

    let text: String
    var tint: Color = CalixTheme.Colors.accent
    var systemImage: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 9, weight: .bold))
            }
            Text(text)
                .font(CalixTheme.Typography.badge)
                .lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            tint.opacity(colorScheme == .dark ? 0.20 : 0.12),
            in: Capsule()
        )
        .overlay(
            Capsule()
                .strokeBorder(tint.opacity(colorScheme == .dark ? 0.34 : 0.22), lineWidth: 0.75)
        )
    }
}

struct SecurityCalloutCard: View {
    let title: String
    let message: String
    let systemImage: String
    let tint: Color

    var body: some View {
        HStack(alignment: .top, spacing: CalixTheme.Spacing.md) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(tint)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(CalixTheme.Typography.cardTitle)
                    .foregroundStyle(CalixTheme.Colors.textPrimary)
                Text(message)
                    .font(CalixTheme.Typography.cardSubtitle)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .routerCard(
            padding: CalixTheme.Spacing.md,
            cornerRadius: CalixTheme.Radius.md,
            style: .tinted(tint)
        )
    }
}

/// Reusable connected-device IP quick-picker menu for sheets & editors.
struct DeviceQuickPickMenu: View {
    let devices: [RouterDevice]
    let selectedIP: String
    let onSelect: (RouterDevice) -> Void

    private var sortedDevices: [RouterDevice] {
        devices.sorted { lhs, rhs in
            if lhs.isOnline != rhs.isOnline { return lhs.isOnline }
            return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
        }
    }

    var body: some View {
        Menu {
            if sortedDevices.isEmpty {
                Text("No connected devices discovered")
            } else {
                ForEach(sortedDevices) { device in
                    Button {
                        Haptics.selection()
                        onSelect(device)
                    } label: {
                        Label {
                            Text("\(device.displayName) (\(device.ipAddress))\(device.isOnline ? "" : " · Offline")")
                        } icon: {
                            Image(systemName: device.iconType.systemImage)
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "desktopcomputer")
                    .font(.caption.weight(.semibold))
                Text(matchedDeviceName ?? "Pick Device")
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .bold))
            }
            .foregroundStyle(CalixTheme.Colors.accent)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                CalixTheme.Colors.accent.opacity(0.14),
                in: Capsule()
            )
        }
    }

    private var matchedDeviceName: String? {
        devices.first(where: { $0.ipAddress == selectedIP })?.displayName
    }
}

// MARK: - Shared Validation & Formatting Helpers

enum NetworkInputValidator {
    /// Strict IPv4 octet check (`0...255` x 4).
    static func isValidIPv4(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return false }
        for part in parts {
            guard !part.isEmpty, part.allSatisfy(\.isNumber), let value = Int(part), (0...255).contains(value) else {
                return false
            }
        }
        return true
    }

    /// Lightweight IPv6 address syntax check (allows compressed `::` notation).
    static func isValidIPv6(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.contains(":") else { return false }
        let allowed = CharacterSet(charactersIn: "0123456789abcdefABCDEF:")
        return trimmed.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    /// Converts an IPv4 subnet mask like `"255.255.255.0"` into CIDR prefix length (`24`).
    static func cidrPrefix(for mask: String) -> Int? {
        guard isValidIPv4(mask) else { return nil }
        let octets = mask.split(separator: ".").compactMap { UInt8($0) }
        guard octets.count == 4 else { return nil }
        return octets.reduce(0) { $0 + $1.nonzeroBitCount }
    }

    /// Parses valid port `1...65535`.
    static func parsePort(_ raw: String) -> Int? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Int(trimmed), (1...65535).contains(value) else { return nil }
        return value
    }

    /// Checks whether a port range overlaps any Calix 844G-1 reserved TCP ports.
    static func overlappingReservedTCPPorts(start: Int, end: Int) -> [Int] {
        guard start <= end else { return [] }
        return PortForwardRule.reservedTCPPorts
            .filter { $0 >= start && $0 <= end }
            .sorted()
    }

    /// Calix 844G-1 restricted DMZ target addresses.
    static let restrictedDMZAddresses: Set<String> = [
        "192.168.0.0", "192.168.1.0", "192.168.1.255", "192.168.1.1",
        "255.255.255.255", "255.255.255.0", "255.255.0.0", "255.0.0.0", "0.0.0.0"
    ]

    /// Formats DHCP lease seconds (`86400` -> `"24h"`, `"604800"` -> `"7d"`).
    static func formatLeaseDuration(_ rawSeconds: String?) -> String {
        guard let rawSeconds, let seconds = Int(rawSeconds.trimmingCharacters(in: .whitespacesAndNewlines)), seconds > 0 else {
            return "—"
        }
        if seconds % 86400 == 0 {
            let days = seconds / 86400
            return days == 1 ? "1 day" : "\(days) days"
        }
        if seconds % 3600 == 0 {
            let hours = seconds / 3600
            return hours == 1 ? "1 hour" : "\(hours) hrs"
        }
        if seconds % 60 == 0 {
            return "\(seconds / 60) min"
        }
        return "\(seconds)s"
    }

    /// Resolves a LAN IPv4 address to a known `RouterDevice` if present.
    static func device(for ip: String, in devices: [RouterDevice]) -> RouterDevice? {
        devices.first { $0.ipAddress == ip }
    }

    /// Copies text to the system pasteboard cleanly on iOS/iPadOS.
    @MainActor
    static func copyToPasteboard(_ text: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = text
        #endif
    }
}
