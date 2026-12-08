import SwiftUI

// MARK: - 1. Port Forwarding

struct PortForwardingView: View {
    @Environment(RouterStore.self) private var store

    @State private var searchText = ""
    @State private var showingAddSheet = false

    private var filteredRules: [PortForwardRule] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return store.portForwardRules }
        return store.portForwardRules.filter { rule in
            let devName = NetworkInputValidator.device(for: rule.localIpAddress, in: store.devices)?.displayName ?? ""
            return rule.localIpAddress.localizedCaseInsensitiveContains(q)
                || rule.protocolName.localizedCaseInsensitiveContains(q)
                || rule.localPortDisplay.localizedCaseInsensitiveContains(q)
                || rule.remotePortDisplay.localizedCaseInsensitiveContains(q)
                || rule.remoteScopeDisplay.localizedCaseInsensitiveContains(q)
                || devName.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        Group {
            if store.portForwardRules.isEmpty {
                ScrollView {
                    VStack(spacing: CalixTheme.Spacing.lg) {
                        if let err = store.errorMessage {
                            ErrorBanner(message: err, onDismiss: { store.clearError() })
                        }
                        if store.dmzConfig.isEnabled {
                            dmzActiveCallout
                        }
                        EmptyStateCard(
                            title: "No Port Forwarding Rules",
                            message: "Forward specific inbound TCP or UDP ports to a server, NAS, VPN, or game console on your LAN.",
                            systemImage: "arrow.forward.circle",
                            tint: CalixTheme.Colors.band5GHz,
                            actionTitle: "Add Port Rule",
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

                    if store.dmzConfig.isEnabled {
                        Section {
                            dmzActiveCallout
                                .listRowInsets(EdgeInsets())
                                .listRowBackground(Color.clear)
                        }
                    }

                    Section {
                        ForEach(filteredRules) { rule in
                            portRuleRow(rule)
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) {
                                        Haptics.medium()
                                        Task { await store.removePortForwardRule(rule) }
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                        }
                    } header: {
                        Text("\(filteredRules.count) Active Port Rule\(filteredRules.count == 1 ? "" : "s")")
                    } footer: {
                        Text("Swipe left on any rule to delete it immediately from the gateway.")
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle("Port Forwarding")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, prompt: "Search IP, port, protocol, device")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Haptics.light()
                    showingAddSheet = true
                } label: {
                    Image(systemName: "plus")
                        .fontWeight(.semibold)
                }
                .accessibilityLabel("Add Port Forward Rule")
            }
        }
        .refreshable {
            await store.refreshSecurity()
        }
        .sheet(isPresented: $showingAddSheet) {
            AddPortForwardSheet()
        }
    }

    private var dmzActiveCallout: some View {
        SecurityCalloutCard(
            title: "DMZ Hosting Active (\(store.dmzConfig.hostIP))",
            message: "Explicit port forwarding rules take precedence, while all other unsolicited inbound traffic routes to the DMZ host.",
            systemImage: "exclamationmark.shield.fill",
            tint: CalixTheme.Colors.warning
        )
    }

    private func portRuleRow(_ rule: PortForwardRule) -> some View {
        let device = NetworkInputValidator.device(for: rule.localIpAddress, in: store.devices)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: CalixTheme.Spacing.xs) {
                StatusBadgePill(text: rule.protocolName, tint: protocolTint(rule.protocolName))

                Text("WAN \(rule.remotePortDisplay) → LAN \(rule.localPortDisplay)")
                    .font(CalixTheme.Typography.mono)
                    .foregroundStyle(CalixTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Spacer()
            }

            HStack(spacing: CalixTheme.Spacing.sm) {
                Label(
                    device.map { "\($0.displayName) (\(rule.localIpAddress))" } ?? rule.localIpAddress,
                    systemImage: device?.iconType.systemImage ?? "desktopcomputer"
                )
                .font(CalixTheme.Typography.caption)
                .foregroundStyle(CalixTheme.Colors.accent)
                .lineLimit(1)

                Spacer()

                Text(rule.remoteScopeDisplay)
                    .font(CalixTheme.Typography.monoCaption)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
            }
        }
        .padding(.vertical, 3)
    }

    private func protocolTint(_ proto: String) -> Color {
        switch proto.uppercased() {
        case "TCP": return CalixTheme.Colors.band5GHz
        case "UDP": return CalixTheme.Colors.bandEthernet
        default: return CalixTheme.Colors.bandGuest
        }
    }
}

private struct AddPortForwardSheet: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    enum ProtocolChoice: String, CaseIterable, Identifiable {
        case tcp = "TCP"
        case udp = "UDP"
        case both = "TCP/UDP"

