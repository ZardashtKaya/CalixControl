import Foundation

extension CalixRouterClient {

    // MARK: - Connected Devices Table & Rename / Icon Edit

    func fetchDevices() async throws -> [RouterDevice] {
        try await postJSON("device_table.cmd", params: ["action": "get"])
    }

    func updateDevice(
        ip: String,
        mac: String,
        newName: String,
        iconIndex: Int
    ) async throws {
        let sanitized = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        let clampedIcon = max(0, min(16, iconIndex))
        _ = try await postText("device_table.cmd", params: [
            "action": "set",
            "lan_device_ip": ip,
            "lan_device_mac": mac,
            "new_device_name": String(sanitized.prefix(15)),
            "icon_index": String(clampedIcon)
        ])
    }

    // MARK: - Static DHCP Reservations

    func fetchDHCPReservations() async throws -> DHCPReservationResponse {
        try await postJSON("dhcp_reservation.cmd", params: ["action": "init"])
    }

    func addDHCPReservation(mac: String, ip: String) async throws {
        _ = try await postText("dhcpdstaticlease.cmd", params: [
            "action": "add",
            "mac": mac.trimmingCharacters(in: .whitespacesAndNewlines),
            "static_ip": ip.trimmingCharacters(in: .whitespacesAndNewlines)
        ])
    }

    func removeDHCPReservation(mac: String) async throws {
        _ = try await postText("dhcpdstaticlease.cmd", params: [
            "action": "remove",
            "rmLst": mac.trimmingCharacters(in: .whitespacesAndNewlines)
        ])
    }

    // MARK: - Website Blocking (URL Filter)

