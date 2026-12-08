import Foundation

extension RouterStore {

    // MARK: - Wi-Fi Mutations

    func saveRadio(band: WiFiBand, status: RadioStatus) async {
        let ok = await performMutation(successMessage: "\(band.title) radio settings saved.") {
            try await client.saveRadioSetup(band: band, status: status)
        }
        if ok {
            await refreshWiFi(band: band)
            await refreshDashboard()
        }
    }

    func saveAdvancedRadio(_ settings: AdvancedRadioSettings) async {
        let ok = await performMutation(successMessage: "Advanced radio settings updated.") {
            try await client.saveAdvancedRadioSettings(settings)
        }
        if ok {
            await refreshWiFiExtras()
        }
    }

    func saveSSIDConfig(_ config: SSIDConfig) async {
        let ok = await performMutation(successMessage: "\(config.name) SSID settings saved.") {
            try await client.saveSSIDConfig(config)
        }
        if ok {
            await refreshWiFi(band: config.band)
            await refreshDashboard()
        }
    }

    /// Convenience one-tap toggle for Guest Wi-Fi on a given band (or both bands).
    func setGuestWiFiEnabled(_ enabled: Bool, band: WiFiBand? = nil) async {
        let targets: [SSIDConfig]
        if let band {
            let list = band == .band24 ? ssidConfigs24 : ssidConfigs5
            targets = list.filter(\.isGuest)
        } else {
            targets = guestSSIDs
        }
        guard !targets.isEmpty else {
            errorMessage = "Guest SSID configuration not loaded yet."
            return
        }

        let ok = await performMutation(successMessage: enabled ? "Guest Wi-Fi enabled." : "Guest Wi-Fi disabled.") {
            for var guest in targets {
                guest.isEnabled = enabled
                if enabled {
                    guest.isBroadcastEnabled = true
                    guest.isClientIsolationEnabled = true
                    guest.isSeparateGuestSubnetEnabled = true
                }
                try await client.saveSSIDConfig(guest)
            }
        }
        if ok {
            await refreshWiFi(band: .band24)
            await refreshWiFi(band: .band5)
            await refreshDashboard()
        }
    }

    func saveSecurity(band: WiFiBand, entry: WirelessSecurityEntry) async {
        let ok = await performMutation(successMessage: "\(entry.name) security updated.") {
            try await client.saveSecurity(entry: entry)
        }
        if ok {
            await refreshWiFi(band: band)
            await refreshDashboard()
        }
    }

    func saveWMM(band: WiFiBand, config: WMMConfig) async {
        let ok = await performMutation(successMessage: "WMM settings updated.") {
            try await client.saveWMM(band: band, config: config)
        }
        if ok {
            await refreshWiFi(band: band)
        }
    }

    func setWPSEnabled(_ enabled: Bool) async {
        let ok = await performMutation(successMessage: enabled ? "WPS enabled." : "WPS disabled.") {
            try await client.setWPSEnabled(enabled)
        }
        if ok {
            wpsEnabled = enabled
            await refreshWiFiExtras()
            await refreshDashboard()
        }
    }

    func startWPSSession() async {
        isWPSActive = true
        wpsSessionStatus = .idleOrInProgress
        errorMessage = nil
        do {
            try await client.startWPS()
            showToast("WPS Push-Button active (2-minute window)...")
            for _ in 0..<24 {
                try await Task.sleep(for: .seconds(5))
                let status = try await client.checkWPSStatus()
                wpsSessionStatus = status
                if status == .attached {
                    showToast("Wireless device connected via WPS!")
                    await refreshDevices()
                    break
                } else if status == .failedOrTimeout || status == .overlapError {
                    break
                }
            }
        } catch {
            errorMessage = error.localizedDescription
            wpsSessionStatus = .failedOrTimeout
        }
        isWPSActive = false
    }

    func saveMACFilter(
        band: WiFiBand,
        instanceIndex: Int,
        enabled: Bool,
        mode: MACFilterMode,
        macAddresses: [String]
    ) async {
        let ok = await performMutation(successMessage: "MAC authentication filter updated.") {
            try await client.saveMACFilter(
                instanceIndex: instanceIndex,
                enabled: enabled,
                mode: mode,
                macAddresses: macAddresses
            )
        }
        if ok {
            await refreshWiFi(band: band)
            await refreshDashboard()
        }
    }

    // MARK: - Devices & Access Control Mutations

