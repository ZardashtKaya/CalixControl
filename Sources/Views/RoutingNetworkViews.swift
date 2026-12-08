import SwiftUI

// MARK: - 1. DHCP & DNS Server Editor

struct DHCPAndDNSView: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var dhcpEnabled = true
    @State private var autoReserve = false
    @State private var startIP = "192.168.1.2"
    @State private var endIP = "192.168.1.254"
    @State private var leaseSeconds = "86400"
    @State private var dnsType = "custom"
    @State private var primaryDNS = "1.1.1.1"
    @State private var secondaryDNS = "1.0.0.1"

    // Advanced Gateway Addressing
    @State private var showAdvancedGateway = false
    @State private var gatewayIP = "192.168.1.1"
    @State private var subnetMask = "255.255.255.0"
    @State private var dnsHostName = ""
    @State private var dnsDomainName = ""
    @State private var confirmGatewayChange = false

    private let presetColumns: [GridItem] = [
        GridItem(.flexible(), spacing: CalixTheme.Spacing.sm),
        GridItem(.flexible(), spacing: CalixTheme.Spacing.sm)
    ]

    private let leaseQuickOptions: [(label: String, seconds: String)] = [
        ("1 hr", "3600"),
        ("12 hrs", "43200"),
        ("24 hrs", "86400"),
        ("7 days", "604800")
    ]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: CalixTheme.Spacing.xl) {
                if let err = store.errorMessage {
                    ErrorBanner(
                        message: err,
                        title: "DHCP / DNS Error",
                        onRetry: { Task { await store.refreshNetwork(); syncFromStore() } },
                        onDismiss: { store.clearError() }
                    )
                }

                dnsSection
                dhcpPoolSection
                advancedGatewaySection
                applyButtonSection
            }
            .padding(.horizontal, CalixTheme.Spacing.lg)
            .padding(.vertical, CalixTheme.Spacing.md)
        }
        .routerCanvasBackground()
        .navigationTitle("DHCP & DNS")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await store.refreshNetwork()
            syncFromStore()
        }
        .onAppear { syncFromStore() }
        .onChange(of: store.dhcpSettings) { _, _ in syncFromStore() }
        .confirmationDialog(
            "Change Gateway LAN Address?",
            isPresented: $confirmGatewayChange,
            titleVisibility: .visible
        ) {
            Button("Apply & Reconnect Later", role: .destructive) {
                Task { await commitDHCPSettings() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Changing the gateway IP or subnet mask will disconnect active sessions until devices renew their lease on the new subnet.")
        }
    }

    private var dnsSection: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "DNS Resolvers",
                systemImage: "globe",
                subtitle: "Choose a fast public resolver or ISP automatic DNS"
            )

            VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                Picker("DNS Mode", selection: $dnsType) {
                    Text("Custom DNS").tag("custom")
                    Text("ISP Default").tag("default")
                }
                .pickerStyle(.segmented)
                .onChange(of: dnsType) { _, _ in Haptics.selection() }

                LazyVGrid(columns: presetColumns, spacing: CalixTheme.Spacing.sm) {
                    ForEach(DNSPreset.presets) { preset in
                        presetTile(preset)
                    }
                    ispDefaultTile
                }

                if dnsType == "custom" {
                    Divider()
                        .overlay(CalixTheme.Colors.cardBorder.opacity(0.6))

                    VStack(alignment: .leading, spacing: CalixTheme.Spacing.sm) {
                        labeledMonoField(
                            title: "Primary DNS",
                            placeholder: "1.1.1.1",
                            text: $primaryDNS,
                            isValid: NetworkInputValidator.isValidIPv4(primaryDNS)
                        )
                        labeledMonoField(
                            title: "Secondary DNS",
                            placeholder: "1.0.0.1",
                            text: $secondaryDNS,
                            isValid: secondaryDNS.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                || NetworkInputValidator.isValidIPv4(secondaryDNS)
                        )
                    }
                }
            }
            .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.lg)
        }
    }

    private func presetTile(_ preset: DNSPreset) -> some View {
        let isSelected = dnsType == "custom" && primaryDNS == preset.primary && secondaryDNS == preset.secondary

        return Button {
            Haptics.selection()
            dnsType = "custom"
            primaryDNS = preset.primary
            secondaryDNS = preset.secondary
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(preset.name)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(CalixTheme.Colors.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(CalixTheme.Colors.healthy)
                    }
                }
                Text(preset.primary)
                    .font(CalixTheme.Typography.monoCaption)
                    .foregroundStyle(isSelected ? CalixTheme.Colors.accent : CalixTheme.Colors.textPrimary)
                Text(preset.subtitle)
                    .font(.caption2)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(
                (isSelected ? CalixTheme.Colors.accent : CalixTheme.Colors.cardSurfaceElevated)
                    .opacity(isSelected ? (colorScheme == .dark ? 0.20 : 0.10) : 1.0),
                in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
                    .strokeBorder(
                        isSelected ? CalixTheme.Colors.accent.opacity(0.75) : CalixTheme.Colors.cardBorder.opacity(0.65),
                        lineWidth: isSelected ? 1.25 : 0.75
                    )
            )
        }
        .buttonStyle(TactileCardButtonStyle())
    }

    private var ispDefaultTile: some View {
        let isSelected = dnsType == "default"

        return Button {
            Haptics.selection()
            dnsType = "default"
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("ISP Default")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(CalixTheme.Colors.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(CalixTheme.Colors.healthy)
                    }
                }
                Text("Auto")
                    .font(CalixTheme.Typography.monoCaption)
                    .foregroundStyle(isSelected ? CalixTheme.Colors.accent : CalixTheme.Colors.textPrimary)
                Text("Gateway Upstream")
                    .font(.caption2)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(
                (isSelected ? CalixTheme.Colors.accent : CalixTheme.Colors.cardSurfaceElevated)
                    .opacity(isSelected ? (colorScheme == .dark ? 0.20 : 0.10) : 1.0),
                in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
                    .strokeBorder(
                        isSelected ? CalixTheme.Colors.accent.opacity(0.75) : CalixTheme.Colors.cardBorder.opacity(0.65),
                        lineWidth: isSelected ? 1.25 : 0.75
                    )
            )
        }
        .buttonStyle(TactileCardButtonStyle())
    }

    private var dhcpPoolSection: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "LAN DHCP Server",
                systemImage: "network",
                subtitle: "IP address pool and lease lifetime for local devices"
            )

            VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                Toggle(isOn: $dhcpEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("DHCP Server Enabled")
                            .font(CalixTheme.Typography.cardTitle)
                        Text("Automatically assign IPv4 addresses on LAN")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                    }
                }
                .tint(CalixTheme.Colors.healthy)
                .onChange(of: dhcpEnabled) { _, _ in Haptics.light() }

                if dhcpEnabled {
                    Divider()
                        .overlay(CalixTheme.Colors.cardBorder.opacity(0.6))

                    HStack(spacing: CalixTheme.Spacing.sm) {
                        labeledMonoField(
                            title: "Pool Start IP",
                            placeholder: "192.168.1.2",
                            text: $startIP,
                            isValid: NetworkInputValidator.isValidIPv4(startIP)
                        )
                        labeledMonoField(
                            title: "Pool End IP",
                            placeholder: "192.168.1.254",
                            text: $endIP,
                            isValid: NetworkInputValidator.isValidIPv4(endIP)
                        )
                    }

                    if let poolCount = estimatedPoolCount {
                        HStack(spacing: 6) {
                            Image(systemName: "info.circle.fill")
                                .font(.caption)
                                .foregroundStyle(CalixTheme.Colors.accent)
                            Text("Pool capacity: \(poolCount) dynamic LAN address\(poolCount == 1 ? "" : "es")")
                                .font(CalixTheme.Typography.caption)
                                .foregroundStyle(CalixTheme.Colors.textSecondary)
                        }
                    }

                    VStack(alignment: .leading, spacing: CalixTheme.Spacing.xs) {
                        HStack {
                            Text("Lease Time (seconds)")
                                .font(CalixTheme.Typography.caption)
                                .foregroundStyle(CalixTheme.Colors.textSecondary)
                            Spacer()
                            Text(NetworkInputValidator.formatLeaseDuration(leaseSeconds))
                                .font(CalixTheme.Typography.badge)
                                .foregroundStyle(CalixTheme.Colors.accent)
                        }

                        TextField("86400", text: $leaseSeconds)
                            .font(CalixTheme.Typography.mono)
                            .keyboardType(.numberPad)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(
                                CalixTheme.Colors.cardSurfaceElevated,
                                in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
                            )

                        HStack(spacing: CalixTheme.Spacing.xs) {
                            ForEach(leaseQuickOptions, id: \.seconds) { opt in
                                let active = leaseSeconds == opt.seconds
                                Button(opt.label) {
                                    Haptics.selection()
                                    leaseSeconds = opt.seconds
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(active ? .white : CalixTheme.Colors.textPrimary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    active ? CalixTheme.Colors.accent : CalixTheme.Colors.cardSurfaceElevated,
                                    in: Capsule()
                                )
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Divider()
                        .overlay(CalixTheme.Colors.cardBorder.opacity(0.6))

                    Toggle(isOn: $autoReserve) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Permanent Auto-Reservation")
                                .font(CalixTheme.Typography.cardTitle)
                            Text("Keep assigned IPs permanently instead of sticky leases")
                                .font(CalixTheme.Typography.caption)
                                .foregroundStyle(CalixTheme.Colors.textSecondary)
                        }
                    }
                    .tint(CalixTheme.Colors.accent)
                }
            }
            .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.lg)
        }
    }

    private var advancedGatewaySection: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            DisclosureGroup(isExpanded: $showAdvancedGateway) {
                VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                    if gatewayAddressChanged {
                        SecurityCalloutCard(
                            title: "Subnet Change Warning",
                            message: "Changing the router IP or subnet mask disconnects active LAN sessions until your device reconnects.",
                            systemImage: "exclamationmark.triangle.fill",
                            tint: CalixTheme.Colors.warning
                        )
                    }

                    HStack(spacing: CalixTheme.Spacing.sm) {
                        labeledMonoField(
                            title: "Gateway LAN IP",
                            placeholder: "192.168.1.1",
                            text: $gatewayIP,
                            isValid: NetworkInputValidator.isValidIPv4(gatewayIP)
                        )
                        labeledMonoField(
                            title: "Subnet Mask",
                            placeholder: "255.255.255.0",
                            text: $subnetMask,
                            isValid: NetworkInputValidator.isValidIPv4(subnetMask)
                        )
                    }

                    HStack(spacing: CalixTheme.Spacing.sm) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("DNS Hostname")
                                .font(CalixTheme.Typography.caption)
                                .foregroundStyle(CalixTheme.Colors.textSecondary)
                            TextField("DeviceDHCP", text: $dnsHostName)
                                .font(CalixTheme.Typography.mono)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(
                                    CalixTheme.Colors.cardSurfaceElevated,
                                    in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
                                )
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Domain Name")
                                .font(CalixTheme.Typography.caption)
                                .foregroundStyle(CalixTheme.Colors.textSecondary)
                            TextField("Home", text: $dnsDomainName)
                                .font(CalixTheme.Typography.mono)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(
                                    CalixTheme.Colors.cardSurfaceElevated,
                                    in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
                                )
                        }
                    }
                }
                .padding(.top, CalixTheme.Spacing.md)
            } label: {
                HStack(spacing: CalixTheme.Spacing.sm) {
                    Image(systemName: "gearshape.2.fill")
                        .foregroundStyle(CalixTheme.Colors.accent)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Advanced Gateway Addressing")
                            .font(CalixTheme.Typography.cardTitle)
                            .foregroundStyle(CalixTheme.Colors.textPrimary)
                        Text("Router IP \(gatewayIP) · Mask \(subnetMask)")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                    }
                }
            }
            .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.lg)
        }
    }

    private var applyButtonSection: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.xs) {
            if let validationError {
                Label(validationError, systemImage: "exclamationmark.circle.fill")
                    .font(CalixTheme.Typography.caption)
                    .foregroundStyle(CalixTheme.Colors.critical)
            }

            Button {
                Haptics.medium()
                if gatewayAddressChanged {
                    confirmGatewayChange = true
                } else {
                    Task { await commitDHCPSettings() }
                }
            } label: {
                HStack {
                    if store.isBusy {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: "checkmark.circle.fill")
                    }
                    Text("Apply DHCP & DNS Settings")
                        .font(.headline)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .tint(CalixTheme.Colors.accent)
            .disabled(store.isBusy || store.dhcpSettings == nil || validationError != nil)
        }
    }

    private func labeledMonoField(
        title: String,
        placeholder: String,
        text: Binding<String>,
        isValid: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text(title)
                    .font(CalixTheme.Typography.caption)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
                if !isValid {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.caption2)
                        .foregroundStyle(CalixTheme.Colors.critical)
                }
            }
            TextField(placeholder, text: text)
                .font(CalixTheme.Typography.mono)
                .keyboardType(.decimalPad)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    CalixTheme.Colors.cardSurfaceElevated,
                    in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
                        .strokeBorder(isValid ? Color.clear : CalixTheme.Colors.critical.opacity(0.75), lineWidth: 1)
                )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var gatewayAddressChanged: Bool {
        guard let current = store.dhcpSettings else { return false }
        return current.ethIpAddress != gatewayIP.trimmingCharacters(in: .whitespacesAndNewlines)
            || current.ethSubnetMask != subnetMask.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var estimatedPoolCount: Int? {
        guard NetworkInputValidator.isValidIPv4(startIP), NetworkInputValidator.isValidIPv4(endIP) else { return nil }
        let sParts = startIP.split(separator: ".").compactMap { Int($0) }
        let eParts = endIP.split(separator: ".").compactMap { Int($0) }
        guard sParts.count == 4, eParts.count == 4,
              sParts[0] == eParts[0], sParts[1] == eParts[1], sParts[2] == eParts[2],
              eParts[3] >= sParts[3] else {
            return nil
        }
        return (eParts[3] - sParts[3]) + 1
    }

    private var validationError: String? {
        if !NetworkInputValidator.isValidIPv4(gatewayIP) { return "Enter a valid Gateway LAN IPv4 address." }
        if !NetworkInputValidator.isValidIPv4(subnetMask) { return "Enter a valid Subnet Mask." }
        if dhcpEnabled {
            if !NetworkInputValidator.isValidIPv4(startIP) || !NetworkInputValidator.isValidIPv4(endIP) {
                return "Enter valid DHCP pool Start and End IPv4 addresses."
            }
            if (Int(leaseSeconds.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0) <= 0 {
                return "Lease time must be greater than 0 seconds."
            }
            if dnsType == "custom" {
                if !NetworkInputValidator.isValidIPv4(primaryDNS) {
                    return "Enter a valid Primary DNS IPv4 address."
                }
                let sec = secondaryDNS.trimmingCharacters(in: .whitespacesAndNewlines)
                if !sec.isEmpty && !NetworkInputValidator.isValidIPv4(sec) {
                    return "Secondary DNS must be a valid IPv4 address or empty."
                }
            }
        }
        return nil
    }

    private func syncFromStore() {
        guard let s = store.dhcpSettings else { return }
        dhcpEnabled = s.isDHCPEnabled
        autoReserve = s.enblDhcpReservation == "1"
        startIP = s.dhcpEthStart
        endIP = s.dhcpEthEnd
        leaseSeconds = s.dhcpLeasedTime
        dnsType = s.dnsType
        primaryDNS = s.dhcpPrimaryDNS
        secondaryDNS = s.dhcpSecondaryDNS
        gatewayIP = s.ethIpAddress
        subnetMask = s.ethSubnetMask
        dnsHostName = s.dnsHostName
        dnsDomainName = s.dnsDomainName
    }

    private func commitDHCPSettings() async {
        guard var settings = store.dhcpSettings else { return }
        settings.enblDhcpSrv = dhcpEnabled ? "1" : "0"
        settings.enblDhcpReservation = autoReserve ? "1" : "0"
        settings.dhcpEthStart = startIP.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.dhcpEthEnd = endIP.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.dhcpLeasedTime = leaseSeconds.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.dnsType = dnsType
        settings.dhcpPrimaryDNS = primaryDNS.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.dhcpSecondaryDNS = secondaryDNS.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.ethIpAddress = gatewayIP.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.ethSubnetMask = subnetMask.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.dnsHostName = dnsHostName.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.dnsDomainName = dnsDomainName.trimmingCharacters(in: .whitespacesAndNewlines)

        await store.saveDHCP(settings)
        if store.errorMessage == nil {
            Haptics.success()
        } else {
            Haptics.error()
        }
    }
}

// MARK: - 2. LAN IPv6 Configuration

struct LANIPv6View: View {
    @Environment(RouterStore.self) private var store

    @State private var selectedLanId: Int = 1
    @State private var statusEnabled = true
    @State private var dhcpv6Mode = "stateless"
    @State private var minIfaceId = "::3"
    @State private var maxIfaceId = "::ffff"
    @State private var nameServerMode = "auto"
    @State private var primaryIPv6DNS = ""
    @State private var secondaryIPv6DNS = ""

    private let ipv6Presets: [(name: String, primary: String, secondary: String)] = [
        ("Cloudflare", "2606:4700:4700::1111", "2606:4700:4700::1001"),
        ("Google", "2001:4860:4860::8888", "2001:4860:4860::8844"),
        ("Quad9", "2620:fe::fe", "2620:fe::9")
    ]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: CalixTheme.Spacing.xl) {
                if let err = store.errorMessage {
                    ErrorBanner(
                        message: err,
                        title: "LAN IPv6 Error",
                        onRetry: { Task { await store.refreshNetwork(); syncFromStore() } },
                        onDismiss: { store.clearError() }
                    )
                }

                bridgeAndStatusCard
                dhcpv6Card
                dnsServerCard

                Button {
                    Haptics.medium()
                    Task { await saveSettings() }
                } label: {
                    HStack {
                        if store.isBusy {
                            ProgressView().tint(.white)
                        } else {
                            Image(systemName: "checkmark.circle.fill")
                        }
                        Text("Apply LAN IPv6 Settings")
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .tint(CalixTheme.Colors.accent)
                .disabled(store.isBusy || !isFormValid)
            }
            .padding(.horizontal, CalixTheme.Spacing.lg)
            .padding(.vertical, CalixTheme.Spacing.md)
        }
        .routerCanvasBackground()
        .navigationTitle("LAN IPv6")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await store.refreshNetwork()
            syncFromStore()
        }
        .onAppear { syncFromStore() }
        .onChange(of: store.lanIPv6) { _, _ in syncFromStore() }
    }

    private var bridgeAndStatusCard: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "LAN IPv6 Interface",
                systemImage: "6.circle.fill",
                subtitle: "Configure IPv6 prefix delegation and DHCPv6 addressing"
            )

            VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                if !store.lanIPv6Options.isEmpty {
                    HStack {
                        Text("LAN Bridge")
                            .font(CalixTheme.Typography.cardTitle)
                        Spacer()
                        Picker("LAN Bridge", selection: $selectedLanId) {
                            ForEach(store.lanIPv6Options) { option in
                                Text(option.label).tag(Int(option.value) ?? 1)
                            }
                        }
                        .pickerStyle(.menu)
                    }
                } else {
                    LabeledContent("LAN Bridge", value: "Primary Bridge (#\(selectedLanId))")
                        .font(CalixTheme.Typography.cardTitle)
                }

                Divider()
                    .overlay(CalixTheme.Colors.cardBorder.opacity(0.6))

                Toggle(isOn: $statusEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("IPv6 LAN Enabled")
                            .font(CalixTheme.Typography.cardTitle)
                        Text(selectedLanId == 1
                            ? "Calix firmware requires Primary Bridge IPv6 to stay enabled."
                            : "Enable IPv6 addressing on this LAN bridge.")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                    }
                }
                .tint(CalixTheme.Colors.healthy)
                .disabled(selectedLanId == 1)
            }
            .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.lg)
        }
    }

    private var dhcpv6Card: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "DHCPv6 Server Mode",
                systemImage: "server.rack",
                subtitle: "Choose SLAAC stateless autoconfig or stateful address pool"
            )

            VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                Picker("DHCPv6 Mode", selection: $dhcpv6Mode) {
                    Text("Stateless").tag("stateless")
                    Text("Stateful").tag("stateful")
                    Text("Disabled").tag("disabled")
                }
                .pickerStyle(.segmented)
                .onChange(of: dhcpv6Mode) { _, _ in Haptics.selection() }

                Text(dhcpv6Description)
                    .font(CalixTheme.Typography.caption)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)

                if dhcpv6Mode == "stateful" {
                    Divider()
                        .overlay(CalixTheme.Colors.cardBorder.opacity(0.6))

                    HStack(spacing: CalixTheme.Spacing.sm) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Min Interface ID")
                                .font(CalixTheme.Typography.caption)
                                .foregroundStyle(CalixTheme.Colors.textSecondary)
                            TextField("::3", text: $minIfaceId)
                                .font(CalixTheme.Typography.mono)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(
                                    CalixTheme.Colors.cardSurfaceElevated,
                                    in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
                                )
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Max Interface ID")
                                .font(CalixTheme.Typography.caption)
                                .foregroundStyle(CalixTheme.Colors.textSecondary)
                            TextField("::ffff", text: $maxIfaceId)
                                .font(CalixTheme.Typography.mono)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(
                                    CalixTheme.Colors.cardSurfaceElevated,
                                    in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
                                )
                        }
                    }

                    Label("Interface IDs ::1 and ::2 are reserved by the gateway.", systemImage: "info.circle")
                        .font(.caption2)
                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                }
            }
            .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.lg)
        }
    }

    private var dnsServerCard: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "IPv6 Name Servers",
                systemImage: "globe",
                subtitle: "Assign ISP automatic or custom IPv6 DNS resolvers"
            )

            VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                Picker("Name Server Mode", selection: $nameServerMode) {
                    Text("Automatic (ISP)").tag("auto")
                    Text("Static IPv6 DNS").tag("static")
                }
                .pickerStyle(.segmented)
                .onChange(of: nameServerMode) { _, _ in Haptics.selection() }

                if nameServerMode == "static" {
                    HStack(spacing: CalixTheme.Spacing.xs) {
                        ForEach(ipv6Presets, id: \.name) { preset in
                            Button(preset.name) {
                                Haptics.selection()
                                primaryIPv6DNS = preset.primary
                                secondaryIPv6DNS = preset.secondary
                            }
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(CalixTheme.Colors.cardSurfaceElevated, in: Capsule())
                            .buttonStyle(.plain)
                        }
                    }

                    VStack(alignment: .leading, spacing: CalixTheme.Spacing.sm) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Primary IPv6 DNS")
                                .font(CalixTheme.Typography.caption)
                                .foregroundStyle(CalixTheme.Colors.textSecondary)
                            TextField("2606:4700:4700::1111", text: $primaryIPv6DNS)
                                .font(CalixTheme.Typography.mono)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(
                                    CalixTheme.Colors.cardSurfaceElevated,
                                    in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
                                )
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Secondary IPv6 DNS (Optional)")
                                .font(CalixTheme.Typography.caption)
                                .foregroundStyle(CalixTheme.Colors.textSecondary)
                            TextField("2606:4700:4700::1001", text: $secondaryIPv6DNS)
                                .font(CalixTheme.Typography.mono)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(
                                    CalixTheme.Colors.cardSurfaceElevated,
                                    in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
                                )
                        }
                    }
                }
            }
            .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.lg)
        }
    }

    private var dhcpv6Description: String {
        switch dhcpv6Mode {
        case "stateful":
            return "Gateway assigns managed IPv6 addresses from the interface ID pool below."
        case "disabled":
            return "DHCPv6 server is off; clients rely solely on Router Advertisements (SLAAC)."
        default:
            return "Clients generate their own SLAAC addresses while receiving DNS info via DHCPv6."
        }
    }

    private var isFormValid: Bool {
        if dhcpv6Mode == "stateful" {
            if minIfaceId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || maxIfaceId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return false
            }
        }
        if nameServerMode == "static" {
            if !NetworkInputValidator.isValidIPv6(primaryIPv6DNS) { return false }
            let sec = secondaryIPv6DNS.trimmingCharacters(in: .whitespacesAndNewlines)
            if !sec.isEmpty && !NetworkInputValidator.isValidIPv6(sec) { return false }
        }
        return true
    }

    private func syncFromStore() {
        guard let setting = store.lanIPv6 else { return }
        selectedLanId = setting.lanId ?? 1
        statusEnabled = setting.status.lowercased() == "enabled"
        dhcpv6Mode = setting.dhcpv6Server ?? "stateless"
        nameServerMode = setting.nameServerMode ?? "auto"
        minIfaceId = (setting.minIfaceId?.isEmpty == false ? setting.minIfaceId : nil) ?? "::3"
        maxIfaceId = (setting.maxIfaceId?.isEmpty == false ? setting.maxIfaceId : nil) ?? "::ffff"
        primaryIPv6DNS = setting.primaryDnsField ?? ""
        secondaryIPv6DNS = setting.secondaryDnsField ?? ""
    }

    private func saveSettings() async {
        let updated = LANIPv6Setting(
            lanId: selectedLanId,
            status: (selectedLanId == 1 || statusEnabled) ? "enabled" : "disabled",
            dhcpv6Server: dhcpv6Mode,
            nameServerMode: nameServerMode,
            minIfaceId: dhcpv6Mode == "stateful" ? minIfaceId.trimmingCharacters(in: .whitespacesAndNewlines) : nil,
            maxIfaceId: dhcpv6Mode == "stateful" ? maxIfaceId.trimmingCharacters(in: .whitespacesAndNewlines) : nil,
            primaryDnsField: nameServerMode == "static" ? primaryIPv6DNS.trimmingCharacters(in: .whitespacesAndNewlines) : nil,
            secondaryDnsField: nameServerMode == "static" ? secondaryIPv6DNS.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        )
        await store.saveLANIPv6(updated)
        if store.errorMessage == nil {
            Haptics.success()
        } else {
            Haptics.error()
        }
    }
}

