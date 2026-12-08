import Foundation

extension CalixRouterClient {

    // MARK: - Security Overview Summary

    func fetchSecurityOverview() async throws -> SecurityOverviewStatus {
        let values = try await fetchCGIParameters(
            ejGetVal: ["fwLevel", "enblUpnp"],
            ejGetOtherVal: ["appForwardTable", "PortForwarding", "dmzHost", "sysInfo.enblNat", "currUpnpRule"]
        )
        let dmz = Self.parseDMZHost(values["dmzHost"] ?? "")
        let upnpMappings = Self.parseUPnPRules(values["currUpnpRule"] ?? "")
        let pfCount = (values["PortForwarding"] ?? "").split(separator: "|").filter { !$0.isEmpty }.count
        let appCount = (values["appForwardTable"] ?? "").split(separator: "|").filter { !$0.isEmpty }.count
        return SecurityOverviewStatus(
            firewallLevel: FirewallLevel(rawValue: values["fwLevel"] ?? "Basic") ?? .basic,
            isNATEnabled: values["sysInfo.enblNat"] == "1",
            isUPnPEnabled: values["enblUpnp"] == "1",
            dmz: dmz,
            activeUPnPMappings: upnpMappings,
            portForwardSummaryCount: pfCount,
            appForwardSummaryCount: appCount
        )
    }

    // MARK: - Port Forwarding

    func fetchPortForwardRules() async throws -> [PortForwardRule] {
        let raw = try await postText("portForwardingAssociations.cmd", params: ["action": "readall"])
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return trimmed.split(separator: "|").compactMap { row in
            let cols = row.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
            guard cols.count >= 7,
                  let lStart = Int(cols[2]),
                  let lEnd = Int(cols[3]),
                  let rStart = Int(cols[5]),
                  let rEnd = Int(cols[6]) else {
                return nil
            }
            return PortForwardRule(
                protocolName: cols[0],
                localIpAddress: cols[1],
                localPortStart: lStart,
                localPortEnd: lEnd,
                remoteIpAddress: cols[4],
                remotePortStart: rStart,
                remotePortEnd: rEnd
            )
        }
    }

    func addPortForwardRule(_ rule: PortForwardRule) async throws {
        _ = try await postText("advancedPortForwarding.cmd", params: [
            "action": "add",
            "protocol": rule.protocolName,
            "localIpAddress": rule.localIpAddress,
            "localPortStart": String(rule.localPortStart),
            "localPortEnd": String(rule.localPortEnd),
            "remoteIpAddress": rule.remoteIpAddress == "0.0.0.0" ? "" : rule.remoteIpAddress,
            "remotePortStart": String(rule.remotePortStart),
            "remotePortEnd": String(rule.remotePortEnd)
        ])
    }

    func removePortForwardRule(_ rule: PortForwardRule) async throws {
        _ = try await postText("advancedPortForwarding.cmd", params: [
            "action": "remove",
            "protocol": rule.protocolName,
            "localIpAddress": rule.localIpAddress,
            "localPortStart": String(rule.localPortStart),
            "localPortEnd": String(rule.localPortEnd),
            "remoteIpAddress": rule.remoteIpAddress,
            "remotePortStart": String(rule.remotePortStart),
            "remotePortEnd": String(rule.remotePortEnd)
        ])
    }

    // MARK: - Application Forwarding

    func fetchApplicationForwardRules() async throws -> [ApplicationForwardRule] {
        let raw = try await postText("applicationForwardingRules.cmd", params: ["action": "readall"])
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return trimmed.split(separator: "|").compactMap { entry in
            let cols = entry.split(separator: ",", maxSplits: 3).map(String.init)
            guard cols.count == 4 else { return nil }
            let ports: [ServicePortSpec] = cols[3].split(separator: ";").compactMap { spec in
                let p = spec.split(separator: ":").map(String.init)
                guard p.count >= 3 else { return nil }
                return ServicePortSpec(
                    protocolName: p[0],
                    portStart: p[1],
                    portEnd: p[2],
                    internalPort: p.count >= 4 ? p[3] : nil
                )
            }
            return ApplicationForwardRule(
                categoryName: cols[0],
                ruleName: cols[1],
                isCustom: cols[2] == "1",
                ports: ports
            )
        }
    }

