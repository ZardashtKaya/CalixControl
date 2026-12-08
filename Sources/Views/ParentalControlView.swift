import SwiftUI

// MARK: - Parental Controls & Access Rules View

struct ParentalControlView: View {
    enum ControlTab: String, CaseIterable, Identifiable, Sendable {
        case websites = "Websites"
        case services = "Services"
        case schedules = "Schedules"

        var id: String { rawValue }
    }

    @Environment(RouterStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedTab: ControlTab = .websites
    @State private var showAddWebsiteSheet = false
    @State private var showAddServiceSheet = false
    @State private var showCreateCustomServiceSheet = false
    @State private var showAddScheduleSheet = false

    private var deviceByIP: [String: RouterDevice] {
        Dictionary(
            store.devices.map { ($0.ipAddress, $0) },
            uniquingKeysWith: { lhs, rhs in lhs.isOnline ? lhs : rhs }
        )
    }

    private var deviceByMAC: [String: RouterDevice] {
        Dictionary(
            store.devices.map { ($0.macAddress.lowercased(), $0) },
            uniquingKeysWith: { lhs, rhs in lhs.isOnline ? lhs : rhs }
        )
    }

    private var serviceRuleByName: [String: ServiceBlockRule] {
        Dictionary(
            store.serviceBlockRules.map { ($0.ruleName.lowercased(), $0) },
            uniquingKeysWith: { first, _ in first }
        )
    }

    var body: some View {
        List {
            if let error = store.errorMessage {
                Section {
                    ErrorBanner(
                        message: error,
                        title: "Access Control Error",
                        onRetry: { Task { await store.refreshAccessControls() } },
                        onDismiss: { store.clearError() }
                    )
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }

            // Segmented Switcher + Live Counts Strip
            Section {
                VStack(spacing: CalixTheme.Spacing.md) {
                    Picker("Parental Control Mode", selection: $selectedTab) {
                        ForEach(ControlTab.allCases) { tab in
                            Text(tab.rawValue).tag(tab)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: selectedTab) { _, _ in
                        Haptics.selection()
                    }

                    HStack(spacing: CalixTheme.Spacing.sm) {
                        countPill(
                            label: "WEBSITES",
                            count: store.websiteBlockRules.count,
                            tint: CalixTheme.Colors.critical,
                            isSelected: selectedTab == .websites
                        )
                        countPill(
                            label: "SERVICES",
                            count: store.serviceBlockAssociations.count,
                            tint: CalixTheme.Colors.warning,
                            isSelected: selectedTab == .services
                        )
                        countPill(
                            label: "SCHEDULES",
                            count: store.scheduleAccessRules.count,
                            tint: CalixTheme.Colors.bandEthernet,
                            isSelected: selectedTab == .schedules
                        )
                    }
                }
                .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                .listRowBackground(Color.clear)
            }

            switch selectedTab {
            case .websites:
                websiteBlockingSections
            case .services:
                serviceBlockingSections
            case .schedules:
                scheduledAccessSections
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .routerCanvasBackground()
        .navigationTitle("Parental Controls")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Haptics.light()
                    triggerAddForCurrentTab()
                } label: {
                    Image(systemName: "plus")
                }
                .disabled(selectedTab == .schedules && store.isScheduleManagedByMobileApp)
                .accessibilityLabel("Add \(selectedTab.rawValue) rule")
            }
        }
        .refreshable {
            await store.refreshAccessControls()
        }
        .task {
            await store.refreshAccessControls()
        }
        .sheet(isPresented: $showAddWebsiteSheet) {
            AddWebsiteBlockSheet()
        }
        .sheet(isPresented: $showAddServiceSheet) {
            AddServiceBlockSheet(onCreateCustomService: {
                showAddServiceSheet = false
                Task {
                    try? await Task.sleep(for: .milliseconds(300))
                    showCreateCustomServiceSheet = true
                }
            })
        }
        .sheet(isPresented: $showCreateCustomServiceSheet) {
            CreateCustomServiceRuleSheet()
        }
        .sheet(isPresented: $showAddScheduleSheet) {
            AddScheduleAccessSheet()
        }
    }

    private func countPill(label: String, count: Int, tint: Color, isSelected: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .tracking(0.5)
                .foregroundStyle(isSelected ? tint : CalixTheme.Colors.textTertiary)
            Text("\(count)")
                .font(.system(.title3, design: .rounded, weight: .bold))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(isSelected ? tint : CalixTheme.Colors.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, CalixTheme.Spacing.md)
        .padding(.vertical, CalixTheme.Spacing.sm)
        .routerCard(
            padding: 0,
            cornerRadius: CalixTheme.Radius.md,
            style: isSelected ? .tinted(tint) : .standard
        )
    }

    private func triggerAddForCurrentTab() {
        switch selectedTab {
        case .websites:
            showAddWebsiteSheet = true
        case .services:
            showAddServiceSheet = true
        case .schedules:
            showAddScheduleSheet = true
        }
    }

    // MARK: - 1. Website Blocking Sections

    @ViewBuilder
    private var websiteBlockingSections: some View {
        Section {
            if store.websiteBlockRules.isEmpty {
                EmptyStateCard(
                    title: "No Blocked Websites",
                    message: "Block specific domains across your entire LAN or for individual devices.",
                    systemImage: "globe.badge.chevron.backward",
                    tint: CalixTheme.Colors.critical,
                    actionTitle: "Block Website"
                ) {
                    showAddWebsiteSheet = true
                }
                .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                .listRowBackground(Color.clear)
            } else {
                ForEach(store.websiteBlockRules) { rule in
                    let matchedDevice = deviceByIP[rule.ipAddress]
                    HStack(spacing: CalixTheme.Spacing.md) {
                        Image(systemName: "hand.raised.slash.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(CalixTheme.Colors.critical)
                            .frame(width: 34, height: 34)
                            .background(
                                CalixTheme.Colors.critical.opacity(colorScheme == .dark ? 0.20 : 0.12),
                                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                            )

                        VStack(alignment: .leading, spacing: 3) {
                            Text(rule.websiteUrl)
                                .font(CalixTheme.Typography.cardTitle)
                                .foregroundStyle(CalixTheme.Colors.textPrimary)
                                .lineLimit(1)

                            if rule.appliesToAllDevices {
                                Text("All LAN Devices")
                                    .font(CalixTheme.Typography.badge)
                                    .foregroundStyle(CalixTheme.Colors.critical)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(
                                        CalixTheme.Colors.critical.opacity(colorScheme == .dark ? 0.18 : 0.10),
                                        in: Capsule()
                                    )
                            } else {
                                Text(matchedDevice != nil ? "\(matchedDevice!.displayName) · \(rule.ipAddress)" : rule.ipAddress)
                                    .font(CalixTheme.Typography.monoCaption)
                                    .foregroundStyle(CalixTheme.Colors.textSecondary)
                            }
                        }

                        Spacer()
                    }
                    .padding(.vertical, 2)
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            Haptics.medium()
                            Task {
                                await store.removeWebsiteBlock(rule)
                                if store.errorMessage == nil { Haptics.success() } else { Haptics.error() }
                            }
                        } label: {
                            Label("Unblock", systemImage: "trash")
                        }
                    }
                }
            }

            Button {
                Haptics.light()
                showAddWebsiteSheet = true
            } label: {
                Label("Add Website Block Rule", systemImage: "plus.circle.fill")
                    .fontWeight(.medium)
            }
        } header: {
            Text("Blocked Domains (\(store.websiteBlockRules.count))")
        } footer: {
            Text("Swipe left on a blocked website to remove it.")
        }
    }

    // MARK: - 2. Service Blocking Sections

    @ViewBuilder
    private var serviceBlockingSections: some View {
        Section {
            if store.serviceBlockAssociations.isEmpty {
                EmptyStateCard(
                    title: "No Active Service Blocks",
                    message: "Block outbound protocols like FTP, BitTorrent, gaming ports, or custom TCP/UDP ranges for specific devices.",
                    systemImage: "network.slash",
                    tint: CalixTheme.Colors.warning,
                    actionTitle: "Block a Service"
                ) {
                    showAddServiceSheet = true
                }
                .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                .listRowBackground(Color.clear)
            } else {
                ForEach(store.serviceBlockAssociations) { assoc in
                    let matchedDevice = deviceByIP[assoc.ipAddress]
                    let ruleDef = serviceRuleByName[assoc.serviceName.lowercased()]
                    HStack(spacing: CalixTheme.Spacing.md) {
                        Image(systemName: "shield.slash.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(CalixTheme.Colors.warning)
                            .frame(width: 34, height: 34)
                            .background(
                                CalixTheme.Colors.warning.opacity(colorScheme == .dark ? 0.20 : 0.12),
                                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                            )

                        VStack(alignment: .leading, spacing: 3) {
                            Text(assoc.serviceName)
                                .font(CalixTheme.Typography.cardTitle)
                                .foregroundStyle(CalixTheme.Colors.textPrimary)

                            Text(matchedDevice != nil ? "\(matchedDevice!.displayName) · \(assoc.ipAddress)" : assoc.ipAddress)
                                .font(CalixTheme.Typography.monoCaption)
                                .foregroundStyle(CalixTheme.Colors.textSecondary)

                            if let ports = ruleDef?.ports, !ports.isEmpty {
                                Text(ports.map { "\($0.protocolName) \($0.portRangeDisplay)" }.joined(separator: ", "))
                                    .font(CalixTheme.Typography.monoCaption)
                                    .foregroundStyle(CalixTheme.Colors.textTertiary)
                                    .lineLimit(1)
                            }
                        }

                        Spacer()
                    }
                    .padding(.vertical, 2)
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            Haptics.medium()
                            Task {
                                await store.removeServiceBlockAssociation(assoc)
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
                showAddServiceSheet = true
            } label: {
                Label("Block Service for Device", systemImage: "plus.circle.fill")
                    .fontWeight(.medium)
            }
        } header: {
            Text("Active Service Blocks (\(store.serviceBlockAssociations.count))")
        } footer: {
            Text("Swipe left to unblock a service association.")
        }

        Section {
            if store.serviceBlockRules.isEmpty {
                Text("No service catalog entries loaded yet.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(store.serviceBlockRules) { rule in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(rule.ruleName)
                                    .font(CalixTheme.Typography.cardTitle)
                                if rule.isCustom {
                                    Text("Custom")
                                        .font(CalixTheme.Typography.badge)
                                        .foregroundStyle(CalixTheme.Colors.accent)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(
                                            CalixTheme.Colors.accent.opacity(colorScheme == .dark ? 0.18 : 0.11),
                                            in: Capsule()
                                        )
                                }
                            }
                            if !rule.ports.isEmpty {
                                Text(rule.ports.map { "\($0.protocolName) \($0.portRangeDisplay)" }.joined(separator: " · "))
                                    .font(CalixTheme.Typography.monoCaption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                        }
                        Spacer()
                    }
                }
            }

            Button {
                Haptics.light()
                showCreateCustomServiceSheet = true
            } label: {
                Label("Create Custom Service Rule", systemImage: "slider.horizontal.3")
                    .fontWeight(.medium)
            }
        } header: {
            Text("Service Catalog (\(store.serviceBlockRules.count))")
        }
    }

    // MARK: - 3. Scheduled Access Sections

    @ViewBuilder
    private var scheduledAccessSections: some View {
        if store.isScheduleManagedByMobileApp {
            Section {
                HStack(alignment: .top, spacing: CalixTheme.Spacing.md) {
                    Image(systemName: "iphone.radiowaves.left.and.right")
                        .font(.title3)
                        .foregroundStyle(CalixTheme.Colors.warning)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Managed by ISP Mobile App")
                            .font(CalixTheme.Typography.cardTitle)
                        Text("Your gateway reports scheduleType = \"map\". Time-of-day schedules are currently controlled by the companion mobile cloud app and cannot be edited locally.")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
        }

        Section {
            if store.scheduleAccessRules.isEmpty {
                EmptyStateCard(
                    title: "No Access Schedules",
                    message: "Create bedtime or study-hour internet pauses for specific devices by day of week and time window.",
                    systemImage: "calendar.badge.clock",
                    tint: CalixTheme.Colors.bandEthernet,
                    actionTitle: store.isScheduleManagedByMobileApp ? nil : "Add Schedule"
                ) {
                    showAddScheduleSheet = true
                }
                .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                .listRowBackground(Color.clear)
            } else {
                ForEach(store.scheduleAccessRules) { rule in
                    let matched = deviceByMAC[rule.macAddress.lowercased()]
                    HStack(spacing: CalixTheme.Spacing.md) {
                        Image(systemName: matched?.iconType.systemImage ?? "clock.badge.xmark.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(CalixTheme.Colors.bandEthernet)
                            .frame(width: 36, height: 36)
                            .background(
                                CalixTheme.Colors.bandEthernet.opacity(colorScheme == .dark ? 0.20 : 0.12),
                                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                            )

                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(matched?.displayName ?? rule.macAddress.uppercased())
                                    .font(CalixTheme.Typography.cardTitle)
                                    .foregroundStyle(CalixTheme.Colors.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Text("\(Self.formatScheduleTime(rule.startTime)) – \(Self.formatScheduleTime(rule.endTime))")
                                    .font(CalixTheme.Typography.mono)
                                    .foregroundStyle(CalixTheme.Colors.bandEthernet)
                            }

                            HStack(spacing: 6) {
                                Text(Self.formatDaysLabel(rule.daysRaw))
                                    .font(CalixTheme.Typography.badge)
                                    .foregroundStyle(CalixTheme.Colors.accent)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(
                                        CalixTheme.Colors.accent.opacity(colorScheme == .dark ? 0.18 : 0.10),
                                        in: Capsule()
                                    )

                                Text(rule.macAddress.uppercased())
                                    .font(CalixTheme.Typography.monoCaption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .padding(.vertical, 3)
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        if !store.isScheduleManagedByMobileApp {
                            Button(role: .destructive) {
                                Haptics.medium()
                                Task {
                                    await store.removeScheduleAccessRule(rule)
                                    if store.errorMessage == nil { Haptics.success() } else { Haptics.error() }
                                }
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
            }

            if !store.isScheduleManagedByMobileApp {
                Button {
                    Haptics.light()
                    showAddScheduleSheet = true
                } label: {
                    Label("Add Access Schedule", systemImage: "plus.circle.fill")
                        .fontWeight(.medium)
                }
            }
        } header: {
            Text("Scheduled Access Rules (\(store.scheduleAccessRules.count))")
        } footer: {
            Text("Internet access is blocked for the selected device during the scheduled days and time window. Swipe left to remove.")
        }
    }

    // MARK: - Formatting Helpers

    private static func formatDaysLabel(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let bitmask = Int(trimmed) {
            return WeekdayMask(rawValue: bitmask).shortLabel
        }
        return trimmed.isEmpty ? "Custom Days" : trimmed
    }

    private static func formatScheduleTime(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let minutes = Int(trimmed) {
            return ScheduleAccessRule.formatMinutes(minutes)
        }
        return trimmed
    }
}

// MARK: - Add Website Block Sheet

private struct AddWebsiteBlockSheet: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var applyToAllDevices = true
    @State private var targetIP = ""
    @State private var website = ""

    private let quickDomains = [
        "youtube.com", "tiktok.com", "instagram.com",
        "reddit.com", "roblox.com", "twitch.tv"
    ]

    private var cleanedWebsite: String {
        var cleaned = website.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["https://", "http://"] {
            if cleaned.lowercased().hasPrefix(prefix) {
                cleaned = String(cleaned.dropFirst(prefix.count))
            }
        }
        while cleaned.hasSuffix("/") {
            cleaned.removeLast()
        }
        return cleaned
    }

    private var resolvedTargetIP: String {
        applyToAllDevices ? "0.0.0.0" : targetIP.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isValidTargetIP: Bool {
        if applyToAllDevices { return true }
        let parts = resolvedTargetIP.split(separator: ".")
        guard parts.count == 4 else { return false }
        return parts.allSatisfy { Int($0).map { (0...255).contains($0) } ?? false }
    }

    private var canSubmit: Bool {
        !cleanedWebsite.isEmpty && cleanedWebsite.contains(".") && isValidTargetIP
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Domain or URL (e.g. tiktok.com)", text: $website)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: CalixTheme.Spacing.xs) {
                            ForEach(quickDomains, id: \.self) { domain in
                                Button {
                                    Haptics.selection()
                                    website = domain
                                } label: {
                                    Text(domain)
                                        .font(CalixTheme.Typography.caption)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(
                                            website.caseInsensitiveCompare(domain) == .orderedSame
                                                ? CalixTheme.Colors.critical.opacity(0.22)
                                                : CalixTheme.Colors.cardSurfaceElevated,
                                            in: Capsule()
                                        )
                                        .foregroundStyle(
                                            website.caseInsensitiveCompare(domain) == .orderedSame
                                                ? CalixTheme.Colors.critical
                                                : CalixTheme.Colors.textPrimary
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                } header: {
                    Text("Website to Block")
                }

                Section {
                    Toggle("Apply to All LAN Devices", isOn: $applyToAllDevices)

                    if !applyToAllDevices {
                        TextField("Device IP (e.g. 192.168.1.25)", text: $targetIP)
                            .keyboardType(.decimalPad)
                            .font(CalixTheme.Typography.mono)
                    }
                } header: {
                    Text("Scope")
                }

                if !applyToAllDevices && !store.devices.isEmpty {
                    Section("Pick a Device") {
                        ForEach(store.devices) { device in
                            Button {
                                Haptics.selection()
                                targetIP = device.ipAddress
                            } label: {
                                HStack {
                                    Image(systemName: device.iconType.systemImage)
                                        .foregroundStyle(device.isOnline ? CalixTheme.Colors.accent : .secondary)
                                        .frame(width: 24)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(device.displayName)
                                            .foregroundStyle(CalixTheme.Colors.textPrimary)
                                        Text(device.ipAddress)
                                            .font(CalixTheme.Typography.monoCaption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if targetIP == device.ipAddress {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(CalixTheme.Colors.accent)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .navigationTitle("Block Website")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Block") {
                        Haptics.medium()
                        Task {
                            await store.addWebsiteBlock(ipAddress: resolvedTargetIP, website: cleanedWebsite)
                            if store.errorMessage == nil {
                                Haptics.success()
                                dismiss()
                            } else {
                                Haptics.error()
                            }
                        }
                    }
                    .fontWeight(.semibold)
                    .disabled(store.isBusy || !canSubmit)
                }
            }
        }
    }
}

// MARK: - Add Service Block Association Sheet

private struct AddServiceBlockSheet: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let onCreateCustomService: () -> Void

    @State private var selectedServiceName = ""
    @State private var targetIP = ""

    private var isValidIP: Bool {
        let parts = targetIP.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ".")
        guard parts.count == 4 else { return false }
        return parts.allSatisfy { Int($0).map { (0...255).contains($0) } ?? false }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if store.serviceBlockRules.isEmpty {
                        Text("No services loaded. Create a custom rule below or pull to refresh.")
                            .foregroundStyle(.secondary)
                    } else {
                        Picker("Service", selection: $selectedServiceName) {
                            ForEach(store.serviceBlockRules) { rule in
                                Text(rule.ruleName).tag(rule.ruleName)
                            }
                        }

                        if let chosen = store.serviceBlockRules.first(where: { $0.ruleName == selectedServiceName }),
                           !chosen.ports.isEmpty {
                            Text("Ports: \(chosen.ports.map { "\($0.protocolName) \($0.portRangeDisplay)" }.joined(separator: ", "))")
                                .font(CalixTheme.Typography.monoCaption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Button {
                        Haptics.light()
                        onCreateCustomService()
                    } label: {
                        Label("Define New Custom Service…", systemImage: "plus.square.on.square")
                    }
                } header: {
                    Text("Service to Block")
                }

                Section {
                    TextField("Device IPv4 (e.g. 192.168.1.25)", text: $targetIP)
                        .keyboardType(.decimalPad)
                        .font(CalixTheme.Typography.mono)
                } header: {
                    Text("Target Device IP")
                }

                if !store.devices.isEmpty {
                    Section("Pick a Device") {
                        ForEach(store.devices) { device in
                            Button {
                                Haptics.selection()
                                targetIP = device.ipAddress
                            } label: {
                                HStack {
                                    Image(systemName: device.iconType.systemImage)
                                        .foregroundStyle(device.isOnline ? CalixTheme.Colors.accent : .secondary)
                                        .frame(width: 24)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(device.displayName)
                                            .foregroundStyle(CalixTheme.Colors.textPrimary)
                                        Text(device.ipAddress)
                                            .font(CalixTheme.Typography.monoCaption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if targetIP == device.ipAddress {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(CalixTheme.Colors.accent)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .navigationTitle("Block Service")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                if selectedServiceName.isEmpty, let first = store.serviceBlockRules.first?.ruleName {
                    selectedServiceName = first
                }
                if targetIP.isEmpty, let firstDev = store.devices.first(where: \.isOnline) ?? store.devices.first {
                    targetIP = firstDev.ipAddress
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Block") {
                        let ip = targetIP.trimmingCharacters(in: .whitespacesAndNewlines)
                        Haptics.medium()
                        Task {
                            await store.addServiceBlockAssociation(ipAddress: ip, ruleName: selectedServiceName)
                            if store.errorMessage == nil {
                                Haptics.success()
                                dismiss()
                            } else {
                                Haptics.error()
                            }
                        }
                    }
                    .fontWeight(.semibold)
                    .disabled(store.isBusy || selectedServiceName.isEmpty || !isValidIP)
                }
            }
        }
    }
}

// MARK: - Create Custom Service Rule Sheet

private struct CreateCustomServiceRuleSheet: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var ruleName = ""
    @State private var protocolName = "TCP/UDP"
    @State private var portStartText = ""
    @State private var portEndText = ""

    private var parsedStart: Int? {
        guard let v = Int(portStartText.trimmingCharacters(in: .whitespacesAndNewlines)),
              (1...65535).contains(v) else { return nil }
        return v
    }

    private var parsedEnd: Int? {
        let trimmed = portEndText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return parsedStart }
        guard let v = Int(trimmed), (1...65535).contains(v) else { return nil }
        return v
    }

    private var isValid: Bool {
        let name = ruleName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let s = parsedStart, let e = parsedEnd else { return false }
        return e >= s
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Custom Service Definition") {
                    TextField("Rule Name (e.g. RobloxGame)", text: $ruleName)
                        .autocorrectionDisabled()

                    Picker("Protocol", selection: $protocolName) {
                        Text("TCP/UDP").tag("TCP/UDP")
                        Text("TCP").tag("TCP")
                        Text("UDP").tag("UDP")
                    }
                    .pickerStyle(.segmented)

                    TextField("Start Port (1–65535)", text: $portStartText)
                        .keyboardType(.numberPad)
                        .font(CalixTheme.Typography.mono)

                    TextField("End Port (optional for single port)", text: $portEndText)
                        .keyboardType(.numberPad)
                        .font(CalixTheme.Typography.mono)
                }
            }
            .navigationTitle("Custom Service")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        guard let start = parsedStart, let end = parsedEnd else { return }
                        Haptics.medium()
                        Task {
                            await store.createCustomServiceBlockRule(
                                ruleName: ruleName.trimmingCharacters(in: .whitespacesAndNewlines),
                                protocolName: protocolName,
                                portStart: start,
                                portEnd: end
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
                    .disabled(store.isBusy || !isValid)
                }
            }
        }
    }
}

// MARK: - Add Scheduled Access Sheet (Interactive Mon-Sun Chips + Start/End Time Pickers)

private struct AddScheduleAccessSheet: View {
    private struct DayChipItem: Identifiable, Sendable {
        let mask: WeekdayMask
        let short: String
        let full: String
        var id: Int { mask.rawValue }
    }

    @Environment(RouterStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var macAddress = ""
    @State private var selectedDays: WeekdayMask = .weekdays
    @State private var startDate: Date = Self.dateFor(hour: 21, minute: 0)
    @State private var endDate: Date = Self.dateFor(hour: 23, minute: 45)
    @State private var untilMidnight = false

    private let dayItems: [DayChipItem] = [
        DayChipItem(mask: .monday, short: "M", full: "Mon"),
        DayChipItem(mask: .tuesday, short: "T", full: "Tue"),
        DayChipItem(mask: .wednesday, short: "W", full: "Wed"),
        DayChipItem(mask: .thursday, short: "T", full: "Thu"),
        DayChipItem(mask: .friday, short: "F", full: "Fri"),
        DayChipItem(mask: .saturday, short: "S", full: "Sat"),
        DayChipItem(mask: .sunday, short: "S", full: "Sun")
    ]

    /// Calix `detail_access.tod` requires 15-minute increments (`0..1425` start, `15..1440` end).
    private var startMinuteSnapped: Int {
        let raw = Self.minutesSinceMidnight(from: startDate)
        return min(1425, (raw / 15) * 15)
    }

    private var endMinuteSnapped: Int {
        if untilMidnight { return 1440 }
        let raw = Self.minutesSinceMidnight(from: endDate)
        let rounded = ((raw + 7) / 15) * 15
        return min(1440, max(15, rounded))
    }

    private var isTimeRangeValid: Bool {
        endMinuteSnapped > startMinuteSnapped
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

    private var canSubmit: Bool {
        normalizedMAC != nil && !selectedDays.isEmpty && isTimeRangeValid
    }

    var body: some View {
        NavigationStack {
            Form {
                // Interactive Mon-Sun Day Chips
                Section {
                    VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                        HStack(spacing: CalixTheme.Spacing.xs) {
                            ForEach(dayItems) { item in
                                let isSelected = selectedDays.contains(item.mask)
                                Button {
                                    Haptics.selection()
                                    if isSelected {
                                        selectedDays.remove(item.mask)
                                    } else {
                                        selectedDays.insert(item.mask)
                                    }
                                } label: {
                                    VStack(spacing: 2) {
                                        Text(item.short)
                                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                                        Text(item.full)
                                            .font(.system(size: 9, weight: .medium))
                                    }
                                    .foregroundStyle(isSelected ? .white : CalixTheme.Colors.textPrimary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(
                                        isSelected
                                            ? CalixTheme.Colors.bandEthernet
                                            : CalixTheme.Colors.cardSurfaceElevated,
                                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    )
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(item.full)
                                .accessibilityAddTraits(isSelected ? .isSelected : [])
                            }
                        }

                        // Quick Day Presets
                        HStack(spacing: CalixTheme.Spacing.sm) {
                            presetChip("Every Day", mask: .allDays)
                            presetChip("Weekdays", mask: .weekdays)
                            presetChip("Weekends", mask: .weekend)
                        }
                    }
                    .padding(.vertical, 4)
                } header: {
                    HStack {
                        Text("Days of Week")
                        Spacer()
                        Text(selectedDays.shortLabel)
                            .font(.caption)
                            .foregroundStyle(CalixTheme.Colors.bandEthernet)
                            .textCase(nil)
                    }
                }

                // Start & End Time Pickers
                Section {
                    DatePicker("Block Starts", selection: $startDate, displayedComponents: .hourAndMinute)

                    Toggle("Until Midnight (24:00)", isOn: $untilMidnight)
                        .tint(CalixTheme.Colors.bandEthernet)
                        .onChange(of: untilMidnight) { _, _ in
                            Haptics.selection()
                        }

                    if !untilMidnight {
                        DatePicker("Block Ends", selection: $endDate, displayedComponents: .hourAndMinute)
                    }

                    HStack {
                        Label("Effective Window", systemImage: "clock.fill")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(ScheduleAccessRule.formatMinutes(startMinuteSnapped)) – \(ScheduleAccessRule.formatMinutes(endMinuteSnapped))")
                            .font(CalixTheme.Typography.mono)
                            .foregroundStyle(isTimeRangeValid ? CalixTheme.Colors.bandEthernet : CalixTheme.Colors.critical)
                    }
                } header: {
                    Text("Blocked Time Window")
                } footer: {
                    Text(isTimeRangeValid
                         ? "Times snap to the gateway's 15-minute schedule intervals."
                         : "End time must be later than start time on the same day.")
                        .foregroundStyle(isTimeRangeValid ? Color.secondary : CalixTheme.Colors.critical)
                }

                // Target Device / MAC
                Section("Target Device MAC") {
                    TextField("MAC Address (aa:bb:cc:dd:ee:ff)", text: $macAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(CalixTheme.Typography.mono)
                }

                if !store.devices.isEmpty {
                    Section("Pick a Device") {
                        ForEach(store.devices) { device in
                            Button {
                                Haptics.selection()
                                macAddress = device.macAddress.lowercased()
                            } label: {
                                HStack(spacing: CalixTheme.Spacing.md) {
                                    Image(systemName: device.iconType.systemImage)
                                        .foregroundStyle(device.isOnline ? CalixTheme.Colors.accent : .secondary)
                                        .frame(width: 24)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(device.displayName)
                                            .foregroundStyle(CalixTheme.Colors.textPrimary)
                                        Text("\(device.ipAddress) · \(device.macAddress.uppercased())")
                                            .font(CalixTheme.Typography.monoCaption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if macAddress.caseInsensitiveCompare(device.macAddress) == .orderedSame {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(CalixTheme.Colors.bandEthernet)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .navigationTitle("Add Access Schedule")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        guard let mac = normalizedMAC else { return }
                        Haptics.medium()
                        Task {
                            await store.addScheduleAccessRule(
                                mac: mac,
                                days: selectedDays,
                                startMinute: startMinuteSnapped,
                                endMinute: endMinuteSnapped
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
                    .disabled(store.isBusy || !canSubmit)
                }
            }
        }
    }

    private func presetChip(_ title: String, mask: WeekdayMask) -> some View {
        let active = selectedDays == mask
        return Button {
            Haptics.selection()
            selectedDays = mask
        } label: {
            Text(title)
                .font(CalixTheme.Typography.caption)
                .foregroundStyle(active ? CalixTheme.Colors.bandEthernet : CalixTheme.Colors.textSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    active
                        ? CalixTheme.Colors.bandEthernet.opacity(colorScheme == .dark ? 0.24 : 0.14)
                        : CalixTheme.Colors.cardSurfaceElevated,
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
    }

    private static func dateFor(hour: Int, minute: Int) -> Date {
        var comps = Calendar.current.dateComponents([.year, .month, .day], from: .now)
        comps.hour = hour
        comps.minute = minute
        return Calendar.current.date(from: comps) ?? .now
    }

    private static func minutesSinceMidnight(from date: Date) -> Int {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
    }
}