// MARK: - 3. DNS Host Mapping (Split-Horizon Local DNS)

struct DNSHostMappingView: View {
    @Environment(RouterStore.self) private var store

    @State private var searchText = ""
    @State private var showingAddSheet = false

    private var filteredMappings: [DNSHostMapping] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return store.dnsHostMappings }
        return store.dnsHostMappings.filter {
            $0.dns.localizedCaseInsensitiveContains(q) || $0.ip.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        Group {
            if store.dnsHostMappings.isEmpty {
                ScrollView {
                    VStack(spacing: CalixTheme.Spacing.lg) {
                        if let err = store.errorMessage {
                            ErrorBanner(message: err, onDismiss: { store.clearError() })
                        }
                        EmptyStateCard(
                            title: "No DNS Host Mappings",
                            message: "Map local hostnames like nas.home or server.local directly to LAN IPv4 addresses.",
                            systemImage: "list.bullet.rectangle.portrait",
                            tint: CalixTheme.Colors.accent,
                            actionTitle: "Add Host Mapping",
                            action: { showingAddSheet = true }
                        )
                    }
                    .padding(CalixTheme.Spacing.lg)
                }
                .routerCanvasBackground()
            } else {
                List {
                    if let err = store.errorMessage {
                        Section {
                            ErrorBanner(message: err, onDismiss: { store.clearError() })
                                .listRowInsets(EdgeInsets())
                                .listRowBackground(Color.clear)
                        }
                    }

                    Section {
                        ForEach(filteredMappings) { mapping in
                            mappingRow(mapping)
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) {
                                        Haptics.medium()
                                        Task { await store.removeDNSHostMapping(mapping) }
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                        }
                    } header: {
                        Text("\(filteredMappings.count) Local DNS Record\(filteredMappings.count == 1 ? "" : "s")")
                    } footer: {
                        Text("Swipe left on any record to remove it from the gateway's local DNS table.")
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle("DNS Host Mapping")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, prompt: "Search hostname or IP")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Haptics.light()
                    showingAddSheet = true
                } label: {
                    Image(systemName: "plus")
                        .fontWeight(.semibold)
                }
                .accessibilityLabel("Add DNS Host Mapping")
            }
        }
        .refreshable {
            await store.refreshNetwork()
        }
        .sheet(isPresented: $showingAddSheet) {
            AddDNSHostMappingSheet()
        }
    }

    private func mappingRow(_ mapping: DNSHostMapping) -> some View {
        let matched = NetworkInputValidator.device(for: mapping.ip, in: store.devices)

        return HStack(spacing: CalixTheme.Spacing.md) {
            Image(systemName: matched?.iconType.systemImage ?? "globe")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(CalixTheme.Colors.accent)
                .frame(width: 32, height: 32)
                .background(CalixTheme.Colors.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(mapping.dns)
                    .font(CalixTheme.Typography.cardTitle)
                    .foregroundStyle(CalixTheme.Colors.textPrimary)

                HStack(spacing: 6) {
                    Text(mapping.ip)
                        .font(CalixTheme.Typography.monoCaption)
                        .foregroundStyle(CalixTheme.Colors.accent)

                    if let matched {
                        Text("· \(matched.displayName)")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                            .lineLimit(1)
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
    }
}

private struct AddDNSHostMappingSheet: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var hostName = ""
    @State private var ipAddress = ""

    private var gatewayIP: String {
        store.dhcpSettings?.ethIpAddress ?? "192.168.1.1"
    }

    private var validationError: String? {
        let host = hostName.trimmingCharacters(in: .whitespacesAndNewlines)
        let ip = ipAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        if host.isEmpty { return nil }
        if host.contains(" ") { return "Hostname cannot contain spaces." }
        if !ip.isEmpty && !NetworkInputValidator.isValidIPv4(ip) { return "Enter a valid LAN IPv4 address." }
        if ip == gatewayIP { return "Target IP cannot be the gateway's own IP (\(gatewayIP))." }
        return nil
    }

    private var canSave: Bool {
        let host = hostName.trimmingCharacters(in: .whitespacesAndNewlines)
        let ip = ipAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        return !host.isEmpty && NetworkInputValidator.isValidIPv4(ip) && validationError == nil && !store.isBusy
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Host Record") {
                    TextField("Hostname (e.g. nas.home)", text: $hostName)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(CalixTheme.Typography.mono)

                    HStack {
                        TextField("Target LAN IP (e.g. 192.168.1.50)", text: $ipAddress)
                            .keyboardType(.decimalPad)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(CalixTheme.Typography.mono)

                        DeviceQuickPickMenu(devices: store.devices, selectedIP: ipAddress) { device in
                            ipAddress = device.ipAddress
                            if hostName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                let clean = device.displayName
                                    .lowercased()
                                    .replacingOccurrences(of: " ", with: "-")
                                hostName = "\(clean).home"
                            }
                        }
                    }
                }

                if let validationError {
                    Section {
                        Label(validationError, systemImage: "exclamationmark.triangle.fill")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.critical)
                    }
                }
            }
            .navigationTitle("Add Host Mapping")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Haptics.medium()
                        Task {
                            await store.addDNSHostMapping(hostName: hostName, ip: ipAddress)
                            if store.errorMessage == nil {
                                Haptics.success()
                                dismiss()
                            } else {
                                Haptics.error()
                            }
                        }
                    }
                    .fontWeight(.semibold)
                    .disabled(!canSave)
                }
            }
        }
    }
}