    func fetchApplicationForwardAssociations() async throws -> [ApplicationForwardAssociation] {
        let raw = try await postText("applicationForwardingAssociations.cmd", params: ["action": "readall"])
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return trimmed.split(separator: "|").compactMap { row in
            let parts = row.split(separator: ",", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { return nil }
            return ApplicationForwardAssociation(ipAddress: parts[0], ruleName: parts[1])
        }
    }

    func addApplicationForwardAssociation(ipAddress: String, ruleName: String) async throws {
        _ = try await postText("applicationForwardingAssociation.cmd", params: [
            "action": "add",
            "ipAddress": ipAddress,
            "ruleName": ruleName
        ])
    }

    func removeApplicationForwardAssociation(ipAddress: String, ruleName: String) async throws {
        _ = try await postText("applicationForwardingAssociation.cmd", params: [
            "action": "remove",
            "ipAddress": ipAddress,
            "ruleName": ruleName
        ])
    }

    // MARK: - DMZ Hosting

    func fetchDMZConfig() async throws -> DMZConfig {
        let values = try await fetchCGIParameters(ejGetOtherVal: ["dmzHost"])
        return Self.parseDMZHost(values["dmzHost"] ?? "")
    }

    func setDMZHost(ip: String) async throws {
        _ = try await postText("scdmz.cmd", params: [
            "action": "add",
            "address": ip.trimmingCharacters(in: .whitespacesAndNewlines)
        ])
    }

    func removeDMZHost(ip: String) async throws {
        _ = try await postText("scdmz.cmd", params: [
            "action": "remove",
            "address": ip.trimmingCharacters(in: .whitespacesAndNewlines)
        ])
    }

    // MARK: - UPnP & Active Port Mappings

    func fetchUPnPConfig() async throws -> UPnPConfig {
        let values = try await fetchCGIParameters(
            ejGetVal: ["enblUpnp", "enblUpnpnat"],
            ejGetOtherVal: ["currUpnpRule"]
        )
        return UPnPConfig(
            enabled: values["enblUpnp"] == "1",
            natTraversalEnabled: values["enblUpnpnat"] == "1",
            activeMappings: Self.parseUPnPRules(values["currUpnpRule"] ?? "")
        )
    }

    func setUPnP(enabled: Bool, natTraversalEnabled: Bool) async throws {
        _ = try await postText("advanced_security_upnp.cgi", params: [
            "enblUpnp": enabled ? "1" : "0",
            "enblUpnpnat": (enabled && natTraversalEnabled) ? "1" : "0"
        ])
    }

    func removeUPnPMapping(_ mapping: UPnPMapping) async throws {
        // Exact `scvrtsrv.cmd` order: ip|eportstart|eportend|protocol|iportstart|iportend
        let rmLst = [
            mapping.internalIP,
            mapping.externalPortStart,
            mapping.externalPortEnd,
            mapping.protocolName,
            mapping.internalPortStart,
            mapping.internalPortEnd
        ].joined(separator: "|")
        _ = try await postText("scvrtsrv.cmd", params: [
            "action": "remove",
            "rmLst": rmLst
        ])
    }

    // MARK: - Firewall Settings, Stealth Mode & 52-Service Filter Table

    func fetchFirewallConfig() async throws -> FirewallConfig {
        let values = try await fetchCGIParameters(
            ejGetVal: ["fwLevel", "fwStealthMode"],
            ejGetOtherVal: ["firewallVal"]
        )
        let level = FirewallLevel(rawValue: values["fwLevel"] ?? "Basic") ?? .basic
        let stealth = values["fwStealthMode"] == "1"

        var rules: [String: FirewallServiceRuleState] = [:]
        for def in FirewallServiceDefinition.catalog {
            let defaults = def.defaultBlocked(for: level)
            rules[def.key] = FirewallServiceRuleState(
                key: def.key,
                blockInbound: defaults.inbound,
                blockOutbound: defaults.outbound
            )
        }

        let rawVal = values["firewallVal"] ?? ""
        for token in rawVal.split(separator: "|") {
            let pair = token.split(separator: ":", maxSplits: 1).map(String.init)
            guard pair.count == 2 else { continue }
            let blocked = pair[1] == "1"
            if pair[0].hasSuffix("_in") {
                let key = String(pair[0].dropLast(3))
                var existing = rules[key] ?? FirewallServiceRuleState(key: key, blockInbound: false, blockOutbound: false)
                existing.blockInbound = blocked
                rules[key] = existing
            } else if pair[0].hasSuffix("_out") {
                let key = String(pair[0].dropLast(4))
                var existing = rules[key] ?? FirewallServiceRuleState(key: key, blockInbound: false, blockOutbound: false)
                existing.blockOutbound = blocked
                rules[key] = existing
            }
        }

        return FirewallConfig(level: level, stealthMode: stealth, serviceRules: rules)
    }

    /// 2-step CSRF-protected firewall save: fetches fresh `sessionKey` first,
    /// then posts `fwLevel`, `fwStealthMode`, and all 52 `firewallInfo` pairs.
    func saveFirewallConfig(_ config: FirewallConfig) async throws {
        let sessionKey = try await fetchSessionKey()
        _ = try await postOrderedText("advancedsetup_firewallsettings.cmd", params: [
            ("sessionKey", sessionKey),
            ("currentPage", "advanced_security_firewallsettings.html"),
            ("fwLevel", config.level.rawValue),
            ("fwStealthMode", config.stealthMode ? "1" : "0"),
            ("firewallInfo", config.serializedFirewallInfo())
        ])
    }

    // MARK: - ARP Spoof Protection

    func fetchARPSpoofConfig() async throws -> ARPSpoofConfig {
        try await postJSON("arp_spoof.cmd", params: ["action": "get_cfg"])
    }

    func setARPSpoofEnabled(_ enabled: Bool) async throws {
        _ = try await postText("arp_spoof.cmd", params: [
            "action": "apply",
            "enabled": enabled ? "1" : "0"
        ])
    }

    // MARK: - Admin Credentials, Remote GUI & Read-Only Mode

    func fetchAdminAndRemoteGUIConfig() async throws -> AdminAndRemoteGUIConfig {
        let values = try await fetchCGIParameters(
            ejGetVal: [
                "adminCredentialsRequired", "adminUserName",
                "adminRemEnbl", "remGuiPort", "remGuiPort_upnp",
                "sptUserName", "sptRemEnbl", "readOnlyFlag"
            ],
            ejGetOtherVal: ["hsiIps"]
        )
        let ips = (values["hsiIps"] ?? "").split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        return AdminAndRemoteGUIConfig(
            adminCredentialsRequired: values["adminCredentialsRequired"] == "1",
            adminUserName: values["adminUserName"] ?? "admin",
            supportUserName: values["sptUserName"] ?? "support",
            remoteGUIEnabled: values["adminRemEnbl"] == "1",
            supportRemoteGUIEnabled: values["sptRemEnbl"] == "1",
            remoteGUIPort: values["remGuiPort"] ?? "8080",
            remoteGUIPortUPnPConflict: values["remGuiPort_upnp"] == "1",
            readOnlySubscriberMode: values["readOnlyFlag"] == "1",
            wanIPv4Address: ips.first ?? "",
            wanIPv6Address: ips.count > 1 ? ips[1] : ""
        )
    }

    func updateAdminCredentials(required: Bool, username: String, password: String) async throws {
        _ = try await postText("advanced_security_admin.cgi", params: [
            "adminCredentialsRequired": required ? "1" : "0",
            "adminUserName": username.trimmingCharacters(in: .whitespacesAndNewlines),
            "adminPassword": password
        ])
    }

    func setRemoteGUIEnabled(_ enabled: Bool) async throws {
        _ = try await postText("advanced_remote_management.cmd", params: [
            "remoteManagement": enabled ? "1" : "0"
        ])
    }

    func setReadOnlySubscriberMode(_ enabled: Bool) async throws {
        _ = try await postText("readOnly.cmd", params: [
            "readOnlyMode": enabled ? "1" : "0"
        ])
    }

    // MARK: - Private Parsers

    private static func parseDMZHost(_ raw: String) -> DMZConfig {
        let parts = raw.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard let first = parts.first else { return .disabled }
        let ip = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespacesAndNewlines) : ""
        return DMZConfig(isEnabled: first == "1" && !ip.isEmpty, hostIP: ip)
    }

    private static func parseUPnPRules(_ raw: String) -> [UPnPMapping] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return trimmed.split(separator: "|").compactMap { row in
            let cols = row.split(separator: "/").map(String.init)
            guard cols.count >= 6 else { return nil }
            return UPnPMapping(
                internalIP: cols[0],
                externalPortStart: cols[1],
                externalPortEnd: cols[2],
                internalPortStart: cols[3],
                internalPortEnd: cols[4],
                protocolName: cols[5]
            )
        }
    }
}