    func renameDevice(_ device: RouterDevice, newName: String, icon: DeviceIconType) async {
        let ok = await performMutation(successMessage: "Device updated.") {
            try await client.updateDevice(
                ip: device.ipAddress,
                mac: device.macAddress,
                newName: newName,
                iconIndex: icon.rawValue
            )
        }
        if ok {
            await refreshDevices()
        }
    }

    func addDHCPReservation(mac: String, ip: String) async {
        let ok = await performMutation(successMessage: "Static IP \(ip) reserved.") {
            try await client.addDHCPReservation(mac: mac, ip: ip)
        }
        if ok {
            await refreshDevices()
        }
    }

    func removeDHCPReservation(_ lease: StaticLease) async {
        let ok = await performMutation(successMessage: "Reservation for \(lease.ip) removed.") {
            try await client.removeDHCPReservation(mac: lease.mac)
        }
        if ok {
            await refreshDevices()
        }
    }

    func addWebsiteBlock(ipAddress: String = "0.0.0.0", website: String) async {
        let ok = await performMutation(successMessage: "Blocked \(website).") {
            try await client.addWebsiteBlockRule(ipAddress: ipAddress, website: website)
        }
        if ok {
            await refreshAccessControls()
        }
    }

    func removeWebsiteBlock(_ rule: WebsiteBlockRule) async {
        let ok = await performMutation(successMessage: "Unblocked \(rule.websiteUrl).") {
            try await client.removeWebsiteBlockRule(ipAddress: rule.ipAddress, website: rule.websiteUrl)
        }
        if ok {
            await refreshAccessControls()
        }
    }

    func addServiceBlockAssociation(ipAddress: String, ruleName: String) async {
        let ok = await performMutation(successMessage: "Blocked \(ruleName) for \(ipAddress).") {
            try await client.addServiceBlockAssociation(ipAddress: ipAddress, ruleName: ruleName)
        }
        if ok {
            await refreshAccessControls()
        }
    }

    func removeServiceBlockAssociation(_ association: ServiceBlockAssociation) async {
        let ok = await performMutation(successMessage: "Removed \(association.serviceName) block.") {
            try await client.removeServiceBlockAssociation(
                ipAddress: association.ipAddress,
                ruleName: association.serviceName
            )
        }
        if ok {
            await refreshAccessControls()
        }
    }

    func createCustomServiceBlockRule(
        ruleName: String,
        protocolName: String,
        portStart: Int,
        portEnd: Int
    ) async {
        let ok = await performMutation(successMessage: "Custom service rule \(ruleName) added.") {
            try await client.createCustomServiceBlockRule(
                ruleName: ruleName,
                protocolName: protocolName,
                portStart: portStart,
                portEnd: portEnd
            )
        }
        if ok {
            await refreshAccessControls()
        }
    }

    func addScheduleAccessRule(
        mac: String,
        days: WeekdayMask,
        startMinute: Int,
        endMinute: Int
    ) async {
        let ok = await performMutation(successMessage: "Access schedule rule added.") {
            try await client.addScheduleAccessRule(
                mac: mac,
                daysMask: days,
                startMinute: startMinute,
                endMinute: endMinute
            )
        }
        if ok {
            await refreshAccessControls()
        }
    }

    func removeScheduleAccessRule(_ rule: ScheduleAccessRule) async {
        let ok = await performMutation(successMessage: "Access schedule rule removed.") {
            try await client.removeScheduleAccessRule(id: rule.id)
        }
        if ok {
            await refreshAccessControls()
        }
    }

    // MARK: - Network, Routing & QoS Mutations

    func saveDHCP(_ settings: DHCPSettings) async {
        let prevIP = dhcpSettings?.ethIpAddress
        let prevMask = dhcpSettings?.ethSubnetMask
        let ok = await performMutation(successMessage: "DHCP & DNS settings saved.") {
            try await client.saveDHCPSettings(settings, previousIP: prevIP, previousMask: prevMask)
        }
        if ok {
            await refreshNetwork()
        }
    }

    func applyDNSPreset(_ preset: DNSPreset) async {
        guard var settings = dhcpSettings else {
            errorMessage = "DHCP settings not loaded yet."
            return
        }
        settings.dnsType = "custom"
        settings.dhcpPrimaryDNS = preset.primary
        settings.dhcpSecondaryDNS = preset.secondary
        await saveDHCP(settings)
    }

    func saveLANIPv6(_ setting: LANIPv6Setting) async {
        let ok = await performMutation(successMessage: "LAN IPv6 settings saved.") {
            try await client.saveLANIPv6(setting)
        }
        if ok {
            await refreshNetwork()
        }
    }