        var id: String { rawValue }
        var label: String {
            self == .both ? "Both (TCP/UDP)" : rawValue
        }
    }

    private struct ServiceTemplate: Identifiable {
        let id: String
        let name: String
        let proto: ProtocolChoice
        let port: String
    }

    private let templates: [ServiceTemplate] = [
        .init(id: "ssh", name: "SSH 22", proto: .tcp, port: "22"),
        .init(id: "http", name: "HTTP 80", proto: .tcp, port: "80"),
        .init(id: "https", name: "HTTPS 443", proto: .tcp, port: "443"),
        .init(id: "wg", name: "WireGuard 51820", proto: .udp, port: "51820"),
        .init(id: "plex", name: "Plex 32400", proto: .tcp, port: "32400"),
        .init(id: "mc", name: "Minecraft 25565", proto: .both, port: "25565")
    ]

    @State private var localIP = ""
    @State private var protocolChoice: ProtocolChoice = .tcp
    @State private var localPortStart = ""
    @State private var localPortEnd = ""
    @State private var endPortCustomized = false
    @State private var matchRemotePorts = true
    @State private var remotePortStart = ""
    @State private var remotePortEnd = ""
    @State private var anyRemoteIP = true
    @State private var remoteIP = ""

    private var parsedLocalStart: Int? { NetworkInputValidator.parsePort(localPortStart) }
    private var parsedLocalEnd: Int? {
        let raw = localPortEnd.trimmingCharacters(in: .whitespacesAndNewlines)
        return raw.isEmpty ? parsedLocalStart : NetworkInputValidator.parsePort(raw)
    }

    private var parsedRemoteStart: Int? {
        matchRemotePorts ? parsedLocalStart : NetworkInputValidator.parsePort(remotePortStart)
    }

    private var parsedRemoteEnd: Int? {
        if matchRemotePorts { return parsedLocalEnd }
        let raw = remotePortEnd.trimmingCharacters(in: .whitespacesAndNewlines)
        return raw.isEmpty ? parsedRemoteStart : NetworkInputValidator.parsePort(raw)
    }

    private var validationError: String? {
        if !localIP.isEmpty && !NetworkInputValidator.isValidIPv4(localIP) {
            return "Enter a valid local LAN IPv4 address."
        }
        if !anyRemoteIP && !remoteIP.isEmpty && !NetworkInputValidator.isValidIPv4(remoteIP) {
            return "Enter a valid remote WAN IPv4 address."
        }
        if let ls = parsedLocalStart, let le = parsedLocalEnd {
            if ls > le { return "Local start port cannot be greater than end port." }
            if protocolChoice != .udp {
                let reserved = NetworkInputValidator.overlappingReservedTCPPorts(start: ls, end: le)
                if !reserved.isEmpty {
                    let list = reserved.map(String.init).joined(separator: ", ")
                    return "TCP port\(reserved.count == 1 ? "" : "s") \(list) reserved by Calix gateway."
                }
            }
            if let rs = parsedRemoteStart, let re = parsedRemoteEnd {
                if rs > re { return "Remote start port cannot be greater than end port." }
                if (le - ls) != (re - rs) {
                    return "Remote port span (\(re - rs + 1)) must match local port span (\(le - ls + 1))."
                }
                if protocolChoice != .udp {
                    let reservedRemote = NetworkInputValidator.overlappingReservedTCPPorts(start: rs, end: re)
                    if !reservedRemote.isEmpty {
                        let list = reservedRemote.map(String.init).joined(separator: ", ")
                        return "Remote TCP port\(reservedRemote.count == 1 ? "" : "s") \(list) reserved by Calix gateway."
                    }
                }
            }
        }
        return nil
    }

    private var canSave: Bool {
        guard NetworkInputValidator.isValidIPv4(localIP),
              parsedLocalStart != nil,
              parsedLocalEnd != nil,
              parsedRemoteStart != nil,
              parsedRemoteEnd != nil,
              validationError == nil,
              !store.isBusy else {
            return false
        }
        if !anyRemoteIP && !NetworkInputValidator.isValidIPv4(remoteIP) {
            return false
        }
        return true
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Quick Service Templates") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: CalixTheme.Spacing.xs) {
                            ForEach(templates) { tpl in
                                Button(tpl.name) {
                                    Haptics.selection()
                                    protocolChoice = tpl.proto
                                    localPortStart = tpl.port
                                    localPortEnd = tpl.port
                                    endPortCustomized = false
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }

                Section("Target Local Device") {
                    HStack {
                        TextField("LAN IP (e.g. 192.168.1.50)", text: $localIP)
                            .keyboardType(.decimalPad)
                            .font(CalixTheme.Typography.mono)

                        DeviceQuickPickMenu(devices: store.devices, selectedIP: localIP) { device in
                            localIP = device.ipAddress
                        }
                    }

                    Picker("Protocol", selection: $protocolChoice) {
                        ForEach(ProtocolChoice.allCases) { option in
                            Text(option.label).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: protocolChoice) { _, _ in Haptics.selection() }
                }

                Section("Local Port Range") {
                    HStack {
                        TextField("Start (1–65535)", text: $localPortStart)
                            .keyboardType(.numberPad)
                            .font(CalixTheme.Typography.mono)
                            .onChange(of: localPortStart) { _, newValue in
                                if !endPortCustomized {
                                    localPortEnd = newValue
                                }
                            }
                        Text("–").foregroundStyle(.secondary)
                        TextField("End (optional)", text: $localPortEnd)
                            .keyboardType(.numberPad)
                            .font(CalixTheme.Typography.mono)
                            .onChange(of: localPortEnd) { _, newValue in
                                if newValue != localPortStart {
                                    endPortCustomized = !newValue.isEmpty
                                }
                            }
                    }
                }

                Section("Remote (WAN) Port & Scope") {
                    Toggle("Same as Local Ports", isOn: $matchRemotePorts)
                        .tint(CalixTheme.Colors.accent)

                    if !matchRemotePorts {
                        HStack {
                            TextField("Remote Start", text: $remotePortStart)
                                .keyboardType(.numberPad)
                                .font(CalixTheme.Typography.mono)
                            Text("–").foregroundStyle(.secondary)
                            TextField("Remote End", text: $remotePortEnd)
                                .keyboardType(.numberPad)
                                .font(CalixTheme.Typography.mono)
                        }
                    }

                    Toggle("Allow Any Remote IP", isOn: $anyRemoteIP)
                        .tint(CalixTheme.Colors.accent)

                    if !anyRemoteIP {
                        TextField("Specific Remote WAN IP", text: $remoteIP)
                            .keyboardType(.decimalPad)
                            .font(CalixTheme.Typography.mono)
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
            .navigationTitle("Add Port Forward")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        guard let ls = parsedLocalStart,
                              let le = parsedLocalEnd,
                              let rs = parsedRemoteStart,
                              let re = parsedRemoteEnd else {
                            return
                        }
                        Haptics.medium()
                        let rule = PortForwardRule(
                            protocolName: protocolChoice.rawValue,
                            localIpAddress: localIP.trimmingCharacters(in: .whitespacesAndNewlines),
                            localPortStart: ls,
                            localPortEnd: le,
                            remoteIpAddress: anyRemoteIP ? "" : remoteIP.trimmingCharacters(in: .whitespacesAndNewlines),
                            remotePortStart: rs,
                            remotePortEnd: re
                        )
                        Task {
                            await store.addPortForwardRule(rule)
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

// MARK: - 2. Application Forwarding

struct AppForwardingView: View {
    @Environment(RouterStore.self) private var store

    enum SectionTab: String, CaseIterable, Identifiable {
        case active = "Active"
        case catalog = "Profiles"
        var id: String { rawValue }
    }

    @State private var selectedTab: SectionTab = .active
    @State private var searchText = ""
    @State private var showingAddSheet = false
    @State private var preselectedRuleName: String?

    private var filteredAssociations: [ApplicationForwardAssociation] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return store.appForwardAssociations }
        return store.appForwardAssociations.filter { assoc in
            let devName = NetworkInputValidator.device(for: assoc.ipAddress, in: store.devices)?.displayName ?? ""
            return assoc.ruleName.localizedCaseInsensitiveContains(q)
                || assoc.ipAddress.localizedCaseInsensitiveContains(q)
                || devName.localizedCaseInsensitiveContains(q)
        }
    }

    private var groupedCatalog: [(category: String, rules: [ApplicationForwardRule])] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let matching = store.appForwardRules.filter { rule in
            guard !q.isEmpty else { return true }
            return rule.ruleName.localizedCaseInsensitiveContains(q)
                || rule.categoryName.localizedCaseInsensitiveContains(q)
                || rule.ports.contains(where: { $0.portRangeDisplay.localizedCaseInsensitiveContains(q) })
        }
        let grouped = Dictionary(grouping: matching) { rule in
            rule.categoryName.isEmpty ? "General" : rule.categoryName
        }
        return grouped.keys.sorted().map { ($0, grouped[$0] ?? []) }
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("View", selection: $selectedTab) {
                Text("Active (\(store.appForwardAssociations.count))").tag(SectionTab.active)
                Text("Profiles (\(store.appForwardRules.count))").tag(SectionTab.catalog)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, CalixTheme.Spacing.lg)
            .padding(.vertical, CalixTheme.Spacing.sm)
            .onChange(of: selectedTab) { _, _ in Haptics.selection() }

            switch selectedTab {
            case .active:
                activeAssociationsList
            case .catalog:
                profileCatalogList
            }
        }
        .routerCanvasBackground()
        .navigationTitle("Application Forwarding")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(
            text: $searchText,
            prompt: selectedTab == .active ? "Search active apps or IP" : "Search profiles, categories, ports"
        )
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Haptics.light()
                    preselectedRuleName = nil
                    showingAddSheet = true
                } label: {
                    Image(systemName: "plus")
                        .fontWeight(.semibold)
                }
                .accessibilityLabel("Assign Application Forward")
            }
        }
        .sheet(isPresented: $showingAddSheet) {
            AddAppForwardSheet(initialRuleName: preselectedRuleName)
        }
    }

    @ViewBuilder
    private var activeAssociationsList: some View {
        if store.appForwardAssociations.isEmpty {
            ScrollView {
                VStack(spacing: CalixTheme.Spacing.lg) {
                    if let err = store.errorMessage {
                        ErrorBanner(message: err, onDismiss: { store.clearError() })
                    }
                    EmptyStateCard(
                        title: "No Active App Forwards",
                        message: "Forward multi-port gaming, VPN, or server application profiles to a LAN device without configuring ports one by one.",
                        systemImage: "app.connected.to.app.below.fill",
                        tint: CalixTheme.Colors.bandEthernet,
                        actionTitle: "Assign Application",
                        action: {
                            preselectedRuleName = nil
                            showingAddSheet = true
                        }
                    )
                }
                .padding(CalixTheme.Spacing.lg)
            }
            .refreshable { await store.refreshSecurity() }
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
                    ForEach(filteredAssociations) { assoc in
                        associationRow(assoc)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    Haptics.medium()
                                    Task { await store.removeApplicationForwardAssociation(assoc) }
                                } label: {
                                    Label("Remove", systemImage: "trash")
                                }
                            }
                    }
                } header: {
                    Text("\(filteredAssociations.count) Forwarded Application\(filteredAssociations.count == 1 ? "" : "s")")
                }
            }
            .listStyle(.insetGrouped)
            .refreshable { await store.refreshSecurity() }
        }
    }

    @ViewBuilder
    private var profileCatalogList: some View {
        if groupedCatalog.isEmpty {
            ScrollView {
                EmptyStateCard(
                    title: store.appForwardRules.isEmpty ? "No Application Profiles" : "No Matching Profiles",
                    message: store.appForwardRules.isEmpty
                        ? "The gateway has not reported any built-in or custom application forwarding profiles."
                        : "Try a different application name or category search.",
                    systemImage: "square.grid.2x2",
                    tint: CalixTheme.Colors.bandEthernet
                )
                .padding(CalixTheme.Spacing.lg)
            }
            .refreshable { await store.refreshSecurity() }
        } else {
            List {
                ForEach(groupedCatalog, id: \.category) { group in
                    Section(group.category) {
                        ForEach(group.rules) { rule in
                            catalogRuleRow(rule)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .refreshable { await store.refreshSecurity() }
        }
    }

    private func associationRow(_ assoc: ApplicationForwardAssociation) -> some View {
        let device = NetworkInputValidator.device(for: assoc.ipAddress, in: store.devices)
        let matchingRule = store.appForwardRules.first { $0.ruleName == assoc.ruleName }

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(assoc.ruleName)
                    .font(CalixTheme.Typography.cardTitle)
                Spacer()
                if let category = matchingRule?.categoryName, !category.isEmpty {
                    StatusBadgePill(text: category, tint: CalixTheme.Colors.bandEthernet)
                }
            }

            Label(
                device.map { "\($0.displayName) (\(assoc.ipAddress))" } ?? assoc.ipAddress,
                systemImage: device?.iconType.systemImage ?? "desktopcomputer"
            )
            .font(CalixTheme.Typography.caption)
            .foregroundStyle(CalixTheme.Colors.accent)

            if let ports = matchingRule?.ports, !ports.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(ports) { spec in
                            Text("\(spec.protocolName) \(spec.portRangeDisplay)")
                                .font(CalixTheme.Typography.monoCaption)
                                .foregroundStyle(CalixTheme.Colors.textSecondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(CalixTheme.Colors.cardSurfaceElevated, in: Capsule())
                        }
                    }
                }
            }
        }
        .padding(.vertical, 3)
    }

    private func catalogRuleRow(_ rule: ApplicationForwardRule) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(rule.ruleName)
                            .font(CalixTheme.Typography.cardTitle)
                        if rule.isCustom {
                            StatusBadgePill(text: "Custom", tint: CalixTheme.Colors.accent)
                        }
                    }

                    if !rule.ports.isEmpty {
                        Text(rule.ports.map { "\($0.protocolName) \($0.portRangeDisplay)" }.joined(separator: " · "))
                            .font(CalixTheme.Typography.monoCaption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                            .lineLimit(2)
                    }
                }

                Spacer(minLength: 8)

                Button("Assign") {
                    Haptics.light()
                    preselectedRuleName = rule.ruleName
                    showingAddSheet = true
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(CalixTheme.Colors.bandEthernet)
            }
        }
        .padding(.vertical, 2)
    }
}