    func fetchWebsiteBlockRules() async throws -> [WebsiteBlockRule] {
        let raw = try await postText("websiteBlockingAssociation.cmd", params: ["action": "readall"])
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return trimmed.split(separator: "|").compactMap { row in
            let parts = row.split(separator: ",", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { return nil }
            return WebsiteBlockRule(
                ipAddress: parts[0].trimmingCharacters(in: .whitespacesAndNewlines),
                websiteUrl: parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
            )
        }
    }

    func addWebsiteBlockRule(ipAddress: String, website: String) async throws {
        var cleanWebsite = website.trimmingCharacters(in: .whitespacesAndNewlines)
        while cleanWebsite.hasSuffix("/") {
            cleanWebsite.removeLast()
        }
        let targetIP = ipAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        _ = try await postText("websiteBlockingAssociation.cmd", params: [
            "action": "add",
            "ipAddress": targetIP.isEmpty ? "0.0.0.0" : targetIP,
            "website": cleanWebsite
        ])
    }

    func removeWebsiteBlockRule(ipAddress: String, website: String) async throws {
        let targetIP = ipAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        _ = try await postText("websiteBlockingAssociation.cmd", params: [
            "action": "remove",
            "ipAddress": targetIP.isEmpty ? "0.0.0.0" : targetIP,
            "website": website.trimmingCharacters(in: .whitespacesAndNewlines)
        ])
    }

    // MARK: - Service Blocking (Port-Based Outbound Blocking)

    func fetchServiceBlockRules() async throws -> [ServiceBlockRule] {
        let raw = try await postText("serviceBlockingRules.cmd", params: ["action": "readall"])
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return trimmed.split(separator: "|").compactMap { entry in
            let parts = entry.split(separator: ",", maxSplits: 2).map(String.init)
            guard parts.count == 3 else { return nil }
            let ports: [ServicePortSpec] = parts[2].split(separator: ";").compactMap { spec in
                let cols = spec.split(separator: ":").map(String.init)
                guard cols.count >= 3 else { return nil }
                return ServicePortSpec(
                    protocolName: cols[0],
                    portStart: cols[1],
                    portEnd: cols[2],
                    internalPort: cols.count >= 4 ? cols[3] : nil
                )
            }
            return ServiceBlockRule(
                ruleName: parts[0],
                isCustom: parts[1] == "1",
                ports: ports
            )
        }
    }

    func createCustomServiceBlockRule(
        ruleName: String,
        protocolName: String,
        portStart: Int,
        portEnd: Int
    ) async throws {
        _ = try await postText("serviceBlockingRule.cmd", params: [
            "action": "add",
            "ruleName": ruleName.trimmingCharacters(in: .whitespacesAndNewlines),
            "protocol": protocolName,
            "portStart": String(portStart),
            "portEnd": String(portEnd),
            "isCustom": "1"
        ])
    }

    func removeCustomServiceBlockRule(
        ruleName: String,
        protocolName: String,
        portStart: String,
        portEnd: String
    ) async throws {
        _ = try await postText("serviceBlockingRule.cmd", params: [
            "action": "remove",
            "ruleName": ruleName,
            "protocol": protocolName,
            "portStart": portStart,
            "portEnd": portEnd,
            "isCustom": "1"
        ])
    }

    func fetchServiceBlockAssociations() async throws -> [ServiceBlockAssociation] {
        let raw = try await postText("serviceBlockingAssociations.cmd", params: ["action": "readall"])
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return trimmed.split(separator: "|").compactMap { row in
            let parts = row.split(separator: ",", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { return nil }
            return ServiceBlockAssociation(ipAddress: parts[0], serviceName: parts[1])
        }
    }

    func addServiceBlockAssociation(ipAddress: String, ruleName: String) async throws {
        _ = try await postText("serviceBlockingAssociation.cmd", params: [
            "action": "add",
            "ipAddress": ipAddress,
            "ruleName": ruleName
        ])
    }

    func removeServiceBlockAssociation(ipAddress: String, ruleName: String) async throws {
        _ = try await postText("serviceBlockingAssociation.cmd", params: [
            "action": "remove",
            "ipAddress": ipAddress,
            "ruleName": ruleName
        ])
    }

    // MARK: - Scheduled Access (Time-of-Day Parental Controls)

    func fetchScheduleAccessType() async throws -> String {
        let resp: AppsStatusResponse = try await postJSON("apps_status.cmd", params: [:])
        return resp.scheduleType ?? "ewi"
    }

    func fetchScheduleAccessRules() async throws -> [ScheduleAccessRule] {
        let values = try await fetchCGIParameters(ejGetOtherVal: ["scheduleAccessList"])
        let raw = (values["scheduleAccessList"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return [] }
        return raw.split(separator: "|").compactMap { row in
            let parts = row.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
            guard parts.count >= 5 else { return nil }
            return ScheduleAccessRule(
                id: parts[0],
                macAddress: parts[1],
                daysRaw: parts[2],
                startTime: parts[3],
                endTime: parts[4]
            )
        }
    }

    func addScheduleAccessRule(
        mac: String,
        daysMask: WeekdayMask,
        startMinute: Int,
        endMinute: Int
    ) async throws {
        let normalizedMAC = Self.normalizeMAC(mac)
        let days = daysMask.rawValue
        let username = "\(normalizedMAC)_\(days)\(startMinute)\(endMinute)"
        _ = try await postText("detail_access.tod", params: [
            "action": "add",
            "mac": normalizedMAC,
            "username": username,
            "days": String(days),
            "start_time": String(startMinute),
            "end_time": String(endMinute)
        ])
    }

    func removeScheduleAccessRule(id: String) async throws {
        _ = try await postText("detail_access.tod", params: [
            "action": "remove",
            "rmLst": id
        ])
    }

    // MARK: - DHCP Server & LAN DNS

    func fetchDHCPSettings() async throws -> DHCPSettings {
        let keys = [
            "dhcpEthStart", "dhcpEthEnd", "dhcpSubnetMask", "dhcpLeasedTime",
            "enblDhcpSrv", "enblDhcpReservation", "enblDhcpCfg",
            "ethIpAddress", "ethSubnetMask",
            "dnsType", "dnsIfcsList", "dnsHostName", "dnsDomainName",
            "voiceIp", "dhcpPrimaryDNS", "dhcpSecondaryDNS"
        ].joined(separator: ",")
        return try await postJSON("cgi_parameter_value.cmd", params: [
            "action": "get",
            "ejGetVal": keys
        ])
    }

    func saveDHCPSettings(
        _ settings: DHCPSettings,
        previousIP: String? = nil,
        previousMask: String? = nil
    ) async throws {
        var params: [String: String] = [
            "dnsHostName": settings.dnsHostName,
            "dnsDomainName": settings.dnsDomainName,
            "enblDhcpSrv": settings.enblDhcpSrv,
            "dhcpServerIP": settings.ethIpAddress,
            "dhcpSubnetMask": settings.ethSubnetMask
        ]

        if settings.enblDhcpSrv == "1" {
            params["dhcpEthStart"] = settings.dhcpEthStart
            params["dhcpEthEnd"] = settings.dhcpEthEnd
            params["dhcpLeasedTime"] = settings.dhcpLeasedTime
            params["dhcpAutoReserve"] = settings.enblDhcpReservation
            params["dnsType"] = settings.dnsType
            if settings.dnsType == "default" {
                params["dnsPrimary"] = "192.168.1.1"
                params["dnsSecondary"] = "205.171.3.25"
            } else {
                params["dnsPrimary"] = settings.dhcpPrimaryDNS
                params["dnsSecondary"] = settings.dhcpSecondaryDNS
            }
        }

        if let previousIP, let previousMask,
           (previousIP != settings.ethIpAddress || previousMask != settings.ethSubnetMask) {
            params["ethIpAddress_tmp"] = settings.ethIpAddress
            params["dhcpEthStart_tmp"] = settings.dhcpEthStart
            params["dhcpEthEnd_tmp"] = settings.dhcpEthEnd
            params["ethSubnetMask_tmp"] = settings.ethSubnetMask
        }

        _ = try await postText("dhcpcfg.cmd", params: params)
    }

    // MARK: - LAN IPv6

    func fetchLANIPv6() async throws -> LANIPv6Response {
        try await postJSON("lan_setting_ipv6.cmd", params: ["action": "init"])
    }

    func saveLANIPv6(_ setting: LANIPv6Setting) async throws {
        var params: [String: String] = [
            "action": "apply",
            "lan_id": String(setting.lanId ?? 1),
            "status": setting.status,
            "dhcpv6_server": setting.dhcpv6Server ?? "stateless",
            "name_server_mode": setting.nameServerMode ?? "auto"
        ]
        if setting.dhcpv6Server == "stateful" {
            params["min_iface_id"] = setting.minIfaceId ?? "::3"
            params["max_iface_id"] = setting.maxIfaceId ?? "::ffff"
        }
        if setting.nameServerMode == "static" {
            params["primary_dns_field"] = setting.primaryDnsField ?? ""
            params["secondary_dns_field"] = setting.secondaryDnsField ?? ""
        }
        _ = try await postText("lan_setting_ipv6.cmd", params: params)
    }

    // MARK: - DNS Host Mapping

    func fetchDNSHostMappings() async throws -> [DNSHostMapping] {
        try await postJSONArrayOrEmpty("dns_host_mapping.cmd", params: ["action": "loadTableData"])
    }

    func addDNSHostMapping(hostName: String, ip: String) async throws {
        _ = try await postText("dns_host_mapping.cmd", params: [
            "action": "add",
            "hostName": hostName.trimmingCharacters(in: .whitespacesAndNewlines),
            "ip": ip.trimmingCharacters(in: .whitespacesAndNewlines)
        ])
    }

    func removeDNSHostMapping(hostName: String, ip: String) async throws {
        _ = try await postText("dns_host_mapping.cmd", params: [
            "action": "del",
            "hostName": hostName,
            "ip": ip
        ])
    }

    // MARK: - Dynamic DNS (DynDNS)

    func fetchDynamicDNS() async throws -> DynamicDNSConfig {
        let values = try await fetchCGIParameters(
            ejGetOtherVal: ["sysInfo.ddnsInfo", "sysInfo.wanInterface"]
        )
        let ddnsParts = (values["sysInfo.ddnsInfo"] ?? "").split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        let wanIface = (values["sysInfo.wanInterface"] ?? "").split(separator: "|").first.map(String.init) ?? ""
        let rawPass = ddnsParts.count > 2 ? (ddnsParts[2].removingPercentEncoding ?? ddnsParts[2]) : ""
        return DynamicDNSConfig(
            enabled: ddnsParts.first == "1",
            username: ddnsParts.count > 1 ? ddnsParts[1] : "",
            password: rawPass,
            hostname: ddnsParts.count > 3 ? ddnsParts[3] : "",
            wanInterface: wanIface
        )
    }

    func saveDynamicDNS(_ config: DynamicDNSConfig) async throws {
        if config.enabled {
            var params: [String: String] = [
                "action": "add",
                "service": "dyndns",
                "username": config.username,
                "password": config.password,
                "hostname": config.hostname
            ]
            if !config.wanInterface.isEmpty {
                params["iface"] = config.wanInterface
            }
            _ = try await postText("ddnsmngr.cmd", params: params)
        } else {
            _ = try await postText("ddnsmngr.cmd", params: [
                "action": "remove",
                "rmLst": config.hostname
            ])
        }
    }

    // MARK: - Static Routes

    func fetchStaticRoutes() async throws -> [StaticRouteEntry] {
        try await postJSONArrayOrEmpty("staticroutecfg.cmd", params: ["action": "readall"])
    }

    func addStaticRoute(destination: String, subnetMask: String, gateway: String) async throws {
        let prefix = Self.cidrPrefixLength(fromMask: subnetMask)
        _ = try await postText("rtroutecfg.cmd", params: [
            "action": "add",
            "dstAddr": "\(destination.trimmingCharacters(in: .whitespacesAndNewlines))/\(prefix)",
            "dstMask": subnetMask.trimmingCharacters(in: .whitespacesAndNewlines),
            "dstGtwy": gateway.trimmingCharacters(in: .whitespacesAndNewlines),
            "metric": "0",
            "ipver": "4",
            "iscustom": "1"
        ])
    }

    func removeStaticRoute(_ route: StaticRouteEntry) async throws {
        // Trailing comma is mandatory per `advancedStaticRoutingController`
        _ = try await postText("rtroutecfg.cmd", params: [
            "action": "remove",
            "rmLst": "\(route.destIpAddress)|\(route.destSubnetMask),"
        ])
    }

    // MARK: - QoS Management & Classification Rules

    func fetchQoSEnabled() async throws -> Bool {
        let text = try await postText("qosmgmt.cmd", params: ["action": "readall"])
        return text.trimmingCharacters(in: .whitespacesAndNewlines) == "1"
    }

    func setQoSEnabled(_ enabled: Bool) async throws {
        _ = try await postText("qosmgmt.cmd", params: [
            "action": "savapply",
            "enblQos": enabled ? "1" : "0"
        ])
    }

    func fetchQoSRules() async throws -> [QoSRule] {
        let raw = try await postText("qoscls.cmd", params: ["action": "readall"])
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return trimmed.split(separator: "|").compactMap { row in
            let cols = row.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
            guard cols.count >= 10 else { return nil }
            let srcPorts = cols[6].split(separator: ":").map(String.init)
            let dstPorts = cols[9].split(separator: ":").map(String.init)
            return QoSRule(
                ruleName: cols[0],
                direction: QoSDirection(rawValue: cols[1]) ?? .upstream,
                dscpCheck: cols[2],
                queueKey: cols[3],
                srcAddr: cols[4],
                srcMask: cols[5],
                srcPortStart: srcPorts.first ?? "",
                srcPortEnd: srcPorts.count > 1 ? srcPorts[1] : "",
                dstAddr: cols[7],
                dstMask: cols[8],
                dstPortStart: dstPorts.first ?? "",
                dstPortEnd: dstPorts.count > 1 ? dstPorts[1] : ""
            )
        }
    }

    func addQoSRule(_ rule: QoSRule) async throws {
        _ = try await postText("qoscls.cmd", params: [
            "action": "add",
            "ruleName": rule.ruleName,
            "direction": rule.direction.rawValue,
            "dscpCheck": rule.dscpCheck,
            "queuekey": rule.queueKey,
            "srcAddr": rule.srcAddr,
            "srcMask": rule.srcMask.isEmpty ? "255.255.255.0" : rule.srcMask,
            "srcPort": Self.formatPortRange(start: rule.srcPortStart, end: rule.srcPortEnd),
            "dstAddr": rule.dstAddr,
            "dstMask": rule.dstMask.isEmpty ? "255.255.255.0" : rule.dstMask,
            "dstPort": Self.formatPortRange(start: rule.dstPortStart, end: rule.dstPortEnd)
        ])
    }

    func removeQoSRule(ruleName: String) async throws {
        _ = try await postText("qoscls.cmd", params: [
            "action": "remove",
            "ruleName": ruleName
        ])
    }

    // MARK: - IPTV DNS Suffixes

    func fetchIPTVDNSSuffixes() async throws -> [IPTVDNSSuffix] {
        try await postJSONArrayOrEmpty("iptvdns.cmd", params: ["action": "loadTableData"])
    }

    func addIPTVDNSSuffix(_ suffix: String) async throws {
        _ = try await postText("iptvdns.cmd", params: [
            "action": "add",
            "urlname": suffix.trimmingCharacters(in: .whitespacesAndNewlines)
        ])
    }

    func removeIPTVDNSSuffix(_ suffix: String) async throws {
        _ = try await postText("iptvdns.cmd", params: [
            "action": "del",
            "urlname": suffix
        ])
    }

    // MARK: - Internal Helpers

    private static func normalizeMAC(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.contains("-") {
            return trimmed.replacingOccurrences(of: "-", with: ":")
        }
        if trimmed.count == 12, !trimmed.contains(":") {
            var pairs: [String] = []
            var idx = trimmed.startIndex
            for _ in 0..<6 {
                let next = trimmed.index(idx, offsetBy: 2)
                pairs.append(String(trimmed[idx..<next]))
                idx = next
            }
            return pairs.joined(separator: ":")
        }
        return trimmed
    }

    private static func cidrPrefixLength(fromMask mask: String) -> Int {
        let octets = mask.split(separator: ".").compactMap { UInt8($0) }
        guard octets.count == 4 else { return 24 }
        return octets.reduce(0) { $0 + $1.nonzeroBitCount }
    }

    private static func formatPortRange(start: String, end: String) -> String {
        let s = start.trimmingCharacters(in: .whitespacesAndNewlines)
        let e = end.trimmingCharacters(in: .whitespacesAndNewlines)
        if !s.isEmpty && !e.isEmpty { return "\(s):\(e)" }
        if !s.isEmpty { return "\(s):\(s)" }
        if !e.isEmpty { return "\(e):\(e)" }
        return ""
    }
}