// MARK: - 4. Dynamic DNS (DDNS)

struct DDNSView: View {
    @Environment(RouterStore.self) private var store

    @State private var enabled = false
    @State private var hostname = ""
    @State private var username = ""
    @State private var password = ""
    @State private var wanInterface = ""
    @State private var showPassword = false
    @State private var confirmRemove = false

    private var isCurrentlyEnabledOnRouter: Bool {
        store.dynamicDNS?.enabled ?? false
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: CalixTheme.Spacing.xl) {
                if let err = store.errorMessage {
                    ErrorBanner(message: err, onDismiss: { store.clearError() })
                }

                statusHeroCard
                configurationCard
                actionButtons
            }
            .padding(.horizontal, CalixTheme.Spacing.lg)
            .padding(.vertical, CalixTheme.Spacing.md)
        }
        .routerCanvasBackground()
        .navigationTitle("Dynamic DNS")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await store.refreshNetwork()
            syncFromStore()
        }
        .onAppear { syncFromStore() }
        .onChange(of: store.dynamicDNS) { _, _ in syncFromStore() }
        .confirmationDialog(
            "Remove Dynamic DNS Configuration?",
            isPresented: $confirmRemove,
            titleVisibility: .visible
        ) {
            Button("Remove DDNS", role: .destructive) {
                Task { await disableDDNS() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The gateway will stop updating \(store.dynamicDNS?.hostname ?? "this hostname") with DynDNS.")
        }
    }

    private var statusHeroCard: some View {
        HStack(spacing: CalixTheme.Spacing.md) {
            ZStack {
                Circle()
                    .fill((isCurrentlyEnabledOnRouter ? CalixTheme.Colors.healthy : Color.secondary).opacity(0.15))
                    .frame(width: 48, height: 48)
                Image(systemName: "arrow.triangle.branch")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(isCurrentlyEnabledOnRouter ? CalixTheme.Colors.healthy : .secondary)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    StatusPulseDot(
                        color: isCurrentlyEnabledOnRouter ? CalixTheme.Colors.healthy : .secondary,
                        size: 6,
                        animate: isCurrentlyEnabledOnRouter
                    )
                    Text(isCurrentlyEnabledOnRouter ? "DDNS Active" : "DDNS Disabled")
                        .font(CalixTheme.Typography.sectionTitle)
                }

                Text(isCurrentlyEnabledOnRouter && !(store.dynamicDNS?.hostname.isEmpty ?? true)
                    ? (store.dynamicDNS?.hostname ?? "")
                    : "Configure DynDNS to map your dynamic WAN IP to a fixed domain.")
                    .font(CalixTheme.Typography.caption)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
            }

            Spacer(minLength: 0)
            StatusBadgePill(text: "DynDNS", tint: CalixTheme.Colors.accent)
        }
        .routerCard(
            padding: CalixTheme.Spacing.md,
            cornerRadius: CalixTheme.Radius.lg,
            style: isCurrentlyEnabledOnRouter ? .tinted(CalixTheme.Colors.healthy) : .standard
        )
    }

    private var configurationCard: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "DynDNS Credentials",
                systemImage: "key.fill",
                subtitle: "Calix 844G-1 Dynamic DNS service settings"
            )

            VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                Toggle(isOn: $enabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Enable Dynamic DNS")
                            .font(CalixTheme.Typography.cardTitle)
                        Text("Automatically publish WAN IP changes")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                    }
                }
                .tint(CalixTheme.Colors.healthy)
                .onChange(of: enabled) { _, _ in Haptics.light() }

                if enabled {
                    Divider()
                        .overlay(CalixTheme.Colors.cardBorder.opacity(0.6))

                    inputField(title: "Hostname", placeholder: "myhome.dyndns.org", text: $hostname)
                    inputField(title: "Username", placeholder: "DynDNS account username", text: $username)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Password")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                        HStack {
                            Group {
                                if showPassword {
                                    TextField("Password", text: $password)
                                } else {
                                    SecureField("Password", text: $password)
                                }
                            }
                            .font(CalixTheme.Typography.mono)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()

                            Button {
                                showPassword.toggle()
                                Haptics.light()
                            } label: {
                                Image(systemName: showPassword ? "eye.slash.fill" : "eye.fill")
                                    .foregroundStyle(CalixTheme.Colors.textSecondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(
                            CalixTheme.Colors.cardSurfaceElevated,
                            in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
                        )
                    }

                    inputField(title: "WAN Interface", placeholder: "veip0.1", text: $wanInterface)
                }
            }
            .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.lg)
        }
    }

    private var actionButtons: some View {
        VStack(spacing: CalixTheme.Spacing.sm) {
            Button {
                Haptics.medium()
                Task { await saveDDNS() }
            } label: {
                HStack {
                    if store.isBusy {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: "checkmark.circle.fill")
                    }
                    Text(enabled ? "Save Dynamic DNS" : "Disable Dynamic DNS")
                        .font(.headline)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .tint(enabled ? CalixTheme.Colors.accent : CalixTheme.Colors.warning)
            .disabled(store.isBusy || !canSave)

            if isCurrentlyEnabledOnRouter {
                Button(role: .destructive) {
                    Haptics.warning()
                    confirmRemove = true
                } label: {
                    Label("Remove DDNS Configuration", systemImage: "trash")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.bordered)
                .disabled(store.isBusy)
            }
        }
    }

    private func inputField(title: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(CalixTheme.Typography.caption)
                .foregroundStyle(CalixTheme.Colors.textSecondary)
            TextField(placeholder, text: text)
                .font(CalixTheme.Typography.mono)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    CalixTheme.Colors.cardSurfaceElevated,
                    in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
                )
        }
    }

    private var canSave: Bool {
        if enabled {
            return !hostname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && !password.isEmpty
        }
        let targetHost = (store.dynamicDNS?.hostname ?? hostname).trimmingCharacters(in: .whitespacesAndNewlines)
        return isCurrentlyEnabledOnRouter && !targetHost.isEmpty
    }

    private func syncFromStore() {
        guard let d = store.dynamicDNS else { return }
        enabled = d.enabled
        hostname = d.hostname
        username = d.username
        password = d.password
        wanInterface = d.wanInterface
    }

    private func saveDDNS() async {
        let effectiveHostname = enabled
            ? hostname.trimmingCharacters(in: .whitespacesAndNewlines)
            : (store.dynamicDNS?.hostname ?? hostname).trimmingCharacters(in: .whitespacesAndNewlines)

        let config = DynamicDNSConfig(
            enabled: enabled,
            username: username.trimmingCharacters(in: .whitespacesAndNewlines),
            password: password,
            hostname: effectiveHostname,
            wanInterface: wanInterface.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        await store.saveDynamicDNS(config)
        if store.errorMessage == nil {
            Haptics.success()
        } else {
            Haptics.error()
        }
    }

    private func disableDDNS() async {
        let host = (store.dynamicDNS?.hostname ?? hostname).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty else { return }
        let config = DynamicDNSConfig(
            enabled: false,
            username: "",
            password: "",
            hostname: host,
            wanInterface: wanInterface
        )
        await store.saveDynamicDNS(config)
        if store.errorMessage == nil {
            Haptics.success()
        } else {
            Haptics.error()
        }
    }
}