private struct AddAppForwardSheet: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let initialRuleName: String?

    @State private var ipAddress = ""
    @State private var selectedRuleName = ""

    private var selectedRule: ApplicationForwardRule? {
        store.appForwardRules.first { $0.ruleName == selectedRuleName }
    }

    private var canSave: Bool {
        NetworkInputValidator.isValidIPv4(ipAddress)
            && !selectedRuleName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !store.isBusy
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Target Local Device") {
                    HStack {
                        TextField("LAN IP (e.g. 192.168.1.50)", text: $ipAddress)
                            .keyboardType(.decimalPad)
                            .font(CalixTheme.Typography.mono)

                        DeviceQuickPickMenu(devices: store.devices, selectedIP: ipAddress) { device in
                            ipAddress = device.ipAddress
                        }
                    }
                }

                Section("Application Profile") {
                    if store.appForwardRules.isEmpty {
                        TextField("Application Rule Name", text: $selectedRuleName)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } else {
                        Picker("Application", selection: $selectedRuleName) {
                            ForEach(store.appForwardRules) { rule in
                                Text("\(rule.ruleName) (\(rule.categoryName))").tag(rule.ruleName)
                            }
                        }
                    }

                    if let ports = selectedRule?.ports, !ports.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Forwarded Ports")
                                .font(CalixTheme.Typography.caption)
                                .foregroundStyle(CalixTheme.Colors.textSecondary)
                            Text(ports.map { "\($0.protocolName) \($0.portRangeDisplay)" }.joined(separator: ", "))
                                .font(CalixTheme.Typography.monoCaption)
                                .foregroundStyle(CalixTheme.Colors.accent)
                        }
                    }
                }
            }
            .navigationTitle("Assign App Forward")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Assign") {
                        Haptics.medium()
                        Task {
                            await store.addApplicationForwardAssociation(
                                ipAddress: ipAddress.trimmingCharacters(in: .whitespacesAndNewlines),
                                ruleName: selectedRuleName.trimmingCharacters(in: .whitespacesAndNewlines)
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
            .onAppear {
                if let initialRuleName, !initialRuleName.isEmpty {
                    selectedRuleName = initialRuleName
                } else if let first = store.appForwardRules.first?.ruleName {
                    selectedRuleName = first
                }
            }
        }
    }
}

// MARK: - 3. Firewall Settings, Stealth Mode & 52-Service Filter Table

