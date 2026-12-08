import Foundation

extension CalixRouterClient {

    // MARK: - Extended Gateway Telemetry, Hardware & Firmware

    func fetchBoardCapabilities() async throws -> BoardCapabilities {
        try await postJSON("board_capabilities.cmd", params: [:])
    }

    func fetchSystemIdentity() async throws -> SystemIdentity {
        let values = try await fetchCGIParameters(ejGetOtherVal: [
            "HiddenPage.readOnly.start",
            "HiddenPage.support.start",
            "sysInfo.DevInfo",
            "sysInfo.operationalMode",
            "sysInfo.mgmtprotocol",
            "sysInfo.SupportSmartActive",
            "swRelease"
        ])
        let devInfo = (values["sysInfo.DevInfo"] ?? "").split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        let swInfo = (values["swRelease"] ?? "").split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        let supportFlag = (values["HiddenPage.support.start"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let readOnlyFlag = (values["HiddenPage.readOnly.start"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        return SystemIdentity(
            model: devInfo.first ?? swInfo.first ?? "844G-1",
            serialNumber: swInfo.count > 1 ? swInfo[1] : "",
            fsan: devInfo.count > 1 ? devInfo[1] : (swInfo.count > 2 ? swInfo[2] : ""),
            softwareVersion: devInfo.count > 2 ? devInfo[2] : (swInfo.count > 3 ? swInfo[3] : ""),
            wanType: devInfo.count > 3 ? devInfo[3] : "",
            wanMACAddress: swInfo.count > 4 ? swInfo[4] : "",
            operationalMode: values["sysInfo.operationalMode"] ?? "RG",
            managementProtocol: values["sysInfo.mgmtprotocol"] ?? "OMCI",
            isSupportSession: supportFlag.isEmpty,
            isReadOnlySession: !readOnlyFlag.isEmpty,
            supportsSmartActivate: (values["sysInfo.SupportSmartActive"] ?? "").lowercased() == "yes"
        )
    }

    func fetchInternetStatus() async throws -> InternetStatusResponse {
        try await postJSON("internet_status.cmd", params: ["action": "getStatus"])
    }

    func fetchLANPortStatuses() async throws -> [LANPortStatus] {
        try await postJSONArrayOrEmpty("status_lanstatus_ipv6.cmd", params: [:])
    }

    func fetchSoftwareImages() async throws -> SoftwareImageStatus {
        try await postJSON("software.cmd", params: [:])
    }

    func fetchUpgradeHistory() async throws -> [UpgradeHistoryEntry] {
        let resp: UpgradeHistoryResponse = try await postJSON("upgrade_history.cmd", params: [:])
        return resp.history ?? []
    }

    func reconnectWAN(connectionID: String) async throws {
        _ = try await postText("status_connection.cmd", params: [
            "action": "connect",
            "conn_id": connectionID
        ])
    }

    // MARK: - Active NAT Table & Kernel Routing Table

    func fetchNATTable() async throws -> [NATTableEntry] {
        let values = try await fetchCGIParameters(ejGetOtherVal: ["nattable"])
        let raw = (values["nattable"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, !raw.localizedCaseInsensitiveContains("NAT is disabled") else {
            return []
        }

        var entries: [NATTableEntry] = []
        for (index, line) in raw.split(separator: "|").enumerated() {
            let entryStr = String(line)
            guard entryStr.count > 10, !entryStr.localizedCaseInsensitiveContains("unknown") else {
                continue
            }
            let body = String(entryStr.dropFirst(9))
            let tokens = body.split(whereSeparator: \.isWhitespace).map(String.init)
            guard tokens.count >= 4,
                  let protoNum = Int(tokens[0]),
                  let timeout = Int(tokens[1]) else {
                continue
            }

            var state: String?
            var src: String?
            var dst: String?
            var sport: String?
            var dport: String?

            let limit = min(tokens.count, 10)
            for token in tokens[2..<limit] {
                if token.hasPrefix("src="), src == nil {
                    src = String(token.dropFirst(4))
                } else if token.hasPrefix("dst="), dst == nil {
                    dst = String(token.dropFirst(4))
                } else if token.hasPrefix("sport="), sport == nil {
                    sport = String(token.dropFirst(6))
                } else if token.hasPrefix("dport="), dport == nil {
                    dport = String(token.dropFirst(6))
                } else if !token.contains("="), state == nil {
                    state = token
                }
            }

            guard let src, let dst, let sport, let dport, src != dst else { continue }
            entries.append(NATTableEntry(
                id: "\(index)-\(protoNum)-\(src):\(sport)->\(dst):\(dport)",
                protocolName: Self.ianaProtocolName(protoNum),
                protocolNumber: protoNum,
                timeoutSeconds: timeout,
                state: state,
                sourceIP: src,
                sourcePort: sport,
                destinationIP: dst,
                destinationPort: dport
            ))
        }
        return entries
    }

    func fetchRoutingTable() async throws -> [RoutingTableEntry] {
        let values = try await fetchCGIParameters(ejGetOtherVal: ["sysInfo.routeTable"])
        let raw = (values["sysInfo.routeTable"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return [] }
        return raw.split(separator: ",").enumerated().compactMap { index, row in
            let cols = row.split(separator: "|", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            guard cols.count >= 7 else { return nil }
            return RoutingTableEntry(
                id: "\(index)-\(cols[0])-\(cols[1])-\(cols[6])",
                destination: cols[0],
                gateway: cols[1],
                netmask: cols[2],
                flags: cols[3],
                metric: cols[4],
                refCount: cols[5],
                interfaceName: cols[6]
            )
        }
    }

    // MARK: - LED Stealth Mode

    func fetchLEDSuppression() async throws -> LEDSuppressionConfig {
        let raw: [String: FlexibleJSONValue] = try await postJSON("ledSuppress.cmd", params: ["action": "loadData"])
        return Self.parseLEDResponse(raw)
    }

    @discardableResult
    func saveLEDSuppression(_ config: LEDSuppressionConfig) async throws -> LEDSuppressionConfig {
        var params: [String: String] = [
            "action": "apply",
            "ledSuppressMode": String(config.mode.rawValue)
        ]
        if config.mode == .custom {
            for (ledName, isLit) in config.individualLEDs {
                params[ledName] = isLit ? "1" : "0"
            }
        }
        let raw: [String: FlexibleJSONValue] = try await postJSON("ledSuppress.cmd", params: params)
        return Self.parseLEDResponse(raw)
    }

    // MARK: - Spanning Tree Protocol (STP)

    func fetchSTPConfig() async throws -> STPConfig {
        try await postJSON("StpControl.cmd", params: ["action": "get"])
    }

    func saveSTPConfig(_ config: STPConfig) async throws {
        _ = try await postText("StpControl.cmd", params: [
            "action": "set",
            "enable": String(config.enable),
            "helloTime": String(config.helloTime),
            "maxAge": String(config.maxAge),
            "forwardDelay": String(config.forwardDelay)
        ])
    }

    // MARK: - ALG Setup (SIP / Dynamic Protocols)

    func fetchALGConfig() async throws -> ALGConfig {
        let raw: [String: FlexibleJSONValue] = try await postJSON("getALGStatus.cmd", params: [:])
        let toggles = raw.mapValues(\.boolValue)
        return ALGConfig(toggles: toggles)
    }

    func saveALGConfig(_ config: ALGConfig) async throws {
        let params = config.toggles.mapValues { $0 ? "1" : "0" }
        _ = try await postText("setALGStatus.cmd", params: params)
    }

    // MARK: - IGMP / Multicast Setup, Stats & Logs

    func fetchIGMPConfig() async throws -> IGMPConfig {
        try await postJSON("multicastget.cmd", params: [:])
    }

    func saveIGMPConfig(_ config: IGMPConfig) async throws {
        // Spec §6.4: send all fields EXCEPT `igmpJoinImmediateEnable`, add `mldVer=2`,
        // and force `igmpFastLeaveEnable=0` if `igmpVer == 1`.
        let fastLeave = config.igmpVer == 1 ? 0 : config.igmpFastLeaveEnable
        _ = try await postText("multicastset.cmd", params: [
            "igmpVer": String(config.igmpVer),
            "igmpQI": String(config.igmpQI),
            "igmpQRI": String(config.igmpQRI),
            "igmpLMQI": String(config.igmpLMQI),
            "igmpRV": String(config.igmpRV),
            "igmpMaxGroups": String(config.igmpMaxGroups),
            "igmpMaxSources": String(config.igmpMaxSources),
            "igmpMaxMembers": String(config.igmpMaxMembers),
            "igmpFastLeaveEnable": String(fastLeave),
            "igmpLan2LanMulticastEnable": String(config.igmpLan2LanMulticastEnable),
            "enblIgmpSnp": String(config.enblIgmpSnp),
            "enblIgmpMode": String(config.enblIgmpMode),
            "mldVer": "2"
        ])
    }

    func fetchIGMPStats() async throws -> IGMPStatsResponse {
        try await postJSON("getmcstats.cmd", params: [:])
    }

    func clearIGMPStats() async throws {
        _ = try await postText("clearmcstats.cmd", params: [:])
    }

    func fetchIGMPLogs() async throws -> [IGMPLogEntry] {
        try await postJSONArrayOrEmpty("getIgmpLog.cmd", params: [:])
    }

    func clearIGMPLogs() async throws {
        _ = try await postText("clearIgmpLog.cmd", params: [:])
    }

    func exportIGMPLogData() async throws -> Data {
        try await getRawData("backupIgmpLog.conf")
    }

    // MARK: - Timezone & Router System Clock

    func fetchTimezone() async throws -> TimezoneConfig {
        try await postJSON("timezone.cmd", params: ["action": "get"])
    }

    func setTimezone(name: String, offsetSeconds: Int, daylightSaving: Bool) async throws {
        _ = try await postText("timezone.cmd", params: [
            "action": "set",
            "timezone": name,
            "timezone_offset": String(offsetSeconds),
            "daylightSaving": daylightSaving ? "1" : "0"
        ])
    }

    func fetchRouterDateTime() async throws -> String {
        let raw = try await postText("dateTime.cmd", params: [:])
        return raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Ping & Traceroute Diagnostics

    /// Starts a router-originated ping test using verified `ping_test.cmd` parameter names (`ip_addr`, NOT `host`).
    @discardableResult
    func startPingTest(
        host: String,
        version: String = "ipv4",
        packetSize: Int = 32,
        sourceIP: String = ""
    ) async throws -> String {
        try await postText("ping_test.cmd", params: [
            "action": "start_ping",
            "version": version,
            "ip_addr": host.trimmingCharacters(in: .whitespacesAndNewlines),
            "packet_size": String(max(32, min(1472, packetSize))),
            "source_ip": sourceIP
        ])
    }

    func fetchPingTestStatus() async throws -> PingTestResult {
        // Router UI always sends `version=ipv6` when polling status (works for both IPv4 & IPv6 tests)
        try await postJSON("ping_test.cmd", params: [
            "action": "status",
            "version": "ipv6"
        ])
    }

    /// Backward-compatible plain-text ping status helper.
    func fetchPingStatus() async throws -> String {
        let result = try await fetchPingTestStatus()
        return result.formattedOutput
    }

    func startTraceroute(
        host: String,
        mode: TracerouteMode = .icmp,
        reverseDNS: Bool = true,
        version: String = "ipv4"
    ) async throws {
        _ = try await postText("traceroute.cmd", params: [
            "action": "trace",
            "ip_addr": host.trimmingCharacters(in: .whitespacesAndNewlines),
            "mode": mode.rawValue,
            "reverse_dns": reverseDNS ? "enabled" : "disabled",
            "version": version
        ])
    }

    func fetchTracerouteStatus() async throws -> TracerouteResult {
        try await postJSON("traceroute.cmd", params: [
            "action": "status",
            "version": "ipv6"
        ])
    }

    func cancelTraceroute() async throws {
        _ = try await postText("traceroute.cmd", params: [
            "action": "cancel",
            "version": "ipv6"
        ])
    }

    // MARK: - System, Firewall & Web Activity Logs

    func fetchSystemLogs() async throws -> SystemLogConfig {
        let values = try await fetchCGIParameters(
            ejGetVal: ["logFlag"],
            ejGetOtherVal: ["getSysLogs"]
        )
        let raw = values["getSysLogs"] ?? ""
        let entries: [SystemLogEntry] = raw.split(separator: "$").enumerated().compactMap { index, row in
            let tokens = row.split(whereSeparator: \.isWhitespace).map(String.init)
            guard tokens.count >= 6 else { return nil }
            let date = tokens[0]
            let time = "\(tokens[1]) \(tokens[2])"
            let system = "\(tokens[3]) \(tokens[4])"
            let message = tokens[5...].joined(separator: " ")
            return SystemLogEntry(
                id: "\(index)-\(date)-\(time)-\(message.prefix(24))",
                date: date,
                time: time,
                system: system,
                message: message
            )
        }
        return SystemLogConfig(
            saveOnReboot: values["logFlag"] == "1",
            entries: entries
        )
    }

    func setSystemLogSaveOnReboot(_ save: Bool) async throws {
        _ = try await postText("utilities_systemlog.cgi", params: [
            "logFlag": save ? "1" : "0"
        ])
    }

    func exportSystemLogData() async throws -> Data {
        try await getRawData("syslog.conf")
    }

    func fetchFirewallLogs() async throws -> [FirewallLogEntry] {
        let raw = try await postText("firewallLog.cmd", params: [:])
        let lines = raw.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        return lines.enumerated().map { index, line in
            let parts = line.split(separator: "|", maxSplits: 1).map(String.init)
            let timestamp = parts.count == 2 ? parts[0].trimmingCharacters(in: .whitespaces) : ""
            let details = parts.count == 2 ? parts[1].trimmingCharacters(in: .whitespaces) : line
            return FirewallLogEntry(
                id: "\(index)-\(timestamp)-\(details.prefix(32))",
                timestamp: timestamp,
                details: details,
                sourceIP: Self.extractKeyValue("SRC", from: details),
                destinationIP: Self.extractKeyValue("DST", from: details),
                protocolName: Self.extractKeyValue("PROTO", from: details),
                sourcePort: Self.extractKeyValue("SPORT", from: details),
                destinationPort: Self.extractKeyValue("DPORT", from: details)
            )
        }
    }

    func clearFirewallLogs() async throws {
        _ = try await postText("clearFirewallLog.cmd", params: [:])
    }

    func fetchWebActivityLogs() async throws -> WebActivityLogConfig {
        let values = try await fetchCGIParameters(
            ejGetOtherVal: ["getWebActivityLog", "enblWebActivityLog"]
        )
        let enabled = (values["enblWebActivityLog"] ?? "").uppercased() == "TRUE"
        let raw = values["getWebActivityLog"] ?? ""
        let entries: [WebActivityLogEntry] = raw.split(separator: ";").enumerated().compactMap { index, row in
            let cols = row.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            guard cols.count >= 4 else { return nil }
            return WebActivityLogEntry(
                id: "\(index)-\(cols[0])-\(cols[1])-\(cols[2])-\(cols[3])",
                date: cols[0],
                time: cols[1],
                ipAddress: cols[2],
                website: cols[3]
            )
        }
        return WebActivityLogConfig(enabled: enabled, entries: entries)
    }

    func setWebActivityLoggingEnabled(_ enabled: Bool) async throws {
        _ = try await postText("webactivitylog.cmd", params: [
            "enable": enabled ? "TRUE" : "FALSE"
        ])
    }

    // MARK: - Config Backup Export (Read-Only Safe Data for ShareLink)

    func exportConfigBackup(version: String? = nil) async throws -> Data {
        var queryItems: [URLQueryItem] = []
        if let version, !version.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            queryItems.append(URLQueryItem(name: "version", value: version))
        }
        return try await getRawData("backupsettings.conf", queryItems: queryItems)
    }

    // MARK: - TR-069 Status (Read-Only, Passwords Omitted)

    func fetchTR069Status(manager: TR069Manager = .main) async throws -> TR069Status {
        let raw = try await postText("tr069.cmd", params: [
            "action": "readall",
            "acsMgr": manager.rawValue
        ])
        let cols = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: ",", omittingEmptySubsequences: false)
            .map(String.init)

        func col(_ idx: Int) -> String {
            idx < cols.count ? cols[idx].trimmingCharacters(in: .whitespacesAndNewlines) : ""
        }

        // Indices 3 (conn req password), 8 (ACS password), 16 (STUN password) are intentionally omitted.
        return TR069Status(
            manager: manager,
            isBootstrapped: col(0) == "1",
            connectionRequestURL: col(1),
            connectionRequestUsername: col(2),
            lastPeriodicInform: col(4),
            authenticationFailures: Int(col(5)) ?? 0,
            acsURL: col(6),
            acsUsername: col(7),
            periodicInformEnabled: col(9) == "1",
            periodicInformIntervalSeconds: Int(col(10)) ?? 0,
            boundWANInterface: col(11),
            stunEnabled: col(12) == "1",
            stunServerAddress: col(13),
            stunServerPort: col(14),
            stunMinKeepAliveSeconds: Int(col(17)) ?? 0,
            stunMaxKeepAliveSeconds: Int(col(18)) ?? 0,
            natDetected: col(19) == "1",
            udpConnectionRequestAddress: col(20),
            otherACSURL: col(21),
            ipVersion: col(22).isEmpty ? "IPv4" : col(22)
        )
    }

    // MARK: - Destructive Power Actions (Explicit User Confirmation Only)

    /// Sends a gateway reboot command. NEVER invoke automatically or inside optimization flows.
    func rebootGateway() async throws {
        _ = try await postText("rebootinfo.cgi", params: [:])
    }

    // MARK: - Private Helpers

    private static func parseLEDResponse(_ raw: [String: FlexibleJSONValue]) -> LEDSuppressionConfig {
        let modeInt = raw["ledSuppressMode"]?.intValue ?? 0
        let mode = LEDStealthMode(rawValue: modeInt) ?? .normal
        var leds: [String: Bool] = [:]
        for (key, value) in raw where key != "ledSuppressMode" {
            leds[key] = value.boolValue
        }
        return LEDSuppressionConfig(mode: mode, individualLEDs: leds)
    }

    private static func extractKeyValue(_ key: String, from details: String) -> String? {
        let pattern = #"\b\#(key)\s*=\s*([^\s]+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: details, range: NSRange(details.startIndex..<details.endIndex, in: details)),
              let range = Range(match.range(at: 1), in: details) else {
            return nil
        }
        return String(details[range])
    }

    private static func ianaProtocolName(_ proto: Int) -> String {
        switch proto {
        case 1: return "ICMP"
        case 2: return "IGMP"
        case 6: return "TCP"
        case 17: return "UDP"
        case 41: return "IPv6"
        case 47: return "GRE"
        case 50: return "ESP"
        case 51: return "AH"
        case 58: return "ICMPv6"
        case 89: return "OSPF"
        case 132: return "SCTP"
        default: return "PROTO(\(proto))"
        }
    }
}