// MARK: - 5. Static Routes

struct StaticRoutesView: View {
    @Environment(RouterStore.self) private var store

    @State private var showingAddSheet = false

    var body: some View {
        Group {
            if store.staticRoutes.isEmpty {
                ScrollView {
                    VStack(spacing: CalixTheme.Spacing.lg) {
                        if let err = store.errorMessage {
                            ErrorBanner(message: err, onDismiss: { store.clearError() })
                        }
                        EmptyStateCard(
                            title: "No Static Routes",
                            message: "Add custom IPv4 static routes to direct traffic for downstream subnets through another LAN router or VPN gateway.",
                            systemImage: "signpost.right.and.left",
                            tint: CalixTheme.Colors.band24GHz,
                            actionTitle: "Add Static Route",
                            action: { showingAddSheet = true }
                        )
                    }
                    .padding(CalixTheme.Spacing.lg)
                }
                .routerCanvasBackground()
            } else {
                List {
                    if let err = store.errorMessage {
                        Section {
                            ErrorBanner(message: err, onDismiss: { store.clearError() })
                                .listRowInsets(EdgeInsets())
                                .listRowBackground(Color.clear)
                        }
                    }

                    Section {
                        ForEach(store.staticRoutes) { route in
                            staticRouteRow(route)
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) {
                                        Haptics.medium()
                                        Task { await store.removeStaticRoute(route) }
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                        }
                    } header: {
                        Text("\(store.staticRoutes.count) Configured Static Route\(store.staticRoutes.count == 1 ? "" : "s")")
                    } footer: {
                        Text("Swipe left to remove a static route.")
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle("Static Routes")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Haptics.light()
                    showingAddSheet = true
                } label: {
                    Image(systemName: "plus")
                        .fontWeight(.semibold)
                }
                .accessibilityLabel("Add Static Route")
            }
        }
        .refreshable {
            await store.refreshNetwork()
        }
        .sheet(isPresented: $showingAddSheet) {
            AddStaticRouteSheet()
        }
    }

    private func staticRouteRow(_ route: StaticRouteEntry) -> some View {
        let prefix = NetworkInputValidator.cidrPrefix(for: route.destSubnetMask)
        let destLabel = prefix.map { "\(route.destIpAddress)/\($0)" } ?? route.destIpAddress

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(destLabel)
                    .font(CalixTheme.Typography.mono)
                    .foregroundStyle(CalixTheme.Colors.textPrimary)
                Spacer()
                StatusBadgePill(
                    text: route.label ?? "Subscriber",
                    tint: route.isSubscriberRoute ? CalixTheme.Colors.band24GHz : .secondary
                )
            }

            HStack(spacing: CalixTheme.Spacing.md) {
                Label("Via \(route.gatewayIpAddress)", systemImage: "arrow.turn.down.right")
                    .font(CalixTheme.Typography.monoCaption)
                    .foregroundStyle(CalixTheme.Colors.accent)

                Text("Mask \(route.destSubnetMask)")
                    .font(CalixTheme.Typography.monoCaption)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
            }
        }
        .padding(.vertical, 3)
    }
}