struct FirewallSettingsView: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    enum ServiceFilter: String, CaseIterable, Identifiable {
        case all = "All (52)"
        case blockedIn = "Blocked In"
        case blockedOut = "Blocked Out"
        case allowed = "Allowed"
        var id: String { rawValue }
    }

    @State private var draft = FirewallConfig(level: .medium, stealthMode: false, serviceRules: [:])
    @State private var hasLoaded = false
    @State private var searchText = ""
    @State private var serviceFilter: ServiceFilter = .all

    private let levelColumns: [GridItem] = [
        GridItem(.flexible(), spacing: CalixTheme.Spacing.sm),
        GridItem(.flexible(), spacing: CalixTheme.Spacing.sm)
    ]

    private var hasUnsavedChanges: Bool {
        guard let saved = store.firewallConfig else { return false }
        return draft != saved
    }

    private var blockedInboundCount: Int {
        guard draft.level != .basic else { return 0 }
        return FirewallServiceDefinition.catalog.count { def in
            ruleState(for: def).blockInbound
        }
    }

    private var blockedOutboundCount: Int {
        guard draft.level != .basic else { return 0 }
        return FirewallServiceDefinition.catalog.count { def in
            ruleState(for: def).blockOutbound
        }
    }

    private var filteredServices: [FirewallServiceDefinition] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return FirewallServiceDefinition.catalog.filter { def in
            let state = effectiveState(for: def)
            switch serviceFilter {
            case .all:
                break
            case .blockedIn:
                if !state.blockInbound { return false }
            case .blockedOut:
                if !state.blockOutbound { return false }
            case .allowed:
                if state.blockInbound || state.blockOutbound { return false }
            }

            guard !q.isEmpty else { return true }
            return def.name.localizedCaseInsensitiveContains(q)
                || def.category.localizedCaseInsensitiveContains(q)
                || def.ports.localizedCaseInsensitiveContains(q)
                || def.key.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: CalixTheme.Spacing.xl) {
                if let err = store.errorMessage {
                    ErrorBanner(
                        message: err,
                        title: "Firewall Error",
                        onRetry: { Task { await store.refreshSecurity(); syncFromStore(force: true) } },
                        onDismiss: { store.clearError() }
                    )
                }

                statusOverviewCard
                securityLevelSection
                stealthModeSection
                serviceCatalogSection
            }
            .padding(.horizontal, CalixTheme.Spacing.lg)
            .padding(.vertical, CalixTheme.Spacing.md)
        }
        .routerCanvasBackground()
        .navigationTitle("Firewall & Stealth")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, prompt: "Search 52 services, ports, category…")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Haptics.medium()
                    Task { await saveFirewall() }
                } label: {
                    if store.isBusy {
                        ProgressView().controlSize(.small)
                    } else {
                        Text("Apply")
                            .fontWeight(.semibold)
                    }
                }
                .disabled(store.isBusy)
            }
        }
        .refreshable {
            await store.refreshSecurity()
            syncFromStore(force: true)
        }
        .onAppear { syncFromStore(force: false) }
        .onChange(of: store.firewallConfig) { _, _ in
            if !hasLoaded {
                syncFromStore(force: true)
            }
        }
    }

    private var statusOverviewCard: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            HStack(spacing: CalixTheme.Spacing.md) {
                ZStack {
                    Circle()
                        .fill(levelTint(draft.level).opacity(0.16))
                        .frame(width: 46, height: 46)
                    Image(systemName: "flame.fill")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(levelTint(draft.level))
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("Firewall: \(draft.level.rawValue)")
                            .font(CalixTheme.Typography.sectionTitle)
                        if hasUnsavedChanges {
                            StatusBadgePill(text: "Unsaved", tint: CalixTheme.Colors.warning)
                        }
                    }
                    Text(draft.level.summary)
                        .font(CalixTheme.Typography.caption)
                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                }

                Spacer(minLength: 0)
            }

            HStack(spacing: CalixTheme.Spacing.sm) {
                firewallStatPill(
                    label: "STEALTH",
                    value: draft.stealthMode ? "Active" : "Off",
                    tint: draft.stealthMode ? CalixTheme.Colors.healthy : .secondary
                )
                firewallStatPill(
                    label: "INBOUND BLOCKED",
                    value: "\(blockedInboundCount) / 52",
                    tint: blockedInboundCount > 0 ? CalixTheme.Colors.accent : .secondary
                )
                firewallStatPill(
                    label: "OUTBOUND BLOCKED",
                    value: "\(blockedOutboundCount) / 52",
                    tint: blockedOutboundCount > 0 ? CalixTheme.Colors.warning : .secondary
                )
            }

            if hasUnsavedChanges {
                Button {
                    Haptics.medium()
                    Task { await saveFirewall() }
                } label: {
                    HStack {
                        if store.isBusy {
                            ProgressView().tint(.white)
                        } else {
                            Image(systemName: "checkmark.shield.fill")
                        }
                        Text("Apply Firewall Configuration")
                            .font(.subheadline.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent)
                .tint(CalixTheme.Colors.accent)
                .disabled(store.isBusy)
            }
        }
        .routerCard(
            padding: CalixTheme.Spacing.md,
            cornerRadius: CalixTheme.Radius.lg,
            style: .tinted(levelTint(draft.level))
        )
    }

    private func firewallStatPill(label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .tracking(0.4)
                .foregroundStyle(CalixTheme.Colors.textTertiary)
                .lineLimit(1)
            Text(value)
                .font(.system(.caption, design: .rounded, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(
            CalixTheme.Colors.cardSurfaceElevated.opacity(colorScheme == .dark ? 0.72 : 0.92),
            in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
        )
    }

    private var securityLevelSection: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "Security Level",
                systemImage: "shield.lefthalf.filled",
                subtitle: "Selecting a preset resets the 52 service toggles to that profile"
            )

            LazyVGrid(columns: levelColumns, spacing: CalixTheme.Spacing.sm) {
                ForEach(FirewallLevel.allCases) { level in
                    levelCard(level)
                }
            }
        }
    }

    private func levelCard(_ level: FirewallLevel) -> some View {
        let isSelected = draft.level == level
        let tint = levelTint(level)

        return Button {
            Haptics.selection()
            draft.applyPreset(for: level)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(level.rawValue)
                        .font(CalixTheme.Typography.cardTitle)
                        .foregroundStyle(CalixTheme.Colors.textPrimary)
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(tint)
                    } else if level == .medium {
                        StatusBadgePill(text: "Rec", tint: CalixTheme.Colors.healthy)
                    }
                }
                Text(level.summary)
                    .font(.caption2)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 82, alignment: .topLeading)
            .padding(12)
            .background(
                (isSelected ? tint : CalixTheme.Colors.cardSurface)
                    .opacity(isSelected ? (colorScheme == .dark ? 0.22 : 0.12) : 1.0),
                in: RoundedRectangle(cornerRadius: CalixTheme.Radius.md, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: CalixTheme.Radius.md, style: .continuous)
                    .strokeBorder(
                        isSelected ? tint.opacity(0.8) : CalixTheme.Colors.cardBorder.opacity(0.75),
                        lineWidth: isSelected ? 1.5 : 0.75
                    )
            )
        }
        .buttonStyle(TactileCardButtonStyle())
    }

    private var stealthModeSection: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            HStack(spacing: CalixTheme.Spacing.md) {
                Image(systemName: "eye.slash.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(draft.stealthMode ? CalixTheme.Colors.healthy : CalixTheme.Colors.accent)
                    .frame(width: 38, height: 38)
                    .background(
                        (draft.stealthMode ? CalixTheme.Colors.healthy : CalixTheme.Colors.accent).opacity(0.14),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )

                Toggle(isOn: $draft.stealthMode) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Stealth Mode")
                            .font(CalixTheme.Typography.cardTitle)
                        Text("Silently drop unsolicited WAN pings and port scans so your gateway stays invisible.")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                    }
                }
                .tint(CalixTheme.Colors.healthy)
                .onChange(of: draft.stealthMode) { _, _ in Haptics.light() }
            }
            .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.lg)
        }
    }

    private var serviceCatalogSection: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "Service Filters (\(filteredServices.count) of 52)",
                systemImage: "checklist",
                subtitle: "Tap IN or OUT to toggle blocking per service"
            ) {
                Button("Reset") {
                    Haptics.light()
                    draft.applyPreset(for: draft.level)
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(CalixTheme.Colors.accent)
                .disabled(draft.level == .basic)
            }

            if draft.level == .basic {
                SecurityCalloutCard(
                    title: "Basic Mode Disables Service Filtering",
                    message: "All 52 services remain open while Basic is selected. Choose Low, Medium, or High above to enable granular inbound/outbound toggles.",
                    systemImage: "info.circle.fill",
                    tint: CalixTheme.Colors.warning
                )
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: CalixTheme.Spacing.xs) {
                    ForEach(ServiceFilter.allCases) { filter in
                        let active = serviceFilter == filter
                        Button(filter.rawValue) {
                            Haptics.selection()
                            serviceFilter = filter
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

            if filteredServices.isEmpty {
                EmptyStateCard(
                    title: "No Matching Services",
                    message: "Try adjusting your search query or filter chip.",
                    systemImage: "magnifyingglass",
                    tint: CalixTheme.Colors.accent
                )
            } else {
                LazyVStack(spacing: CalixTheme.Spacing.sm) {
                    ForEach(filteredServices) { def in
                        serviceRuleCard(def)
                    }
                }
            }
        }
    }

    private func serviceRuleCard(_ def: FirewallServiceDefinition) -> some View {
        let state = effectiveState(for: def)
        let disabled = draft.level == .basic

        return HStack(spacing: CalixTheme.Spacing.sm) {
            VStack(alignment: .leading, spacing: 3) {
                Text(def.name)
                    .font(CalixTheme.Typography.cardTitle)
                    .foregroundStyle(CalixTheme.Colors.textPrimary)
                    .lineLimit(1)

                Text(def.category)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
                    .lineLimit(1)

                Text(def.ports)
                    .font(CalixTheme.Typography.monoCaption)
                    .foregroundStyle(CalixTheme.Colors.textTertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            HStack(spacing: 6) {
                directionToggleButton(
                    label: "IN",
                    isBlocked: state.blockInbound,
                    disabled: disabled
                ) {
                    toggleService(def, inbound: true)
                }

                directionToggleButton(
                    label: "OUT",
                    isBlocked: state.blockOutbound,
                    disabled: disabled
                ) {
                    toggleService(def, inbound: false)
                }
            }
        }
        .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.md)
        .opacity(disabled ? 0.65 : 1.0)
    }

    private func directionToggleButton(
        label: String,
        isBlocked: Bool,
        disabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            Haptics.light()
            action()
        } label: {
            VStack(spacing: 2) {
                Text(label)
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(0.4)
                Text(isBlocked ? "BLOCK" : "ALLOW")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
            }
            .foregroundStyle(isBlocked ? CalixTheme.Colors.critical : CalixTheme.Colors.healthy)
            .frame(width: 52, height: 36)
            .background(
                (isBlocked ? CalixTheme.Colors.critical : CalixTheme.Colors.healthy)
                    .opacity(colorScheme == .dark ? 0.20 : 0.12),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        (isBlocked ? CalixTheme.Colors.critical : CalixTheme.Colors.healthy).opacity(0.45),
                        lineWidth: 0.9
                    )
            )
        }
        .buttonStyle(TactileCardButtonStyle())
        .disabled(disabled)
        .accessibilityLabel("\(label) \(isBlocked ? "Blocked" : "Allowed")")
    }

    private func ruleState(for def: FirewallServiceDefinition) -> FirewallServiceRuleState {
        if let existing = draft.serviceRules[def.key] {
            return existing
        }
        let defaults = def.defaultBlocked(for: draft.level)
        return FirewallServiceRuleState(
            key: def.key,
            blockInbound: defaults.inbound,
            blockOutbound: defaults.outbound
        )
    }

    private func effectiveState(for def: FirewallServiceDefinition) -> FirewallServiceRuleState {
        if draft.level == .basic {
            return FirewallServiceRuleState(key: def.key, blockInbound: false, blockOutbound: false)
        }
        return ruleState(for: def)
    }

    private func toggleService(_ def: FirewallServiceDefinition, inbound: Bool) {
        var current = ruleState(for: def)
        if inbound {
            current.blockInbound.toggle()
        } else {
            current.blockOutbound.toggle()
        }
        draft.serviceRules[def.key] = current
    }

    private func levelTint(_ level: FirewallLevel) -> Color {
        switch level {
        case .basic: return CalixTheme.Colors.critical
        case .low: return CalixTheme.Colors.warning
        case .medium: return CalixTheme.Colors.healthy
        case .high: return CalixTheme.Colors.accent
        }
    }

    private func syncFromStore(force: Bool) {
        if let existing = store.firewallConfig, (force || !hasLoaded) {
            draft = existing
            hasLoaded = true
        } else if !hasLoaded {
            var initial = FirewallConfig(level: .medium, stealthMode: false, serviceRules: [:])
            initial.applyPreset(for: .medium)
            draft = initial
        }
    }

    private func saveFirewall() async {
        await store.saveFirewallConfig(draft)
        if store.errorMessage == nil {
            Haptics.success()
        } else {
            Haptics.error()
        }
    }
}