    func addDNSHostMapping(hostName: String, ip: String) async {
        let ok = await performMutation(successMessage: "Mapped \(hostName) → \(ip).") {
            try await client.addDNSHostMapping(hostName: hostName, ip: ip)
        }
        if ok {
            await refreshNetwork()
        }
    }

    func removeDNSHostMapping(_ mapping: DNSHostMapping) async {
        let ok = await performMutation(successMessage: "Removed \(mapping.dns).") {
            try await client.removeDNSHostMapping(hostName: mapping.dns, ip: mapping.ip)
        }
        if ok {
            await refreshNetwork()
        }
    }

    func saveDynamicDNS(_ config: DynamicDNSConfig) async {
        let ok = await performMutation(successMessage: config.enabled ? "Dynamic DNS enabled." : "Dynamic DNS disabled.") {
            try await client.saveDynamicDNS(config)
        }
        if ok {
            await refreshNetwork()
        }
    }

    func addStaticRoute(destination: String, subnetMask: String, gateway: String) async {
        let ok = await performMutation(successMessage: "Static route added.") {
            try await client.addStaticRoute(destination: destination, subnetMask: subnetMask, gateway: gateway)
        }
        if ok {
            await refreshNetwork()
        }
    }

    func removeStaticRoute(_ route: StaticRouteEntry) async {
        let ok = await performMutation(successMessage: "Static route removed.") {
            try await client.removeStaticRoute(route)
        }
        if ok {
            await refreshNetwork()
        }
    }

    func setQoSEnabled(_ enabled: Bool) async {
        let ok = await performMutation(successMessage: enabled ? "QoS engine enabled." : "QoS engine disabled.") {
            try await client.setQoSEnabled(enabled)
        }
        if ok {
            qosEnabled = enabled
            await refreshNetwork()
        }
    }

    func addQoSRule(_ rule: QoSRule) async {
        let ok = await performMutation(successMessage: "QoS rule \(rule.ruleName) added.") {
            try await client.addQoSRule(rule)
        }
        if ok {
            await refreshNetwork()
        }
    }

    func removeQoSRule(_ rule: QoSRule) async {
        let ok = await performMutation(successMessage: "QoS rule \(rule.ruleName) removed.") {
            try await client.removeQoSRule(ruleName: rule.ruleName)
        }
        if ok {
            await refreshNetwork()
        }
    }

    func addIPTVDNSSuffix(_ suffix: String) async {
        let ok = await performMutation(successMessage: "IPTV DNS suffix added.") {
            try await client.addIPTVDNSSuffix(suffix)
        }
        if ok {
            await refreshNetwork()
        }
    }

    func removeIPTVDNSSuffix(_ item: IPTVDNSSuffix) async {
        let ok = await performMutation(successMessage: "IPTV DNS suffix removed.") {
            try await client.removeIPTVDNSSuffix(item.urlname)
        }
        if ok {
            await refreshNetwork()
        }
    }

    // MARK: - Security & NAT Mutations

    func addPortForwardRule(_ rule: PortForwardRule) async {
        let ok = await performMutation(successMessage: "Port forward rule added.") {
            try await client.addPortForwardRule(rule)
        }
        if ok {
            await refreshSecurity()
        }
    }

    func removePortForwardRule(_ rule: PortForwardRule) async {
        let ok = await performMutation(successMessage: "Port forward rule removed.") {
            try await client.removePortForwardRule(rule)
        }
        if ok {
            await refreshSecurity()
        }
    }

    func setDMZHost(ip: String) async {
        let ok = await performMutation(successMessage: "DMZ host set to \(ip).") {
            if dmzConfig.isEnabled && !dmzConfig.hostIP.isEmpty {
                try await client.removeDMZHost(ip: dmzConfig.hostIP)
            }
            try await client.setDMZHost(ip: ip)
        }
        if ok {
            await refreshSecurity()
        }
    }

    func disableDMZHost() async {
        guard dmzConfig.isEnabled, !dmzConfig.hostIP.isEmpty else { return }
        let ok = await performMutation(successMessage: "DMZ hosting disabled.") {
            try await client.removeDMZHost(ip: dmzConfig.hostIP)
        }
        if ok {
            await refreshSecurity()
        }
    }

    func setUPnP(enabled: Bool, natTraversalEnabled: Bool) async {
        let ok = await performMutation(successMessage: enabled ? "UPnP enabled." : "UPnP disabled.") {
            try await client.setUPnP(enabled: enabled, natTraversalEnabled: natTraversalEnabled)
        }
        if ok {
            await refreshSecurity()
        }
    }