private struct AddStaticRouteSheet: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var destination = ""
    @State private var subnetMask = "255.255.255.0"
    @State private var gateway = ""

    private let maskPresets: [(label: String, mask: String)] = [
        ("/24", "255.255.255.0"),
        ("/16", "255.255.0.0"),
        ("/32 Host", "255.255.255.255")
    ]

    private var canSave: Bool {
        NetworkInputValidator.isValidIPv4(destination)
            && NetworkInputValidator.isValidIPv4(subnetMask)
            && NetworkInputValidator.isValidIPv4(gateway)
            && !store.isBusy
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Destination Network") {
                    TextField("Destination IP (e.g. 10.20.0.0)", text: $destination)
                        .keyboardType(.decimalPad)
                        .font(CalixTheme.Typography.mono)

                    TextField("Subnet Mask (e.g. 255.255.255.0)", text: $subnetMask)
                        .keyboardType(.decimalPad)
                        .font(CalixTheme.Typography.mono)

                    HStack(spacing: CalixTheme.Spacing.sm) {
                        ForEach(maskPresets, id: \.mask) { preset in
                            Button(preset.label) {
                                Haptics.selection()
                                subnetMask = preset.mask
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .tint(subnetMask == preset.mask ? CalixTheme.Colors.accent : .secondary)
                        }
                    }
                }

                Section("Next-Hop Gateway") {
                    HStack {
                        TextField("Gateway IP (e.g. 192.168.1.254)", text: $gateway)
                            .keyboardType(.decimalPad)
                            .font(CalixTheme.Typography.mono)

                        DeviceQuickPickMenu(devices: store.devices, selectedIP: gateway) { device in
                            gateway = device.ipAddress
                        }
                    }
                }
            }
            .navigationTitle("Add Static Route")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        Haptics.medium()
                        Task {
                            await store.addStaticRoute(
                                destination: destination,
                                subnetMask: subnetMask,
                                gateway: gateway
                            )
                            if store.errorMessage == nil {
                                Haptics.success()
                                dismiss()
                            } else {
                                Haptics.error()
                            }
                        }
                    }
                    .fontWeight(.semibold)
                    .disabled(!canSave)
                }
            }
        }
    }
}

// MARK: - 6. QoS Engine & Classification Rules

struct QoSSettingsView: View {
    @Environment(RouterStore.self) private var store