// MARK: - 4. DMZ Hosting

struct DMZHostingView: View {
    @Environment(RouterStore.self) private var store

    @State private var dmzEnabled = false
    @State private var hostIP = ""
    @State private var confirmEnableDMZ = false

    private var gatewayIP: String {
        store.dhcpSettings?.ethIpAddress ?? "192.168.1.1"
    }

    private var validationError: String? {
        guard dmzEnabled else { return nil }
        let trimmed = hostIP.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        if !NetworkInputValidator.isValidIPv4(trimmed) {
            return "Enter a valid LAN IPv4 address."
        }
        if trimmed == gatewayIP || NetworkInputValidator.restrictedDMZAddresses.contains(trimmed) {
            return "Address \(trimmed) is reserved and cannot be used as a DMZ host."
        }
        return nil
    }

    private var canApply: Bool {
        if store.isBusy { return false }
        if dmzEnabled {
            let trimmed = hostIP.trimmingCharacters(in: .whitespacesAndNewlines)
            return NetworkInputValidator.isValidIPv4(trimmed) && validationError == nil
        }
        return store.dmzConfig.isEnabled
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: CalixTheme.Spacing.xl) {
                if let err = store.errorMessage {
                    ErrorBanner(message: err, onDismiss: { store.clearError() })
                }

                statusCard

                SecurityCalloutCard(
                    title: "Full Inbound Exposure Warning",
                    message: "A DMZ host sits outside the gateway firewall and receives all unsolicited WAN traffic. Use Port Forwarding instead whenever possible, and only place hardened hosts in DMZ.",
                    systemImage: "exclamationmark.triangle.fill",
                    tint: CalixTheme.Colors.warning
                )

                configurationCard

                Button {
                    Haptics.medium()
                    if dmzEnabled {
                        confirmEnableDMZ = true
                    } else {
                        Task { await disableDMZ() }
                    }
                } label: {
                    HStack {
                        if store.isBusy {
                            ProgressView().tint(.white)
                        } else {
                            Image(systemName: dmzEnabled ? "shield.slash.fill" : "checkmark.shield.fill")
                        }
                        Text(dmzEnabled ? "Apply DMZ Host" : "Disable DMZ Hosting")
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .tint(dmzEnabled ? CalixTheme.Colors.warning : CalixTheme.Colors.healthy)
                .disabled(!canApply)
            }
            .padding(.horizontal, CalixTheme.Spacing.lg)
            .padding(.vertical, CalixTheme.Spacing.md)
        }
        .routerCanvasBackground()
        .navigationTitle("DMZ Hosting")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await store.refreshSecurity()
            syncFromStore()
        }
        .onAppear { syncFromStore() }
        .onChange(of: store.dmzConfig) { _, _ in syncFromStore() }
        .confirmationDialog(
            "Expose \(hostIP.trimmingCharacters(in: .whitespacesAndNewlines)) as DMZ Host?",
            isPresented: $confirmEnableDMZ,
            titleVisibility: .visible
        ) {
            Button("Enable DMZ Host", role: .destructive) {
                Task { await enableDMZ() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("All unsolicited inbound WAN traffic not matched by Port Forwarding will be forwarded directly to this LAN host.")
        }
    }

    private var statusCard: some View {
        let active = store.dmzConfig.isEnabled
        let matched = active ? NetworkInputValidator.device(for: store.dmzConfig.hostIP, in: store.devices) : nil

        return HStack(spacing: CalixTheme.Spacing.md) {
            ZStack {
                Circle()
                    .fill((active ? CalixTheme.Colors.warning : CalixTheme.Colors.healthy).opacity(0.16))
                    .frame(width: 48, height: 48)
                Image(systemName: active ? "shield.slash.fill" : "checkmark.shield.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(active ? CalixTheme.Colors.warning : CalixTheme.Colors.healthy)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    StatusPulseDot(
                        color: active ? CalixTheme.Colors.warning : CalixTheme.Colors.healthy,
                        size: 6,
                        animate: active
                    )
                    Text(active ? "DMZ Host Active" : "DMZ Hosting Disabled")
                        .font(CalixTheme.Typography.sectionTitle)
                }
                Text(active
                    ? (matched.map { "\($0.displayName) · \(store.dmzConfig.hostIP)" } ?? store.dmzConfig.hostIP)
                    : "All LAN hosts are shielded behind gateway NAT.")
                    .font(CalixTheme.Typography.caption)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
            }

            Spacer(minLength: 0)
        }
        .routerCard(
            padding: CalixTheme.Spacing.md,
            cornerRadius: CalixTheme.Radius.lg,
            style: .tinted(active ? CalixTheme.Colors.warning : CalixTheme.Colors.healthy)
        )
    }

