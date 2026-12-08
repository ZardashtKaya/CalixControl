import SwiftUI

// MARK: - Devices & DHCP Reservations Tab

struct DevicesView: View {
    enum DeviceStatusFilter: String, CaseIterable, Identifiable, Sendable {
        case online = "Online"
        case offline = "Offline"
        case all = "All"

        var id: String { rawValue }
    }

    @Environment(RouterStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var searchText = ""
    @State private var statusFilter: DeviceStatusFilter = .online
    @State private var selectedDevice: RouterDevice?
    @State private var showAddLeaseSheet = false

    init() {}

    // MARK: - Merged Telemetry Lookups

    /// Safely merges associated 2.4 GHz & 5 GHz Wi-Fi clients by lowercased MAC (never traps on dual-band roaming duplicates).
    private var wifiClientByMAC: [String: AssociatedWiFiClient] {
        Dictionary(
            store.associatedWiFi.map { ($0.mac.lowercased(), $0) },
            uniquingKeysWith: { lhs, rhs in
                (lhs.sigStrength ?? -100) >= (rhs.sigStrength ?? -100) ? lhs : rhs
            }
        )
    }

    private var reservationByMAC: [String: StaticLease] {
        Dictionary(
            store.reservations.map { ($0.mac.lowercased(), $0) },
            uniquingKeysWith: { first, _ in first }
        )
    }

    private var deviceByMAC: [String: RouterDevice] {
        Dictionary(
            store.devices.map { ($0.macAddress.lowercased(), $0) },
            uniquingKeysWith: { lhs, rhs in lhs.isOnline ? lhs : rhs }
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

    private func bandKind(for device: RouterDevice, wifi: AssociatedWiFiClient?) -> NetworkBandKind {
        if let wifi {
            if let mapped = ssidBandLookup[wifi.ssid.lowercased()] {
                return mapped
            }
            if wifi.ssid.localizedCaseInsensitiveContains("guest") {
                return .guest
            }
            if wifi.ssid.localizedCaseInsensitiveContains("5g")
                || (wifi.protocol?.localizedCaseInsensitiveContains("ac") ?? false) {
                return .ghz5
            }
            return .ghz24
        }
        if device.isEthernet {
            return .ethernet
        }
        if device.interfaceType.localizedCaseInsensitiveContains("5") {
            return .ghz5
        }
        if device.interfaceType.localizedCaseInsensitiveContains("2.4") {
            return .ghz24
        }
        return .custom(device.interfaceType.isEmpty ? "Wi-Fi" : device.interfaceType)
    }

    private var onlineEthernetCount: Int {
        store.devices.count(where: { $0.isOnline && $0.isEthernet })
    }

    private var onlineWiFiCount: Int {
        store.devices.count(where: { $0.isOnline && !$0.isEthernet })
    }

    private var totalParentalRulesCount: Int {
        store.websiteBlockRules.count
            + store.serviceBlockAssociations.count
            + store.scheduleAccessRules.count
    }

    private var filteredDevices: [RouterDevice] {
        let lookup = wifiClientByMAC
        return store.devices.filter { dev in
            switch statusFilter {
            case .online:
                guard dev.isOnline else { return false }
            case .offline:
                guard !dev.isOnline else { return false }
            case .all:
                break
            }

            guard !searchText.isEmpty else { return true }
            let q = searchText.lowercased()
            let ssid = lookup[dev.macAddress.lowercased()]?.ssid.lowercased() ?? ""
            return dev.displayName.lowercased().contains(q)
                || dev.ipAddress.lowercased().contains(q)
                || dev.macAddress.lowercased().contains(q)
                || dev.interfaceType.lowercased().contains(q)
                || ssid.contains(q)
        }
        .sorted { lhs, rhs in
            if lhs.isOnline != rhs.isOnline { return lhs.isOnline }
            return lhs.ipAddress.localizedStandardCompare(rhs.ipAddress) == .orderedAscending
        }
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            List {
                if let error = store.errorMessage {
                    Section {
                        ErrorBanner(
                            message: error,
                            title: "Devices Error",
                            onRetry: { Task { await store.refreshDevices() } },
                            onDismiss: { store.clearError() }
                        )
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                    }
                }

                // Summary MetricTile Strip
                Section {
                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: CalixTheme.Spacing.sm),
                            GridItem(.flexible(), spacing: CalixTheme.Spacing.sm)
                        ],
                        spacing: CalixTheme.Spacing.sm
                    ) {
                        MetricTile(
                            title: "Online",
                            value: "\(store.onlineDeviceCount)",
                            subtitle: "of \(store.devices.count) known",
                            systemImage: "checkmark.circle.fill",
                            tint: CalixTheme.Colors.healthy
                        )
                        MetricTile(
                            title: "Wi-Fi",
                            value: "\(onlineWiFiCount)",
                            subtitle: "\(store.associatedWiFi.count) RF telemetry",
                            systemImage: "wifi",
                            tint: CalixTheme.Colors.band5GHz
                        )
                        MetricTile(
                            title: "Ethernet",
                            value: "\(onlineEthernetCount)",
                            subtitle: "Wired LAN",
                            systemImage: "cable.connector",
                            tint: CalixTheme.Colors.bandEthernet
                        )
                        MetricTile(
                            title: "Static Leases",
                            value: "\(store.reservations.count)",
                            subtitle: "DHCP reserved",
                            systemImage: "pin.fill",
                            tint: CalixTheme.Colors.band24GHz
                        )
                    }
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)
                }

                // Parental Controls & Access Rules Entry Card
                Section {
                    NavigationLink {
                        ParentalControlView()
                    } label: {
                        HStack(spacing: CalixTheme.Spacing.md) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(CalixTheme.Colors.bandEthernet.opacity(colorScheme == .dark ? 0.22 : 0.13))
                                    .frame(width: 40, height: 40)
                                Image(systemName: "figure.2.and.child.holdinghands")
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundStyle(CalixTheme.Colors.bandEthernet)
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text("Parental Controls & Access Rules")
                                    .font(CalixTheme.Typography.cardTitle)
                                    .foregroundStyle(CalixTheme.Colors.textPrimary)
                                Text(parentalSummarySubtitle)
                                    .font(CalixTheme.Typography.caption)
                                    .foregroundStyle(CalixTheme.Colors.textSecondary)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: CalixTheme.Spacing.xs)

                            if totalParentalRulesCount > 0 {
                                Text("\(totalParentalRulesCount)")
                                    .font(CalixTheme.Typography.badge)
                                    .foregroundStyle(CalixTheme.Colors.bandEthernet)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(
                                        CalixTheme.Colors.bandEthernet.opacity(colorScheme == .dark ? 0.20 : 0.12),
                                        in: Capsule()
                                    )
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                // Filter + Connected Devices List
                Section {
                    Picker("Device Status", selection: $statusFilter) {
                        ForEach(DeviceStatusFilter.allCases) { filter in
                            Text(filter.rawValue).tag(filter)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: statusFilter) { _, _ in
                        Haptics.selection()
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 6, trailing: 0))

                    if filteredDevices.isEmpty {
                        EmptyStateCard(
                            title: searchText.isEmpty ? "No \(statusFilter.rawValue) Devices" : "No Matching Devices",
                            message: searchText.isEmpty
                                ? "Try switching filters or pull down to refresh the device table."
                                : "No devices matched \"\(searchText)\".",
                            systemImage: "desktopcomputer.trianglebadge.exclamationmark"
                        )
                        .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                        .listRowBackground(Color.clear)
                    } else {
                        ForEach(filteredDevices) { device in
                            let wifiInfo = wifiClientByMAC[device.macAddress.lowercased()]
                            let lease = reservationByMAC[device.macAddress.lowercased()]
                            Button {
                                Haptics.light()
                                selectedDevice = device
                            } label: {
                                deviceRow(device: device, wifi: wifiInfo, lease: lease)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } header: {
                    HStack {
                        Text("Network Clients (\(filteredDevices.count))")
                        Spacer()
                        Text("Tap to edit or reserve IP")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .textCase(nil)
                    }
                }

                // Static DHCP Reservations Section
                Section {
                    if store.reservations.isEmpty {
                        VStack(spacing: CalixTheme.Spacing.xs) {
                            Text("No Static DHCP Leases")
                                .font(CalixTheme.Typography.cardTitle)
                                .foregroundStyle(CalixTheme.Colors.textPrimary)
                            Text("Reserve a permanent IP for servers, printers, or game consoles.")
                                .font(CalixTheme.Typography.caption)
                                .foregroundStyle(CalixTheme.Colors.textSecondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, CalixTheme.Spacing.sm)
                    } else {
                        ForEach(store.reservations) { lease in
                            let matched = deviceByMAC[lease.mac.lowercased()]
                            HStack(spacing: CalixTheme.Spacing.md) {
                                Image(systemName: matched?.iconType.systemImage ?? "pin.circle.fill")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(CalixTheme.Colors.band24GHz)
                                    .frame(width: 32, height: 32)
                                    .background(
                                        CalixTheme.Colors.band24GHz.opacity(colorScheme == .dark ? 0.18 : 0.12),
                                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    )

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(matched?.displayName ?? "Static Reservation")
                                        .font(CalixTheme.Typography.cardTitle)
                                        .foregroundStyle(CalixTheme.Colors.textPrimary)
                                    Text(lease.mac.uppercased())
                                        .font(CalixTheme.Typography.monoCaption)
                                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                                }

                                Spacer()

                                Text(lease.ip)
                                    .font(CalixTheme.Typography.mono)
                                    .foregroundStyle(CalixTheme.Colors.accent)
                            }
                            .padding(.vertical, 2)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    Haptics.medium()
                                    Task {
                                        await store.removeDHCPReservation(lease)
                                        if store.errorMessage == nil { Haptics.success() } else { Haptics.error() }
                                    }
                                } label: {
                                    Label("Remove", systemImage: "trash")
                                }
                            }
                        }
                    }

                    Button {
                        Haptics.light()
                        showAddLeaseSheet = true
                    } label: {
                        Label("Add Static DHCP Reservation", systemImage: "plus.circle.fill")
                            .fontWeight(.medium)
                    }
                } header: {
                    HStack {
                        Text("Static DHCP Reservations (\(store.reservations.count))")
                        Spacer()
                        Button {
                            Haptics.light()
                            showAddLeaseSheet = true
                        } label: {
                            Image(systemName: "plus")
                                .font(.caption.weight(.bold))
                        }
                        .accessibilityLabel("Add static DHCP reservation")
                    }
                } footer: {
                    if let start = store.dhcpReservationPool?.dhcpStart,
                       let end = store.dhcpReservationPool?.dhcpEnd,
                       !start.isEmpty, !end.isEmpty {
                        Text("Gateway DHCP Pool: \(start) – \(end). Swipe left on a lease to remove it.")
                    } else {
                        Text("Swipe left on a reservation to remove it.")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .routerCanvasBackground()
            .navigationTitle("Devices")
            .searchable(text: $searchText, prompt: "Search name, IP, MAC, or SSID")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: CalixTheme.Spacing.sm) {
                        Button {
                            Haptics.light()
                            showAddLeaseSheet = true
                        } label: {
                            Image(systemName: "plus")
                        }
                        .accessibilityLabel("Add static IP reservation")

                        Button {
                            Haptics.light()
                            Task { await store.refreshDevices() }
                        } label: {
                            if store.isBusy {
                                ProgressView().controlSize(.small)
                            } else {
                                Image(systemName: "arrow.clockwise")
                            }
                        }
                        .disabled(store.isBusy)
                        .accessibilityLabel("Refresh devices")
                    }
                }
            }
            .refreshable {
                await store.refreshDevices()
            }
            .task {
                if store.devices.isEmpty {
                    await store.refreshDevices()
                }
            }
            .sheet(item: $selectedDevice) { device in
                DeviceDetailSheet(
                    device: device,
                    wifiClient: wifiClientByMAC[device.macAddress.lowercased()],
                    bandKind: bandKind(for: device, wifi: wifiClientByMAC[device.macAddress.lowercased()])
                )
            }
            .sheet(isPresented: $showAddLeaseSheet) {
                AddStaticLeaseSheet()
            }
        }
    }

    private var parentalSummarySubtitle: String {
        let web = store.websiteBlockRules.count
        let svc = store.serviceBlockAssociations.count
        let sched = store.scheduleAccessRules.count
        if web == 0 && svc == 0 && sched == 0 {
            return "Website blocking, service blocks & schedules"
        }
        return "\(web) website · \(svc) service · \(sched) schedule"
    }

    private func deviceRow(
        device: RouterDevice,
        wifi: AssociatedWiFiClient?,
        lease: StaticLease?
    ) -> some View {
        let kind = bandKind(for: device, wifi: wifi)
        let iconTint = device.isOnline ? kind.color : CalixTheme.Colors.textTertiary

        return VStack(alignment: .leading, spacing: CalixTheme.Spacing.sm) {
            HStack(alignment: .center, spacing: CalixTheme.Spacing.md) {
                ZStack(alignment: .bottomTrailing) {
                    Image(systemName: device.iconType.systemImage)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(iconTint)
                        .frame(width: 38, height: 38)
                        .background(
                            iconTint.opacity(colorScheme == .dark ? 0.18 : 0.12),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )

                    Circle()
                        .fill(device.isOnline ? CalixTheme.Colors.healthy : CalixTheme.Colors.textTertiary)
                        .frame(width: 9, height: 9)
                        .overlay(Circle().stroke(CalixTheme.Colors.cardSurface, lineWidth: 1.5))
                        .offset(x: 2, y: 2)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(device.displayName)
                            .font(CalixTheme.Typography.cardTitle)
                            .foregroundStyle(CalixTheme.Colors.textPrimary)
                            .lineLimit(1)

                        if lease != nil {
                            Label("Static", systemImage: "pin.fill")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(CalixTheme.Colors.band24GHz)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    CalixTheme.Colors.band24GHz.opacity(colorScheme == .dark ? 0.20 : 0.12),
                                    in: Capsule()
                                )
                        }
                    }

                    HStack(spacing: 6) {
                        Text(device.ipAddress)
                            .font(CalixTheme.Typography.monoCaption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                        Text("·")
                            .foregroundStyle(CalixTheme.Colors.textTertiary)
                        Text(device.macAddress.uppercased())
                            .font(CalixTheme.Typography.monoCaption)
                            .foregroundStyle(CalixTheme.Colors.textTertiary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(CalixTheme.Colors.textTertiary)
            }

            HStack(spacing: CalixTheme.Spacing.xs) {
                BandPill(kind, compact: true)

                if let wifi {
                    if !wifi.ssid.isEmpty {
                        Text(wifi.ssid)
                            .font(CalixTheme.Typography.badge)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    if let ds = wifi.dsDataRate, let us = wifi.usDataRate, ds > 0 || us > 0 {
                        Text("↓\(ds) ↑\(us)M")
                            .font(CalixTheme.Typography.monoCaption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                    }

                    SignalStrengthBadge(rssi: wifi.sigStrength, style: .compact)
                } else if let source = device.addressSource, !source.isEmpty {
                    Spacer(minLength: 4)
                    Text(source)
                        .font(CalixTheme.Typography.badge)
                        .foregroundStyle(CalixTheme.Colors.textTertiary)
                }
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

// MARK: - Device Detail & Edit Sheet (Rename + Icon + One-Tap Static IP)

private struct DeviceDetailSheet: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    let device: RouterDevice
    let wifiClient: AssociatedWiFiClient?
    let bandKind: NetworkBandKind

    @State private var editedName: String
    @State private var selectedIcon: DeviceIconType
    @State private var reservationIP: String

    init(device: RouterDevice, wifiClient: AssociatedWiFiClient?, bandKind: NetworkBandKind) {
        self.device = device
        self.wifiClient = wifiClient
        self.bandKind = bandKind
        let initialName = device.deviceName.trimmingCharacters(in: .whitespacesAndNewlines)
        _editedName = State(initialValue: String(initialName.prefix(15)))
        let initialIcon = device.iconType == .unhealthy ? .computer : device.iconType
        _selectedIcon = State(initialValue: initialIcon)
        _reservationIP = State(initialValue: device.ipAddress)
    }

    private var existingLease: StaticLease? {
        store.reservations.first { $0.mac.caseInsensitiveCompare(device.macAddress) == .orderedSame }
    }

    private var sanitizedName: String {
        editedName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isNameValid: Bool {
        guard !sanitizedName.isEmpty, sanitizedName.count <= 15 else { return false }
        return sanitizedName.unicodeScalars.allSatisfy { scalar in
            CharacterSet.alphanumerics.contains(scalar) || scalar == "-" || scalar == "_"
        }
    }

    private var isValidIPv4: Bool {
        let parts = reservationIP.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ".")
        guard parts.count == 4 else { return false }
        return parts.allSatisfy { part in
            guard let num = Int(part), num >= 0, num <= 255 else { return false }
            return true
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: CalixTheme.Spacing.lg) {
                    // Hero Summary Header
                    VStack(spacing: CalixTheme.Spacing.md) {
                        HStack(spacing: CalixTheme.Spacing.md) {
                            Image(systemName: selectedIcon.systemImage)
                                .font(.system(size: 24, weight: .semibold))
                                .foregroundStyle(bandKind.color)
                                .frame(width: 54, height: 54)
                                .background(
                                    bandKind.color.opacity(colorScheme == .dark ? 0.22 : 0.13),
                                    in: RoundedRectangle(cornerRadius: 15, style: .continuous)
                                )

                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(device.displayName)
                                        .font(.title3.weight(.bold))
                                        .foregroundStyle(CalixTheme.Colors.textPrimary)
                                        .lineLimit(1)
                                    StatusPulseDot(
                                        color: device.isOnline ? CalixTheme.Colors.healthy : CalixTheme.Colors.textTertiary,
                                        size: 6,
                                        animate: device.isOnline
                                    )
                                }
                                Text("\(device.ipAddress) · \(device.macAddress.uppercased())")
                                    .font(CalixTheme.Typography.monoCaption)
                                    .foregroundStyle(CalixTheme.Colors.textSecondary)
                                    .textSelection(.enabled)
                                HStack(spacing: 6) {
                                    BandPill(bandKind, compact: true)
                                    if let source = device.addressSource, !source.isEmpty {
                                        Text(source)
                                            .font(CalixTheme.Typography.badge)
                                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3)
                                            .background(CalixTheme.Colors.cardSurfaceElevated, in: Capsule())
                                    }
                                }
                            }
                            Spacer(minLength: 0)
                        }

                        if let wifi = wifiClient {
                            Divider().overlay(CalixTheme.Colors.cardBorder.opacity(0.6))

                            HStack {
                                Label(wifi.ssid, systemImage: "wifi")
                                    .font(CalixTheme.Typography.caption)
                                    .foregroundStyle(CalixTheme.Colors.textPrimary)
                                Spacer()
                                SignalStrengthBadge(rssi: wifi.sigStrength, style: .detailed)
                            }

                            LazyVGrid(
                                columns: [
                                    GridItem(.flexible(), spacing: CalixTheme.Spacing.xs),
                                    GridItem(.flexible(), spacing: CalixTheme.Spacing.xs),
                                    GridItem(.flexible(), spacing: CalixTheme.Spacing.xs)
                                ],
                                spacing: CalixTheme.Spacing.xs
                            ) {
                                detailStatChip(label: "PHY MODE", value: wifi.protocol.map { "802.11\($0)" } ?? "—")
                                detailStatChip(label: "DOWN / UP", value: "↓\(wifi.dsDataRate ?? 0) ↑\(wifi.usDataRate ?? 0)M")
                                detailStatChip(label: "RETRIES", value: "\(wifi.txRetries ?? 0)")
                                if let util = wifi.channelUtilizationPercent {
                                    detailStatChip(label: "AIRTIME", value: String(format: "%.1f%%", util))
                                }
                                if let mbps = wifi.throughputMbps {
                                    detailStatChip(label: "THROUGHPUT", value: String(format: "%.1f Mbps", mbps))
                                }
                                detailStatChip(label: "802.11v", value: wifi.supports80211v ? "Yes" : "No")
                            }
                        }
                    }
                    .routerCard(padding: CalixTheme.Spacing.lg, cornerRadius: CalixTheme.Radius.lg, style: .tinted(bandKind.color))

                    // Rename & Icon Picker Card
                    VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                        CalixSectionHeader(
                            "Rename & Device Icon",
                            systemImage: "pencil.and.outline",
                            subtitle: "Saved directly to your gateway device table"
                        )

                        VStack(alignment: .leading, spacing: CalixTheme.Spacing.xs) {
                            TextField("Device Name (A-Z, 0-9, -, _)", text: $editedName)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .padding(.horizontal, CalixTheme.Spacing.md)
                                .padding(.vertical, CalixTheme.Spacing.sm)
                                .background(
                                    CalixTheme.Colors.cardSurfaceElevated,
                                    in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
                                )

                            HStack {
                                Text(isNameValid
                                     ? "Valid Calix device label"
                                     : "1–15 chars; letters, numbers, '-' and '_' only")
                                    .font(CalixTheme.Typography.caption)
                                    .foregroundStyle(isNameValid ? CalixTheme.Colors.textSecondary : CalixTheme.Colors.warning)
                                Spacer()
                                Text("\(sanitizedName.count)/15")
                                    .font(CalixTheme.Typography.monoCaption)
                                    .foregroundStyle(CalixTheme.Colors.textTertiary)
                            }
                        }

                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 72), spacing: CalixTheme.Spacing.sm)],
                            spacing: CalixTheme.Spacing.sm
                        ) {
                            ForEach(DeviceIconType.selectableCases) { icon in
                                let isSelected = icon == selectedIcon
                                Button {
                                    Haptics.selection()
                                    selectedIcon = icon
                                } label: {
                                    VStack(spacing: 5) {
                                        Image(systemName: icon.systemImage)
                                            .font(.system(size: 18, weight: .semibold))
                                            .foregroundStyle(isSelected ? .white : CalixTheme.Colors.textPrimary)
                                            .frame(width: 36, height: 36)
                                            .background(
                                                isSelected ? CalixTheme.Colors.accent : CalixTheme.Colors.cardSurfaceElevated,
                                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            )
                                        Text(icon.label)
                                            .font(.system(size: 10, weight: isSelected ? .bold : .medium))
                                            .foregroundStyle(isSelected ? CalixTheme.Colors.accent : CalixTheme.Colors.textSecondary)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.75)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                    .background(
                                        RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
                                            .strokeBorder(
                                                isSelected ? CalixTheme.Colors.accent : Color.clear,
                                                lineWidth: 1.25
                                            )
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        Button {
                            Haptics.medium()
                            Task {
                                await store.renameDevice(device, newName: sanitizedName, icon: selectedIcon)
                                if store.errorMessage == nil {
                                    Haptics.success()
                                    dismiss()
                                } else {
                                    Haptics.error()
                                }
                            }
                        } label: {
                            Label("Save Name & Icon", systemImage: "checkmark.circle.fill")
                                .fontWeight(.semibold)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(CalixTheme.Colors.accent)
                        .disabled(store.isBusy || !isNameValid)
                    }
                    .routerCard()

                    // One-Tap Static IP Reservation Card
                    VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                        CalixSectionHeader(
                            "Static DHCP Reservation",
                            systemImage: "pin.fill",
                            subtitle: existingLease != nil
                                ? "This device always receives a fixed IP address"
                                : "Lock this MAC address to a permanent LAN IP"
                        )

                        if let lease = existingLease {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("RESERVED IP ADDRESS")
                                        .font(.system(size: 10, weight: .bold, design: .rounded))
                                        .foregroundStyle(CalixTheme.Colors.textTertiary)
                                    Text(lease.ip)
                                        .font(CalixTheme.Typography.metricCompact)
                                        .monospacedDigit()
                                        .foregroundStyle(CalixTheme.Colors.healthy)
                                }
                                Spacer()
                                Label("Active Lease", systemImage: "checkmark.seal.fill")
                                    .font(CalixTheme.Typography.badge)
                                    .foregroundStyle(CalixTheme.Colors.healthy)
                            }
                            .padding(CalixTheme.Spacing.md)
                            .background(
                                CalixTheme.Colors.healthy.opacity(colorScheme == .dark ? 0.16 : 0.10),
                                in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
                            )

                            Button(role: .destructive) {
                                Haptics.medium()
                                Task {
                                    await store.removeDHCPReservation(lease)
                                    if store.errorMessage == nil { Haptics.success() } else { Haptics.error() }
                                }
                            } label: {
                                Label("Remove Static IP Reservation", systemImage: "pin.slash.fill")
                                    .fontWeight(.semibold)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                            }
                            .buttonStyle(.bordered)
                            .tint(CalixTheme.Colors.critical)
                            .disabled(store.isBusy)
                        } else {
                            VStack(alignment: .leading, spacing: CalixTheme.Spacing.xs) {
                                TextField("Static IPv4 Address", text: $reservationIP)
                                    .keyboardType(.decimalPad)
                                    .font(CalixTheme.Typography.mono)
                                    .padding(.horizontal, CalixTheme.Spacing.md)
                                    .padding(.vertical, CalixTheme.Spacing.sm)
                                    .background(
                                        CalixTheme.Colors.cardSurfaceElevated,
                                        in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
                                    )

                                if let start = store.dhcpReservationPool?.dhcpStart,
                                   let end = store.dhcpReservationPool?.dhcpEnd,
                                   !start.isEmpty, !end.isEmpty {
                                    Text("DHCP range: \(start) – \(end)")
                                        .font(CalixTheme.Typography.caption)
                                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                                }
                            }

                            Button {
                                Haptics.medium()
                                let ip = reservationIP.trimmingCharacters(in: .whitespacesAndNewlines)
                                Task {
                                    await store.addDHCPReservation(mac: device.macAddress, ip: ip)
                                    if store.errorMessage == nil { Haptics.success() } else { Haptics.error() }
                                }
                            } label: {
                                Label("Reserve Static IP (\(reservationIP.trimmingCharacters(in: .whitespacesAndNewlines)))", systemImage: "pin.fill")
                                    .fontWeight(.semibold)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(CalixTheme.Colors.band24GHz)
                            .disabled(store.isBusy || !isValidIPv4)
                        }
                    }
                    .routerCard()
                }
                .padding(CalixTheme.Spacing.lg)
            }
            .routerCanvasBackground()
            .navigationTitle("Device Details")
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

    private func detailStatChip(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .tracking(0.5)
                .foregroundStyle(CalixTheme.Colors.textTertiary)
            Text(value)
                .font(.system(.footnote, design: .rounded, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(CalixTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, CalixTheme.Spacing.sm)
        .padding(.vertical, CalixTheme.Spacing.xs)
        .background(
            CalixTheme.Colors.cardSurfaceElevated.opacity(colorScheme == .dark ? 0.72 : 0.9),
            in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
        )
    }
}

// MARK: - Add Static DHCP Lease Sheet

private struct AddStaticLeaseSheet: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var macAddress = ""
    @State private var ipAddress = ""

    private var reservedMACs: Set<String> {
        Set(store.reservations.map { $0.mac.lowercased() })
    }

    private var unreservedDevices: [RouterDevice] {
        store.devices
            .filter { !reservedMACs.contains($0.macAddress.lowercased()) }
            .sorted { lhs, rhs in
                if lhs.isOnline != rhs.isOnline { return lhs.isOnline }
                return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
            }
    }

    private var normalizedMAC: String? {
        let hex = macAddress
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ":", with: "")
            .replacingOccurrences(of: "-", with: "")
            .lowercased()
        guard hex.count == 12, hex.allSatisfy(\.isHexDigit) else { return nil }
        var pairs: [String] = []
        var idx = hex.startIndex
        for _ in 0..<6 {
            let next = hex.index(idx, offsetBy: 2)
            pairs.append(String(hex[idx..<next]))
            idx = next
        }
        return pairs.joined(separator: ":")
    }

    private var isValidIP: Bool {
        let parts = ipAddress.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ".")
        guard parts.count == 4 else { return false }
        return parts.allSatisfy { Int($0).map { (0...255).contains($0) } ?? false }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("MAC Address (aa:bb:cc:dd:ee:ff)", text: $macAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(CalixTheme.Typography.mono)

                    TextField("Static IP (e.g. 192.168.1.100)", text: $ipAddress)
                        .keyboardType(.decimalPad)
                        .font(CalixTheme.Typography.mono)
                } header: {
                    Text("Static Lease Entry")
                } footer: {
                    if let start = store.dhcpReservationPool?.dhcpStart,
                       let end = store.dhcpReservationPool?.dhcpEnd,
                       !start.isEmpty, !end.isEmpty {
                        Text("Pick an IP inside your LAN subnet (DHCP range: \(start) – \(end)).")
                    }
                }

                if !unreservedDevices.isEmpty {
                    Section("Quick-Fill From Connected Devices") {
                        ForEach(unreservedDevices) { dev in
                            Button {
                                Haptics.selection()
                                macAddress = dev.macAddress.lowercased()
                                ipAddress = dev.ipAddress
                            } label: {
                                HStack(spacing: CalixTheme.Spacing.md) {
                                    Image(systemName: dev.iconType.systemImage)
                                        .foregroundStyle(dev.isOnline ? CalixTheme.Colors.accent : .secondary)
                                        .frame(width: 24)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(dev.displayName)
                                            .font(CalixTheme.Typography.cardTitle)
                                            .foregroundStyle(CalixTheme.Colors.textPrimary)
                                        Text("\(dev.ipAddress) · \(dev.macAddress.uppercased())")
                                            .font(CalixTheme.Typography.monoCaption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if macAddress.caseInsensitiveCompare(dev.macAddress) == .orderedSame {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(CalixTheme.Colors.healthy)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .navigationTitle("Add Static Lease")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Reserve") {
                        guard let mac = normalizedMAC else { return }
                        let ip = ipAddress.trimmingCharacters(in: .whitespacesAndNewlines)
                        Haptics.medium()
                        Task {
                            await store.addDHCPReservation(mac: mac, ip: ip)
                            if store.errorMessage == nil {
                                Haptics.success()
                                dismiss()
                            } else {
                                Haptics.error()
                            }
                        }
                    }
                    .fontWeight(.semibold)
                    .disabled(store.isBusy || normalizedMAC == nil || !isValidIP)
                }
            }
        }
    }
}