    enum DirectionFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case upstream = "Upstream"
        case downstream = "Downstream"
        var id: String { rawValue }
    }

    @State private var directionFilter: DirectionFilter = .all
    @State private var showingAddSheet = false
    @State private var isTogglingEngine = false

    private var filteredRules: [QoSRule] {
        switch directionFilter {
        case .all:
            return store.qosRules
        case .upstream:
            return store.qosRules.filter { $0.direction == .upstream }
        case .downstream:
            return store.qosRules.filter { $0.direction == .downstream }
        }
    }

    var body: some View {
        List {
            if let err = store.errorMessage {
                Section {
                    ErrorBanner(message: err, onDismiss: { store.clearError() })
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
            }

            Section {
                HStack(spacing: CalixTheme.Spacing.md) {
                    Image(systemName: "speedometer")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(store.qosEnabled ? CalixTheme.Colors.healthy : .secondary)
                        .frame(width: 38, height: 38)
                        .background(
                            (store.qosEnabled ? CalixTheme.Colors.healthy : Color.secondary).opacity(0.14),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )

                    VStack(alignment: .leading, spacing: 2) {
                        Text("QoS Traffic Engine")
                            .font(CalixTheme.Typography.cardTitle)
                        Text(store.qosEnabled
                            ? "Prioritizing latency-sensitive traffic queues"
                            : "Enable QoS to enforce DSCP & port priority rules")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                    }

                    Spacer(minLength: 4)

                    if isTogglingEngine {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Toggle(
                            "QoS Enabled",
                            isOn: Binding(
                                get: { store.qosEnabled },
                                set: { newValue in
                                    Haptics.medium()
                                    isTogglingEngine = true
                                    Task {
                                        await store.setQoSEnabled(newValue)
                                        isTogglingEngine = false
                                        if store.errorMessage == nil {
                                            Haptics.success()
                                        } else {
                                            Haptics.error()
                                        }
                                    }
                                }
                            )
                        )
                        .labelsHidden()
                        .tint(CalixTheme.Colors.healthy)
                    }
                }
                .padding(.vertical, 4)

                HStack(spacing: CalixTheme.Spacing.md) {
                    LabeledContent("Upstream Rules", value: "\(store.qosRules.count(where: { $0.direction == .upstream }))")
                        .font(CalixTheme.Typography.caption)
                    Divider()
                    LabeledContent("Downstream Rules", value: "\(store.qosRules.count(where: { $0.direction == .downstream }))")
                        .font(CalixTheme.Typography.caption)
                }
            } header: {
                Text("Master Control")
            }

            Section {
                Picker("Direction", selection: $directionFilter) {
                    ForEach(DirectionFilter.allCases) { option in
                        Text(option.rawValue).tag(option)
                    }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                .onChange(of: directionFilter) { _, _ in Haptics.selection() }

                if filteredRules.isEmpty {
                    EmptyStateCard(
                        title: store.qosRules.isEmpty ? "No QoS Rules" : "No Matching Rules",
                        message: "Create classification rules to prioritize VoIP, gaming, or video conferencing traffic by IP, port range, or DSCP tag.",
                        systemImage: "slider.horizontal.below.rectangle",
                        tint: CalixTheme.Colors.accent,
                        actionTitle: "Add QoS Rule",
                        action: { showingAddSheet = true }
                    )
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                    .listRowBackground(Color.clear)
                } else {
                    ForEach(filteredRules) { rule in
                        qosRuleRow(rule)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    Haptics.medium()
                                    Task { await store.removeQoSRule(rule) }
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                    }
                }
            } header: {
                Text("Classification Rules (\(filteredRules.count))")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("QoS Engine")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Haptics.light()
                    showingAddSheet = true
                } label: {
                    Image(systemName: "plus")
                        .fontWeight(.semibold)
                }
                .accessibilityLabel("Add QoS Rule")
            }
        }
        .refreshable {
            await store.refreshNetwork()
        }
        .sheet(isPresented: $showingAddSheet) {
            AddQoSRuleSheet()
        }
    }

    private func qosRuleRow(_ rule: QoSRule) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: CalixTheme.Spacing.xs) {
                Text(rule.ruleName)
                    .font(CalixTheme.Typography.cardTitle)
                    .foregroundStyle(CalixTheme.Colors.textPrimary)

                Spacer()

                StatusBadgePill(
                    text: rule.priority.title,
                    tint: priorityTint(rule.priority)
                )

                StatusBadgePill(
                    text: rule.direction == .upstream ? "UP" : "DOWN",
                    tint: rule.direction == .upstream ? CalixTheme.Colors.band5GHz : CalixTheme.Colors.bandEthernet
                )
            }

            HStack(spacing: CalixTheme.Spacing.sm) {
                Label("DSCP \(rule.dscpLabel)", systemImage: "tag.fill")
                    .font(CalixTheme.Typography.monoCaption)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)

                if !rule.srcAddr.isEmpty || !rule.srcPortStart.isEmpty {
                    Text("SRC \(formatEndpoint(ip: rule.srcAddr, start: rule.srcPortStart, end: rule.srcPortEnd))")
                        .font(CalixTheme.Typography.monoCaption)
                        .foregroundStyle(CalixTheme.Colors.accent)
                }
            }

            if !rule.dstAddr.isEmpty || !rule.dstPortStart.isEmpty {
                Text("DST \(formatEndpoint(ip: rule.dstAddr, start: rule.dstPortStart, end: rule.dstPortEnd))")
                    .font(CalixTheme.Typography.monoCaption)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
            }
        }
        .padding(.vertical, 3)
    }

    private func priorityTint(_ priority: QoSPriority) -> Color {
        switch priority {
        case .high: return CalixTheme.Colors.healthy
        case .medium: return CalixTheme.Colors.band5GHz
        case .low: return CalixTheme.Colors.warning
        case .bestEffort: return .secondary
        }
    }

    private func formatEndpoint(ip: String, start: String, end: String) -> String {
        let host = ip.isEmpty ? "Any" : ip
        if start.isEmpty && end.isEmpty { return host }
        if end.isEmpty || start == end { return "\(host):\(start)" }
        return "\(host):\(start)–\(end)"
    }
}

private struct AddQoSRuleSheet: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var ruleName = ""
    @State private var direction: QoSDirection = .upstream
    @State private var priority: QoSPriority = .high
    @State private var dscpCheck = "-1"
    @State private var srcAddr = ""
    @State private var srcMask = "255.255.255.0"
    @State private var srcPortStart = ""
    @State private var srcPortEnd = ""
    @State private var dstAddr = ""
    @State private var dstMask = "255.255.255.0"
    @State private var dstPortStart = ""
    @State private var dstPortEnd = ""

    private let dscpOptions: [(key: String, label: String)] = [
        ("-1", "Default (Any DSCP)"),
        ("184", "EF — VoIP / Real-Time (184)"),
        ("160", "CS5 — Interactive Video (160)"),
        ("104", "AF31 — VoIP Signaling (104)"),
        ("88", "AF23 — Video Streaming (88)"),
        ("136", "AF41 — Multimedia (136)"),
        ("32", "CS1 — Background (32)"),
        ("40", "AF11 (40)"),
        ("48", "AF12 (48)"),
        ("56", "AF13 (56)"),
        ("64", "CS2 (64)"),
        ("72", "AF21 (72)"),
        ("80", "AF22 (80)"),
        ("96", "CS3 (96)"),
        ("112", "AF32 (112)"),
        ("120", "AF33 (120)"),
        ("128", "CS4 (128)"),
        ("144", "AF42 (144)"),
        ("152", "AF43 (152)"),
        ("192", "CS6 — Network Control (192)"),
        ("224", "CS7 — Critical Control (224)")
    ]

    private var canSave: Bool {
        let trimmedName = ruleName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, !store.isBusy else { return false }
        let sIP = srcAddr.trimmingCharacters(in: .whitespacesAndNewlines)
        let dIP = dstAddr.trimmingCharacters(in: .whitespacesAndNewlines)
        if !sIP.isEmpty && !NetworkInputValidator.isValidIPv4(sIP) { return false }
        if !dIP.isEmpty && !NetworkInputValidator.isValidIPv4(dIP) { return false }
        return true
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Rule Profile") {
                    TextField("Rule Name (e.g. GamingPriority)", text: $ruleName)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Picker("Direction", selection: $direction) {
                        ForEach(QoSDirection.allCases) { dir in
                            Text(dir.title).tag(dir)
                        }
                    }

                    Picker("Priority Queue", selection: $priority) {
                        ForEach(QoSPriority.allCases) { prio in
                            Text(prio.title).tag(prio)
                        }
                    }

                    Picker("DSCP Match", selection: $dscpCheck) {
                        ForEach(dscpOptions, id: \.key) { item in
                            Text(item.label).tag(item.key)
                        }
                    }
                }

                Section("Source Match (Optional)") {
                    HStack {
                        TextField("Source IP", text: $srcAddr)
                            .keyboardType(.decimalPad)
                            .font(CalixTheme.Typography.mono)
                        DeviceQuickPickMenu(devices: store.devices, selectedIP: srcAddr) { device in
                            srcAddr = device.ipAddress
                        }
                    }

                    TextField("Source Subnet Mask", text: $srcMask)
                        .keyboardType(.decimalPad)
                        .font(CalixTheme.Typography.mono)

                    HStack {
                        TextField("Port Start", text: $srcPortStart)
                            .keyboardType(.numberPad)
                            .font(CalixTheme.Typography.mono)
                        Text("–").foregroundStyle(.secondary)
                        TextField("Port End", text: $srcPortEnd)
                            .keyboardType(.numberPad)
                            .font(CalixTheme.Typography.mono)
                    }
                }

                Section("Destination Match (Optional)") {
                    TextField("Destination IP", text: $dstAddr)
                        .keyboardType(.decimalPad)
                        .font(CalixTheme.Typography.mono)

                    TextField("Destination Subnet Mask", text: $dstMask)
                        .keyboardType(.decimalPad)
                        .font(CalixTheme.Typography.mono)

                    HStack {
                        TextField("Port Start", text: $dstPortStart)
                            .keyboardType(.numberPad)
                            .font(CalixTheme.Typography.mono)
                        Text("–").foregroundStyle(.secondary)
                        TextField("Port End", text: $dstPortEnd)
                            .keyboardType(.numberPad)
                            .font(CalixTheme.Typography.mono)
                    }
                }
            }
            .navigationTitle("Add QoS Rule")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        Haptics.medium()
                        let rule = QoSRule(
                            ruleName: ruleName.trimmingCharacters(in: .whitespacesAndNewlines),
                            direction: direction,
                            dscpCheck: dscpCheck,
                            queueKey: priority.queueKey(for: direction),
                            srcAddr: srcAddr.trimmingCharacters(in: .whitespacesAndNewlines),
                            srcMask: srcMask.trimmingCharacters(in: .whitespacesAndNewlines),
                            srcPortStart: srcPortStart.trimmingCharacters(in: .whitespacesAndNewlines),
                            srcPortEnd: srcPortEnd.trimmingCharacters(in: .whitespacesAndNewlines),
                            dstAddr: dstAddr.trimmingCharacters(in: .whitespacesAndNewlines),
                            dstMask: dstMask.trimmingCharacters(in: .whitespacesAndNewlines),
                            dstPortStart: dstPortStart.trimmingCharacters(in: .whitespacesAndNewlines),
                            dstPortEnd: dstPortEnd.trimmingCharacters(in: .whitespacesAndNewlines)
                        )
                        Task {
                            await store.addQoSRule(rule)
                            if store.errorMessage == nil {
                                Haptics.success()
                                dismiss()
                            } else {
                                Haptics.error()
                            }
                        }
                    }
                    .fontWeight(.semibold)
                    .disabled(!canSave)
                }
            }
        }
    }
}