    private var configurationCard: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            Toggle(isOn: $dmzEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Enable DMZ Hosting")
                        .font(CalixTheme.Typography.cardTitle)
                    Text("Select a single connected device or enter a static LAN IP")
                        .font(CalixTheme.Typography.caption)
                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                }
            }
            .tint(CalixTheme.Colors.warning)
            .onChange(of: dmzEnabled) { _, _ in Haptics.light() }

            if dmzEnabled {
                Divider()
                    .overlay(CalixTheme.Colors.cardBorder.opacity(0.6))

                VStack(alignment: .leading, spacing: CalixTheme.Spacing.sm) {
                    HStack {
                        Text("DMZ Host IPv4")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                        Spacer()
                        DeviceQuickPickMenu(devices: store.devices, selectedIP: hostIP) { device in
                            hostIP = device.ipAddress
                        }
                    }

                    TextField("192.168.1.50", text: $hostIP)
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

                    if let validationError {
                        Label(validationError, systemImage: "exclamationmark.circle.fill")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.critical)
                    }
                }
            }
        }
        .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.lg)
    }

    private func syncFromStore() {
        dmzEnabled = store.dmzConfig.isEnabled
        if !store.dmzConfig.hostIP.isEmpty {
            hostIP = store.dmzConfig.hostIP
        }
    }

    private func enableDMZ() async {
        await store.setDMZHost(ip: hostIP.trimmingCharacters(in: .whitespacesAndNewlines))
        if store.errorMessage == nil {
            Haptics.success()
        } else {
            Haptics.error()
        }
    }

    private func disableDMZ() async {
        await store.disableDMZHost()
        if store.errorMessage == nil {
            Haptics.success()
        } else {
            Haptics.error()
        }
    }
}

// MARK: - 5. UPnP & Active Port Mappings

struct UPnPView: View {
    @Environment(RouterStore.self) private var store

    @State private var isUpdatingToggle = false

    private var upnpEnabled: Bool {
        store.upnpConfig?.enabled ?? store.securityOverview?.isUPnPEnabled ?? false
    }

    private var natTraversalEnabled: Bool {
        store.upnpConfig?.natTraversalEnabled ?? false
    }

    private var activeMappings: [UPnPMapping] {
        store.upnpConfig?.activeMappings ?? store.securityOverview?.activeUPnPMappings ?? []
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
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Enable UPnP")
                            .font(CalixTheme.Typography.cardTitle)
                        Text("Allow LAN devices & consoles to request automatic port mappings")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                    }

                    Spacer(minLength: 8)

                    if isUpdatingToggle {
                        ProgressView().controlSize(.small)
                    } else {
                        Toggle(
                            "UPnP",
                            isOn: Binding(
                                get: { upnpEnabled },
                                set: { newValue in
                                    updateUPnP(enabled: newValue, natTraversal: newValue ? natTraversalEnabled : false)
                                }
                            )
                        )
                        .labelsHidden()
                        .tint(CalixTheme.Colors.bandGuest)
                    }
                }

                Toggle(
                    isOn: Binding(
                        get: { upnpEnabled && natTraversalEnabled },
                        set: { newValue in
                            updateUPnP(enabled: upnpEnabled, natTraversal: newValue)
                        }
                    )
                ) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("UPnP NAT Traversal")
                            .font(CalixTheme.Typography.cardTitle)
                        Text("Enable automatic NAT-T discovery for peer-to-peer apps")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                    }
                }
                .tint(CalixTheme.Colors.accent)
                .disabled(!upnpEnabled || isUpdatingToggle || store.isBusy)
            } header: {
                Text("Universal Plug and Play")
            }

            Section {
                if activeMappings.isEmpty {
                    EmptyStateCard(
                        title: "No Active UPnP Mappings",
                        message: upnpEnabled
                            ? "No LAN applications currently hold dynamic UPnP port leases."
                            : "UPnP is disabled, so dynamic port leases are blocked.",
                        systemImage: "arrow.triangle.2.circlepath.circle",
                        tint: CalixTheme.Colors.bandGuest
                    )
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                    .listRowBackground(Color.clear)
                } else {
                    ForEach(activeMappings) { mapping in
                        upnpMappingRow(mapping)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    Haptics.medium()
                                    Task { await store.removeUPnPMapping(mapping) }
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                    }
                }
            } header: {
                Text("Live UPnP Port Mappings (\(activeMappings.count))")
            } footer: {
                if !activeMappings.isEmpty {
                    Text("Swipe left or tap the trash button to revoke any dynamic UPnP lease immediately.")
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("UPnP & Mappings")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await store.refreshSecurity()
        }
    }

    private func upnpMappingRow(_ mapping: UPnPMapping) -> some View {
        let device = NetworkInputValidator.device(for: mapping.internalIP, in: store.devices)

        return HStack(spacing: CalixTheme.Spacing.md) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: CalixTheme.Spacing.xs) {
                    StatusBadgePill(
                        text: mapping.protocolName.uppercased(),
                        tint: mapping.protocolName.uppercased() == "TCP"
                            ? CalixTheme.Colors.band5GHz
                            : CalixTheme.Colors.bandEthernet
                    )

                    Text("EXT \(mapping.externalPortDisplay) → INT \(mapping.internalPortDisplay)")
                        .font(CalixTheme.Typography.mono)
                        .foregroundStyle(CalixTheme.Colors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }

                Label(
                    device.map { "\($0.displayName) (\(mapping.internalIP))" } ?? mapping.internalIP,
                    systemImage: device?.iconType.systemImage ?? "desktopcomputer"
                )
                .font(CalixTheme.Typography.caption)
                .foregroundStyle(CalixTheme.Colors.textSecondary)
            }

            Spacer(minLength: 4)

            Button(role: .destructive) {
                Haptics.medium()
                Task { await store.removeUPnPMapping(mapping) }
            } label: {
                Image(systemName: "trash")
                    .font(.subheadline)
                    .foregroundStyle(CalixTheme.Colors.critical)
                    .padding(8)
                    .background(CalixTheme.Colors.critical.opacity(0.12), in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(store.isBusy)
            .accessibilityLabel("Delete UPnP mapping on port \(mapping.externalPortDisplay)")
        }
        .padding(.vertical, 2)
    }

    private func updateUPnP(enabled: Bool, natTraversal: Bool) {
        Haptics.medium()
        isUpdatingToggle = true
        Task {
            await store.setUPnP(enabled: enabled, natTraversalEnabled: natTraversal)
            isUpdatingToggle = false
            if store.errorMessage == nil {
                Haptics.success()
            } else {
                Haptics.error()
            }
        }
    }
}

// MARK: - 6. ARP Spoof Protection

struct ARPSpoofView: View {
    @Environment(RouterStore.self) private var store