    func removeUPnPMapping(_ mapping: UPnPMapping) async {
        let ok = await performMutation(successMessage: "UPnP port mapping removed.") {
            try await client.removeUPnPMapping(mapping)
        }
        if ok {
            await refreshSecurity()
        }
    }

    func saveFirewallConfig(_ config: FirewallConfig) async {
        let ok = await performMutation(successMessage: "Firewall set to \(config.level.rawValue).") {
            try await client.saveFirewallConfig(config)
        }
        if ok {
            firewallConfig = config
            await refreshSecurity()
        }
    }

    func setARPSpoofEnabled(_ enabled: Bool) async {
        let ok = await performMutation(
            successMessage: enabled ? "ARP Spoof Protection enabled." : "ARP Spoof Protection disabled."
        ) {
            try await client.setARPSpoofEnabled(enabled)
        }
        if ok {
            arpSpoofConfig = ARPSpoofConfig(enabled: enabled ? 1 : 0)
            await refreshSecurity()
        }
    }

    func setRemoteGUIEnabled(_ enabled: Bool) async {
        let ok = await performMutation(
            successMessage: enabled ? "Remote GUI enabled." : "Remote GUI disabled."
        ) {
            try await client.setRemoteGUIEnabled(enabled)
        }
        if ok {
            await refreshSecurity()
        }
    }

    func updateAdminCredentials(required: Bool, username: String, password: String) async {
        let ok = await performMutation(successMessage: "Admin credentials updated.") {
            try await client.updateAdminCredentials(required: required, username: username, password: password)
        }
        if ok {
            await refreshSecurity()
        }
    }

    func setReadOnlySubscriberMode(_ enabled: Bool) async {
        let ok = await performMutation(
            successMessage: enabled ? "Subscriber GUI locked to read-only." : "Subscriber read-only mode disabled."
        ) {
            try await client.setReadOnlySubscriberMode(enabled)
        }
        if ok {
            await refreshSecurity()
        }
    }

    func addApplicationForwardAssociation(ipAddress: String, ruleName: String) async {
        let ok = await performMutation(successMessage: "Application forward \(ruleName) added.") {
            try await client.addApplicationForwardAssociation(ipAddress: ipAddress, ruleName: ruleName)
        }
        if ok {
            await refreshSecurity()
        }
    }

    func removeApplicationForwardAssociation(_ association: ApplicationForwardAssociation) async {
        let ok = await performMutation(successMessage: "Removed \(association.ruleName) forwarding.") {
            try await client.removeApplicationForwardAssociation(
                ipAddress: association.ipAddress,
                ruleName: association.ruleName
            )
        }
        if ok {
            await refreshSecurity()
        }
    }

    func reconnectWAN(connectionID: String) async {
        let ok = await performMutation(successMessage: "WAN reconnect requested.") {
            try await client.reconnectWAN(connectionID: connectionID)
        }
        if ok {
            await refreshDashboard()
        }
    }