// MARK: - 7. IPTV DNS Suffixes

struct IPTVDNSView: View {
    @Environment(RouterStore.self) private var store

    @State private var showingAddSheet = false

    var body: some View {
        Group {
            if store.iptvDNSSuffixes.isEmpty {
                ScrollView {
                    VStack(spacing: CalixTheme.Spacing.lg) {
                        if let err = store.errorMessage {
                            ErrorBanner(message: err, onDismiss: { store.clearError() })
                        }
                        EmptyStateCard(
                            title: "No IPTV DNS Suffixes",
                            message: "Domain suffixes added here are forwarded to the dedicated IPTV WAN DNS server instead of the default internet resolver.",
                            systemImage: "tv.and.mediabox",
                            tint: CalixTheme.Colors.bandEthernet,
                            actionTitle: "Add IPTV Suffix",
                            action: { showingAddSheet = true }
                        )
                    }
                    .padding(CalixTheme.Spacing.lg)
                }
                .routerCanvasBackground()
            } else {
                List {
                    if let err = store.errorMessage {
                        Section {
                            ErrorBanner(message: err, onDismiss: { store.clearError() })
                                .listRowInsets(EdgeInsets())
                                .listRowBackground(Color.clear)
                        }
                    }

                    Section {
                        ForEach(store.iptvDNSSuffixes) { suffix in
                            HStack(spacing: CalixTheme.Spacing.md) {
                                Image(systemName: "tv.fill")
                                    .foregroundStyle(CalixTheme.Colors.bandEthernet)
                                Text(suffix.urlname)
                                    .font(CalixTheme.Typography.mono)
                                    .foregroundStyle(CalixTheme.Colors.textPrimary)
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    Haptics.medium()
                                    Task { await store.removeIPTVDNSSuffix(suffix) }
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    } header: {
                        Text("IPTV Domain Suffixes (\(store.iptvDNSSuffixes.count))")
                    } footer: {
                        Text("Swipe left to remove an IPTV DNS suffix.")
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle("IPTV DNS")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Haptics.light()
                    showingAddSheet = true
                } label: {
                    Image(systemName: "plus")
                        .fontWeight(.semibold)
                }
                .accessibilityLabel("Add IPTV DNS Suffix")
            }
        }
        .refreshable {
            await store.refreshNetwork()
        }
        .sheet(isPresented: $showingAddSheet) {
            AddIPTVDNSSuffixSheet()
        }
    }
}

private struct AddIPTVDNSSuffixSheet: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var suffix = ""

    private var canSave: Bool {
        let trimmed = suffix.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && !trimmed.contains(" ") && !store.isBusy
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Domain Suffix (e.g. *.iptv.example.com)", text: $suffix)
                        .font(CalixTheme.Typography.mono)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("IPTV Domain Suffix")
                } footer: {
                    Text("DNS queries matching this suffix will resolve via the gateway's IPTV WAN interface.")
                }
            }
            .navigationTitle("Add IPTV DNS")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        Haptics.medium()
                        Task {
                            await store.addIPTVDNSSuffix(suffix)
                            if store.errorMessage == nil {
                                Haptics.success()
                                dismiss()
                            } else {
                                Haptics.error()
                            }
                        }
                    }
                    .fontWeight(.semibold)
                    .disabled(!canSave)
                }
            }
        }
    }
}

// MARK: - 8. Live NAT Table & Kernel Routing Table Inspector