    @State private var isUpdating = false

    private var isProtected: Bool {
        store.arpSpoofConfig?.isEnabled ?? false
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: CalixTheme.Spacing.xl) {
                if let err = store.errorMessage {
                    ErrorBanner(message: err, onDismiss: { store.clearError() })
                }

                HStack(spacing: CalixTheme.Spacing.md) {
                    ZStack {
                        Circle()
                            .fill((isProtected ? CalixTheme.Colors.healthy : CalixTheme.Colors.warning).opacity(0.16))
                            .frame(width: 52, height: 52)
                        Image(systemName: isProtected ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(isProtected ? CalixTheme.Colors.healthy : CalixTheme.Colors.warning)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            StatusPulseDot(
                                color: isProtected ? CalixTheme.Colors.healthy : CalixTheme.Colors.warning,
                                size: 6,
                                animate: isProtected
                            )
                            Text(isProtected ? "ARP Spoof Protection Active" : "ARP Protection Disabled")
                                .font(CalixTheme.Typography.sectionTitle)
                        }
                        Text(isProtected
                            ? "Gateway validates LAN ARP frames to block spoofing attacks."
                            : "Enable protection to mitigate on-LAN ARP poisoning.")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                    }

                    Spacer(minLength: 0)
                }
                .routerCard(
                    padding: CalixTheme.Spacing.md,
                    cornerRadius: CalixTheme.Radius.lg,
                    style: .tinted(isProtected ? CalixTheme.Colors.healthy : CalixTheme.Colors.warning)
                )

                HStack(spacing: CalixTheme.Spacing.md) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("ARP Spoof Protection")
                            .font(CalixTheme.Typography.cardTitle)
                        Text("Inspect ARP replies and prevent unauthorized MAC-to-IP hijacking")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                    }

                    Spacer(minLength: 8)

                    if isUpdating {
                        ProgressView().controlSize(.small)
                    } else {
                        Toggle(
                            "ARP Spoof Protection",
                            isOn: Binding(
                                get: { isProtected },
                                set: { newValue in
                                    Haptics.medium()
                                    isUpdating = true
                                    Task {
                                        await store.setARPSpoofEnabled(newValue)
                                        isUpdating = false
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
                .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.lg)

                SecurityCalloutCard(
                    title: "Why Enable ARP Spoof Protection?",
                    message: "On shared Wi-Fi or wired LANs, a compromised host can broadcast forged ARP replies to intercept traffic destined for your gateway. Keeping ARP Spoof Protection enabled blocks malicious ARP cache poisoning with zero impact on normal throughput.",
                    systemImage: "info.circle.fill",
                    tint: CalixTheme.Colors.accent
                )
            }
            .padding(.horizontal, CalixTheme.Spacing.lg)
            .padding(.vertical, CalixTheme.Spacing.md)
        }
        .routerCanvasBackground()
        .navigationTitle("ARP Spoof Protection")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await store.refreshSecurity()
        }
    }
}

// MARK: - 7. Admin Credentials & Remote GUI Access

struct AdminRemoteView: View {
    @Environment(RouterStore.self) private var store

    @State private var credentialsRequired = true
    @State private var adminUsername = "admin"
    @State private var newPassword = ""
    @State private var confirmPassword = ""
    @State private var showPasswords = false
    @State private var showPasswordForm = false

    @State private var isUpdatingRemote = false
    @State private var isUpdatingReadOnly = false
    @State private var confirmEnableRemoteGUI = false
    @State private var confirmUpdatePassword = false

    private var config: AdminAndRemoteGUIConfig? {
        store.adminRemoteConfig
    }

    private var remoteGUIEnabled: Bool {
        config?.remoteGUIEnabled ?? false
    }

    private var readOnlyEnabled: Bool {
        config?.readOnlySubscriberMode ?? false
    }

    private var supportUserName: String {
        config?.supportUserName ?? "support"
    }

    private var passwordValidationError: String? {
        let user = adminUsername.trimmingCharacters(in: .whitespacesAndNewlines)
        if user.isEmpty { return "Admin username cannot be empty." }
        if user.caseInsensitiveCompare(supportUserName) == .orderedSame {
            return "Admin username cannot match support username (\(supportUserName))."
        }
        if newPassword.isEmpty { return nil }
        if newPassword.count < 4 { return "Use at least 4 characters (8+ strongly recommended)." }
        if !confirmPassword.isEmpty && newPassword != confirmPassword {
            return "Passwords do not match."
        }
        return nil
    }