    func exportSystemLog() async -> RouterExportFile? {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            let data = try await client.exportSystemLogData()
            return RouterExportFile(data: data, filename: "calix-syslog.conf")
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func exportIGMPLog() async -> RouterExportFile? {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            let data = try await client.exportIGMPLogData()
            return RouterExportFile(data: data, filename: "calix-igmp-log.conf")
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    // MARK: - Power-User Tools, Diagnostics, Logs & Config Backup

    func setLEDStealthMode(_ mode: LEDStealthMode) async {
        var updated = ledSuppression ?? LEDSuppressionConfig(mode: mode, individualLEDs: [:])
        updated.mode = mode
        let ok = await performMutation(successMessage: mode == .stealthAllOff ? "LED Stealth Mode active." : "LED mode updated.") {
            let result = try await client.saveLEDSuppression(updated)
            ledSuppression = result
        }
        if !ok {
            await refreshSystemExtras()
        }
    }

    func saveLEDSuppression(_ config: LEDSuppressionConfig) async {
        _ = await performMutation(successMessage: "LED settings saved.") {
            let result = try await client.saveLEDSuppression(config)
            ledSuppression = result
        }
    }

    func saveSTPConfig(_ config: STPConfig) async {
        let ok = await performMutation(successMessage: "STP settings saved.") {
            try await client.saveSTPConfig(config)
        }
        if ok {
            stpConfig = config
        }
    }

    func saveALGConfig(_ config: ALGConfig) async {
        let ok = await performMutation(successMessage: "ALG settings saved.") {
            try await client.saveALGConfig(config)
        }
        if ok {
            algConfig = config
        }
    }

    func saveIGMPConfig(_ config: IGMPConfig) async {
        let ok = await performMutation(successMessage: "IGMP / Multicast settings saved.") {
            try await client.saveIGMPConfig(config)
        }
        if ok {
            igmpConfig = config
        }
    }

    func clearIGMPStats() async {
        let ok = await performMutation(successMessage: "Multicast counters cleared.") {
            try await client.clearIGMPStats()
        }
        if ok {
            igmpStats = try? await client.fetchIGMPStats()
        }
    }

    func clearIGMPLogs() async {
        let ok = await performMutation(successMessage: "IGMP event log cleared.") {
            try await client.clearIGMPLogs()
        }
        if ok {
            igmpLogs = []
        }
    }

    func setTimezone(name: String, offsetSeconds: Int, daylightSaving: Bool) async {
        let ok = await performMutation(successMessage: "Timezone updated to \(name).") {
            try await client.setTimezone(name: name, offsetSeconds: offsetSeconds, daylightSaving: daylightSaving)
        }
        if ok {
            await refreshSystemExtras()
        }
    }

    func setSystemLogSaveOnReboot(_ save: Bool) async {
        let ok = await performMutation(successMessage: save ? "System logs will persist across reboots." : "System logs will clear on reboot.") {
            try await client.setSystemLogSaveOnReboot(save)
        }
        if ok {
            systemLogs = try? await client.fetchSystemLogs()
        }
    }

    func clearFirewallLogs() async {
        let ok = await performMutation(successMessage: "Firewall log cleared.") {
            try await client.clearFirewallLogs()
        }
        if ok {
            firewallLogs = []
        }
    }

    func setWebActivityLoggingEnabled(_ enabled: Bool) async {
        let ok = await performMutation(
            successMessage: enabled ? "Web activity logging enabled." : "Web activity logging disabled."
        ) {
            try await client.setWebActivityLoggingEnabled(enabled)
        }
        if ok {
            webActivityLogs = try? await client.fetchWebActivityLogs()
        }
    }

    /// Exports the live Calix configuration backup (`GET /backupsettings.conf`) as a `RouterExportFile` for iOS `ShareLink`.
    @discardableResult
    func exportConfigBackup() async -> RouterExportFile? {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            let data = try await client.exportConfigBackup()
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd-HHmm"
            let model = (systemIdentity?.model ?? "844G-1").replacingOccurrences(of: " ", with: "_")
            let filename = "calix-\(model)-backup-\(formatter.string(from: Date())).conf"
            let exportFile = RouterExportFile(data: data, filename: filename)
            lastConfigBackup = exportFile
            showToast("Config backup ready (\(ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file))).")
            return exportFile
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    // MARK: - Diagnostics: Ping & Traceroute

    func runPing(host target: String, version: String = "ipv4", packetSize: Int = 32) async {
        isPinging = true
        pingResult = nil
        pingOutput = "Starting ping to \(target)..."
        defer { isPinging = false }

        do {
            _ = try await client.startPingTest(host: target, version: version, packetSize: packetSize)
            for _ in 0..<12 {
                try await Task.sleep(for: .seconds(1))
                let result = try await client.fetchPingTestStatus()
                pingResult = result
                let formatted = result.formattedOutput
                if !formatted.isEmpty {
                    pingOutput = formatted
                }
                if result.isComplete {
                    break
                }
            }
        } catch {
            pingOutput = "Ping error: \(error.localizedDescription)"
        }
    }

    func runTraceroute(
        host target: String,
        mode: TracerouteMode = .icmp,
        reverseDNS: Bool = true,
        version: String = "ipv4"
    ) async {
        isTracingRoute = true
        tracerouteResult = nil
        tracerouteOutput = "Tracing route to \(target)..."
        defer { isTracingRoute = false }

        do {
            try await client.startTraceroute(host: target, mode: mode, reverseDNS: reverseDNS, version: version)
            for _ in 0..<25 {
                try await Task.sleep(for: .seconds(1))
                let result = try await client.fetchTracerouteStatus()
                tracerouteResult = result
                let formatted = result.formattedOutput
                if !formatted.isEmpty {
                    tracerouteOutput = formatted
                }
                if !result.isRunning {
                    break
                }
            }
        } catch {
            tracerouteOutput = "Traceroute error: \(error.localizedDescription)"
        }
    }

    func cancelTraceroute() async {
        do {
            try await client.cancelTraceroute()
            isTracingRoute = false
            showToast("Traceroute cancelled.")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Power Control (Explicit User Confirmation Required in UI)

    func rebootRouter() async {
        _ = await performMutation(successMessage: "Reboot command sent. Gateway will restart in ~60–90s.") {
            try await client.rebootGateway()
        }
    }
}