struct NATAndRoutingTablesView: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    enum TableTab: String, CaseIterable, Identifiable {
        case nat = "NAT Sessions"
        case routing = "Routing Table"
        var id: String { rawValue }
    }

    @State private var activeTab: TableTab = .nat
    @State private var searchText = ""
    @State private var selectedProtocol = "All"
    @State private var selectedInterface = "All"

    private let protocolFilters = ["All", "TCP", "UDP", "ICMP", "Other"]

    private var availableInterfaces: [String] {
        let unique = Set(store.routingTable.map(\.interfaceName).filter { !$0.isEmpty })
        return ["All"] + unique.sorted()
    }

    private var filteredNATEntries: [NATTableEntry] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return store.natTable.filter { entry in
            let matchesProto: Bool
            switch selectedProtocol {
            case "All":
                matchesProto = true
            case "TCP", "UDP", "ICMP":
                matchesProto = entry.protocolName.caseInsensitiveCompare(selectedProtocol) == .orderedSame
            default:
                matchesProto = !["TCP", "UDP", "ICMP"].contains(entry.protocolName.uppercased())
            }
            guard matchesProto else { return false }
            guard !q.isEmpty else { return true }

            let deviceName = NetworkInputValidator.device(for: entry.sourceIP, in: store.devices)?.displayName ?? ""
            return entry.sourceIP.localizedCaseInsensitiveContains(q)
                || entry.destinationIP.localizedCaseInsensitiveContains(q)
                || entry.sourcePort.localizedCaseInsensitiveContains(q)
                || entry.destinationPort.localizedCaseInsensitiveContains(q)
                || entry.protocolName.localizedCaseInsensitiveContains(q)
                || (entry.state?.localizedCaseInsensitiveContains(q) ?? false)
                || deviceName.localizedCaseInsensitiveContains(q)
        }
    }

    private var filteredRoutingEntries: [RoutingTableEntry] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return store.routingTable.filter { route in
            if selectedInterface != "All" && route.interfaceName != selectedInterface {
                return false
            }
            guard !q.isEmpty else { return true }
            return route.destination.localizedCaseInsensitiveContains(q)
                || route.gateway.localizedCaseInsensitiveContains(q)
                || route.netmask.localizedCaseInsensitiveContains(q)
                || route.flags.localizedCaseInsensitiveContains(q)
                || route.interfaceName.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: CalixTheme.Spacing.sm) {
                Picker("Table", selection: $activeTab) {
                    Text("NAT (\(store.natTable.count))").tag(TableTab.nat)
                    Text("Routes (\(store.routingTable.count))").tag(TableTab.routing)
                }
                .pickerStyle(.segmented)
                .onChange(of: activeTab) { _, _ in Haptics.selection() }

                if activeTab == .nat {
                    natFilterStrip
                } else {
                    routingFilterStrip
                }
            }
            .padding(.horizontal, CalixTheme.Spacing.lg)
            .padding(.vertical, CalixTheme.Spacing.sm)

            Group {
                switch activeTab {
                case .nat:
                    natTableContent
                case .routing:
                    routingTableContent
                }
            }
        }
        .routerCanvasBackground()
        .navigationTitle("NAT & Routing Tables")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(
            text: $searchText,
            prompt: activeTab == .nat
                ? "Search IP, port, state, device…"
                : "Search subnet, gateway, interface…"
        )
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Haptics.light()
                    Task { await store.refreshTablesAndLogs() }
                } label: {
                    if store.isBusy {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.subheadline.weight(.semibold))
                    }
                }
                .disabled(store.isBusy)
                .accessibilityLabel("Refresh live tables")
            }
        }
        .task {
            if store.natTable.isEmpty && store.routingTable.isEmpty {
                await store.refreshTablesAndLogs()
            }
        }
    }

    private var natFilterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: CalixTheme.Spacing.xs) {
                ForEach(protocolFilters, id: \.self) { proto in
                    let active = selectedProtocol == proto
                    Button(proto) {
                        Haptics.selection()
                        selectedProtocol = proto
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(active ? .white : CalixTheme.Colors.textPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        active ? CalixTheme.Colors.accent : CalixTheme.Colors.cardSurfaceElevated,
                        in: Capsule()
                    )
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var routingFilterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: CalixTheme.Spacing.xs) {
                ForEach(availableInterfaces, id: \.self) { iface in
                    let active = selectedInterface == iface
                    Button(iface) {
                        Haptics.selection()
                        selectedInterface = iface
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(active ? .white : CalixTheme.Colors.textPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        active ? CalixTheme.Colors.bandGuest : CalixTheme.Colors.cardSurfaceElevated,
                        in: Capsule()
                    )
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var natTableContent: some View {
        ScrollView {
            LazyVStack(spacing: CalixTheme.Spacing.sm) {
                if !store.natTable.isEmpty {
                    HStack(spacing: CalixTheme.Spacing.sm) {
                        tableMiniStat(
                            label: "SHOWING",
                            value: "\(filteredNATEntries.count)",
                            tint: CalixTheme.Colors.accent
                        )
                        tableMiniStat(
                            label: "TCP",
                            value: "\(store.natTable.count(where: { $0.protocolName.uppercased() == "TCP" }))",
                            tint: CalixTheme.Colors.band5GHz
                        )
                        tableMiniStat(
                            label: "UDP",
                            value: "\(store.natTable.count(where: { $0.protocolName.uppercased() == "UDP" }))",
                            tint: CalixTheme.Colors.bandEthernet
                        )
                        tableMiniStat(
                            label: "ESTAB",
                            value: "\(store.natTable.count(where: { $0.state?.uppercased() == "ESTABLISHED" }))",
                            tint: CalixTheme.Colors.healthy
                        )
                    }
                    .padding(.bottom, 4)
                }

                if filteredNATEntries.isEmpty {
                    EmptyStateCard(
                        title: store.natTable.isEmpty ? "No Active NAT Sessions" : "No Matching Sessions",
                        message: store.natTable.isEmpty
                            ? "Tap refresh to query live conntrack NAT sessions from the gateway."
                            : "Try clearing the search query or protocol filter.",
                        systemImage: "tablecells",
                        tint: CalixTheme.Colors.bandGuest,
                        actionTitle: store.natTable.isEmpty ? "Refresh Tables" : nil,
                        action: store.natTable.isEmpty ? { Task { await store.refreshTablesAndLogs() } } : nil
                    )
                } else {
                    ForEach(filteredNATEntries) { entry in
                        natSessionCard(entry)
                    }
                }
            }
            .padding(.horizontal, CalixTheme.Spacing.lg)
            .padding(.vertical, CalixTheme.Spacing.sm)
        }
        .refreshable {
            await store.refreshTablesAndLogs()
        }
    }

    private func natSessionCard(_ entry: NATTableEntry) -> some View {
        let localDevice = NetworkInputValidator.device(for: entry.sourceIP, in: store.devices)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: CalixTheme.Spacing.xs) {
                StatusBadgePill(
                    text: entry.protocolName.uppercased(),
                    tint: entry.protocolName.uppercased() == "TCP"
                        ? CalixTheme.Colors.band5GHz
                        : (entry.protocolName.uppercased() == "UDP" ? CalixTheme.Colors.bandEthernet : .secondary)
                )

                if let state = entry.state, !state.isEmpty {
                    StatusBadgePill(text: state, tint: natStateTint(state))
                }

                Spacer()

                Text("\(entry.timeoutSeconds)s")
                    .font(CalixTheme.Typography.monoCaption)
                    .monospacedDigit()
                    .foregroundStyle(CalixTheme.Colors.textTertiary)
            }

            HStack(spacing: 6) {
                Text("\(entry.sourceIP):\(entry.sourcePort)")
                    .font(CalixTheme.Typography.mono)
                    .foregroundStyle(CalixTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Image(systemName: "arrow.right")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(CalixTheme.Colors.accent)

                Text("\(entry.destinationIP):\(entry.destinationPort)")
                    .font(CalixTheme.Typography.mono)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            if let localDevice {
                HStack(spacing: 4) {
                    Image(systemName: localDevice.iconType.systemImage)
                        .font(.caption2)
                    Text(localDevice.displayName)
                        .font(CalixTheme.Typography.caption)
                }
                .foregroundStyle(CalixTheme.Colors.textSecondary)
            }
        }
        .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.md)
    }

    private var routingTableContent: some View {
        ScrollView {
            LazyVStack(spacing: CalixTheme.Spacing.sm) {
                if filteredRoutingEntries.isEmpty {
                    EmptyStateCard(
                        title: store.routingTable.isEmpty ? "Routing Table Empty" : "No Matching Routes",
                        message: store.routingTable.isEmpty
                            ? "Tap refresh to fetch the live kernel routing table from the gateway."
                            : "No kernel routes matched your filter.",
                        systemImage: "map",
                        tint: CalixTheme.Colors.bandGuest,
                        actionTitle: store.routingTable.isEmpty ? "Refresh Tables" : nil,
                        action: store.routingTable.isEmpty ? { Task { await store.refreshTablesAndLogs() } } : nil
                    )
                } else {
                    ForEach(filteredRoutingEntries) { route in
                        routingEntryCard(route)
                    }
                }
            }
            .padding(.horizontal, CalixTheme.Spacing.lg)
            .padding(.vertical, CalixTheme.Spacing.sm)
        }
        .refreshable {
            await store.refreshTablesAndLogs()
        }
    }

    private func routingEntryCard(_ route: RoutingTableEntry) -> some View {
        let prefix = NetworkInputValidator.cidrPrefix(for: route.netmask)
        let dest = prefix.map { "\(route.destination)/\($0)" } ?? route.destination
        let isDefaultRoute = route.destination == "0.0.0.0" && route.netmask == "0.0.0.0"
        let gatewayLabel = (route.gateway == "0.0.0.0" || route.gateway == "*") ? "Direct" : route.gateway

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: CalixTheme.Spacing.xs) {
                Text(isDefaultRoute ? "0.0.0.0/0 (Default)" : dest)
                    .font(CalixTheme.Typography.mono)
                    .foregroundStyle(isDefaultRoute ? CalixTheme.Colors.accent : CalixTheme.Colors.textPrimary)

                Spacer()

                if !route.interfaceName.isEmpty {
                    StatusBadgePill(text: route.interfaceName, tint: CalixTheme.Colors.bandGuest)
                }
            }

            HStack(spacing: CalixTheme.Spacing.md) {
                Label("GW \(gatewayLabel)", systemImage: "arrow.triangle.turn.up.right.diamond")
                    .font(CalixTheme.Typography.monoCaption)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)

                if !route.flags.isEmpty {
                    Text("Flags \(route.flags)")
                        .font(CalixTheme.Typography.monoCaption)
                        .foregroundStyle(CalixTheme.Colors.textTertiary)
                }

                Spacer()

                Text("Metric \(route.metric)")
                    .font(CalixTheme.Typography.monoCaption)
                    .foregroundStyle(CalixTheme.Colors.textTertiary)
            }
        }
        .routerCard(
            padding: CalixTheme.Spacing.md,
            cornerRadius: CalixTheme.Radius.md,
            style: isDefaultRoute ? .tinted(CalixTheme.Colors.accent) : .standard
        )
    }

    private func tableMiniStat(label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .tracking(0.5)
                .foregroundStyle(CalixTheme.Colors.textTertiary)
            Text(value)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            CalixTheme.Colors.cardSurfaceElevated.opacity(colorScheme == .dark ? 0.72 : 0.92),
            in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
        )
    }

    private func natStateTint(_ state: String) -> Color {
        switch state.uppercased() {
        case "ESTABLISHED": return CalixTheme.Colors.healthy
        case "SYN_SENT", "SYN_RECV": return CalixTheme.Colors.band5GHz
        case "TIME_WAIT", "FIN_WAIT", "CLOSE_WAIT": return CalixTheme.Colors.warning
        case "CLOSE", "LAST_ACK": return CalixTheme.Colors.critical
        default: return .secondary
        }
    }
}