    private var canSubmitPasswordChange: Bool {
        !adminUsername.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !newPassword.isEmpty
            && newPassword == confirmPassword
            && passwordValidationError == nil
            && !store.isBusy
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: CalixTheme.Spacing.xl) {
                if let err = store.errorMessage {
                    ErrorBanner(message: err, onDismiss: { store.clearError() })
                }

                remoteGUISection
                subscriberAccessSection
                adminCredentialsSection
            }
            .padding(.horizontal, CalixTheme.Spacing.lg)
            .padding(.vertical, CalixTheme.Spacing.md)
        }
        .routerCanvasBackground()
        .navigationTitle("Admin & Remote GUI")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await store.refreshSecurity()
            syncFromStore()
        }
        .onAppear { syncFromStore() }
        .onChange(of: store.adminRemoteConfig) { _, _ in syncFromStore() }
        .confirmationDialog(
            "Enable Remote WAN GUI Access?",
            isPresented: $confirmEnableRemoteGUI,
            titleVisibility: .visible
        ) {
            Button("Enable Remote GUI", role: .destructive) {
                setRemoteGUI(true)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Enabling Remote GUI exposes the gateway's web login screen to the public internet on port \(config?.remoteGUIPort ?? "8080"). Make sure a strong admin password is set.")
        }
        .confirmationDialog(
            "Update Gateway Admin Credentials?",
            isPresented: $confirmUpdatePassword,
            titleVisibility: .visible
        ) {
            Button("Update Credentials", role: .destructive) {
                Task { await commitAdminCredentials() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("If you are currently signed in with this admin account, you may need to sign in again with the new password.")
        }
    }

    // MARK: Remote GUI Section

    private var remoteGUISection: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "Remote WAN Administration",
                systemImage: "globe.badge.chevron.backward",
                subtitle: "Control whether the router interface is reachable from outside your home"
            ) {
                StatusBadgePill(
                    text: remoteGUIEnabled ? "EXPOSED" : "LAN ONLY",
                    tint: remoteGUIEnabled ? CalixTheme.Colors.critical : CalixTheme.Colors.healthy,
                    systemImage: remoteGUIEnabled ? "exclamationmark.triangle.fill" : "lock.fill"
                )
            }

            if remoteGUIEnabled {
                SecurityCalloutCard(
                    title: "Security Warning: Remote GUI Enabled",
                    message: "Your router's admin portal is reachable over the WAN on port \(config?.remoteGUIPort ?? "8080"). Disable Remote GUI when you do not actively need external management.",
                    systemImage: "exclamationmark.octagon.fill",
                    tint: CalixTheme.Colors.critical
                )
            }

            if config?.remoteGUIPortUPnPConflict == true {
                SecurityCalloutCard(
                    title: "UPnP Port Conflict Detected",
                    message: "Remote GUI port \(config?.remoteGUIPort ?? "8080") conflicts with an active UPnP mapping.",
                    systemImage: "exclamationmark.triangle.fill",
                    tint: CalixTheme.Colors.warning
                )
            }

            VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                HStack(spacing: CalixTheme.Spacing.md) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Remote GUI Access")
                            .font(CalixTheme.Typography.cardTitle)
                        Text(remoteGUIEnabled
                            ? "Accessible externally on port \(config?.remoteGUIPort ?? "8080")"
                            : "Blocked on WAN — local network management only")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                    }

                    Spacer(minLength: 8)

                    if isUpdatingRemote {
                        ProgressView().controlSize(.small)
                    } else {
                        Toggle(
                            "Remote GUI",
                            isOn: Binding(
                                get: { remoteGUIEnabled },
                                set: { newValue in
                                    if newValue {
                                        Haptics.warning()
                                        confirmEnableRemoteGUI = true
                                    } else {
                                        setRemoteGUI(false)
                                    }
                                }
                            )
                        )
                        .labelsHidden()
                        .tint(CalixTheme.Colors.critical)
                    }
                }

                if let url = config?.remoteIPv4URL, remoteGUIEnabled {
                    Divider()
                        .overlay(CalixTheme.Colors.cardBorder.opacity(0.6))

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Remote WAN URL")
                                .font(CalixTheme.Typography.caption)
                                .foregroundStyle(CalixTheme.Colors.textSecondary)
                            Text(url)
                                .font(CalixTheme.Typography.mono)
                                .foregroundStyle(CalixTheme.Colors.accent)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        Spacer()
                        Button {
                            NetworkInputValidator.copyToPasteboard(url)
                            Haptics.success()
                            store.showToast("Remote GUI URL copied.")
                        } label: {
                            Label("Copy", systemImage: "doc.on.doc")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }

                Divider()
                    .overlay(CalixTheme.Colors.cardBorder.opacity(0.6))

                HStack {
                    Text("Support Remote GUI")
                        .font(CalixTheme.Typography.caption)
                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                    Spacer()
                    StatusBadgePill(
                        text: config?.supportRemoteGUIEnabled == true ? "Enabled" : "Disabled",
                        tint: config?.supportRemoteGUIEnabled == true ? CalixTheme.Colors.warning : .secondary
                    )
                }

                if let port = config?.remoteGUIPort, !port.isEmpty {
                    HStack {
                        Text("Remote Port")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                        Spacer()
                        Text("\(port)\(port == "8443" ? " (HTTPS)" : " (HTTP)")")
                            .font(CalixTheme.Typography.monoCaption)
                            .foregroundStyle(CalixTheme.Colors.textPrimary)
                    }
                }
            }
            .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.lg)
        }
    }

    // MARK: Subscriber Read-Only Mode

    private var subscriberAccessSection: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            HStack(spacing: CalixTheme.Spacing.md) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Subscriber Read-Only Mode")
                        .font(CalixTheme.Typography.cardTitle)
                    Text("Restricts the subscriber admin login to status inspection only")
                        .font(CalixTheme.Typography.caption)
                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                }

                Spacer(minLength: 8)

                if isUpdatingReadOnly {
                    ProgressView().controlSize(.small)
                } else {
                    Toggle(
                        "Read-Only Mode",
                        isOn: Binding(
                            get: { readOnlyEnabled },
                            set: { newValue in
                                Haptics.medium()
                                isUpdatingReadOnly = true
                                Task {
                                    await store.setReadOnlySubscriberMode(newValue)
                                    isUpdatingReadOnly = false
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
                    .tint(CalixTheme.Colors.accent)
                }
            }
            .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.lg)
        }
    }

    // MARK: Admin Credentials & Password Change

    private var adminCredentialsSection: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "Admin Credentials",
                systemImage: "person.badge.key.fill",
                subtitle: "Manage subscriber gateway login & rotate admin password"
            )

            VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Admin Account")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                        Text(config?.adminUserName ?? adminUsername)
                            .font(CalixTheme.Typography.mono)
                            .foregroundStyle(CalixTheme.Colors.textPrimary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Support Account")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                        Text(supportUserName)
                            .font(CalixTheme.Typography.mono)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                    }
                }

                Divider()
                    .overlay(CalixTheme.Colors.cardBorder.opacity(0.6))

                DisclosureGroup(isExpanded: $showPasswordForm) {
                    VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                        Toggle(isOn: $credentialsRequired) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Require Admin Login")
                                    .font(CalixTheme.Typography.cardTitle)
                                Text("Require username and password to open router settings")
                                    .font(CalixTheme.Typography.caption)
                                    .foregroundStyle(CalixTheme.Colors.textSecondary)
                            }
                        }
                        .tint(CalixTheme.Colors.healthy)

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Admin Username")
                                .font(CalixTheme.Typography.caption)
                                .foregroundStyle(CalixTheme.Colors.textSecondary)
                            TextField("admin", text: $adminUsername)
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

                        passwordInputField(
                            title: "New Password",
                            placeholder: "Enter new admin password",
                            text: $newPassword
                        )

                        passwordInputField(
                            title: "Confirm New Password",
                            placeholder: "Re-enter new admin password",
                            text: $confirmPassword
                        )

                        if !newPassword.isEmpty && !confirmPassword.isEmpty {
                            let matches = newPassword == confirmPassword
                            Label(
                                matches ? "Passwords match" : "Passwords do not match",
                                systemImage: matches ? "checkmark.circle.fill" : "xmark.circle.fill"
                            )
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(matches ? CalixTheme.Colors.healthy : CalixTheme.Colors.critical)
                        }

                        if let passwordValidationError {
                            Label(passwordValidationError, systemImage: "exclamationmark.triangle.fill")
                                .font(CalixTheme.Typography.caption)
                                .foregroundStyle(CalixTheme.Colors.critical)
                        }

                        Button {
                            Haptics.medium()
                            confirmUpdatePassword = true
                        } label: {
                            HStack {
                                if store.isBusy {
                                    ProgressView().tint(.white)
                                } else {
                                    Image(systemName: "key.fill")
                                }
                                Text("Update Admin Password")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(CalixTheme.Colors.accent)
                        .disabled(!canSubmitPasswordChange)
                    }
                    .padding(.top, CalixTheme.Spacing.md)
                } label: {
                    HStack(spacing: CalixTheme.Spacing.sm) {
                        Image(systemName: "lock.rotation")
                            .foregroundStyle(CalixTheme.Colors.accent)
                        Text("Change Admin Password")
                            .font(CalixTheme.Typography.cardTitle)
                            .foregroundStyle(CalixTheme.Colors.textPrimary)
                    }
                }
            }
            .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.lg)
        }
    }

    private func passwordInputField(title: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(CalixTheme.Typography.caption)
                .foregroundStyle(CalixTheme.Colors.textSecondary)

            HStack {
                Group {
                    if showPasswords {
                        TextField(placeholder, text: text)
                    } else {
                        SecureField(placeholder, text: text)
                    }
                }
                .font(CalixTheme.Typography.mono)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

                Button {
                    showPasswords.toggle()
                    Haptics.light()
                } label: {
                    Image(systemName: showPasswords ? "eye.slash.fill" : "eye.fill")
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
    }

    private func setRemoteGUI(_ enabled: Bool) {
        Haptics.medium()
        isUpdatingRemote = true
        Task {
            await store.setRemoteGUIEnabled(enabled)
            isUpdatingRemote = false
            if store.errorMessage == nil {
                Haptics.success()
            } else {
                Haptics.error()
            }
        }
    }

    private func commitAdminCredentials() async {
        await store.updateAdminCredentials(
            required: credentialsRequired,
            username: adminUsername.trimmingCharacters(in: .whitespacesAndNewlines),
            password: newPassword
        )
        if store.errorMessage == nil {
            Haptics.success()
            newPassword = ""
            confirmPassword = ""
            showPasswordForm = false
        } else {
            Haptics.error()
        }
    }

    private func syncFromStore() {
        guard let cfg = store.adminRemoteConfig else { return }
        credentialsRequired = cfg.adminCredentialsRequired
        if !cfg.adminUserName.isEmpty {
            adminUsername = cfg.adminUserName
        }
    }
}
