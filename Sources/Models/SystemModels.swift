import Foundation

// MARK: - LED Stealth Mode

enum LEDStealthMode: Int, CaseIterable, Codable, Sendable, Identifiable {
    case normal = 0
    case stealthAllOff = 1
    case custom = 2

    var id: Int { rawValue }
    var title: String {
        switch self {
        case .normal: return "Normal (All LEDs Active)"
        case .stealthAllOff: return "Stealth Mode (All LEDs Off)"
        case .custom: return "Custom Per-LED Control"
        }
    }
    var shortTitle: String {
        switch self {
        case .normal: return "Normal"
        case .stealthAllOff: return "Stealth"
        case .custom: return "Custom"
        }
    }
}

struct LEDSuppressionConfig: Sendable, Hashable {
    var mode: LEDStealthMode
    /// Individual LED states returned on multi-LED models (`true` = lit/enabled, `false` = dark/suppressed).
    var individualLEDs: [String: Bool]

    var isStealthActive: Bool { mode == .stealthAllOff }
}

// MARK: - Spanning Tree Protocol (STP)

struct STPConfig: Codable, Sendable, Hashable {
    var enable: Int
    var helloTime: Int
    var maxAge: Int
    var forwardDelay: Int

    var isEnabled: Bool {
        get { enable == 1 }
        set { enable = newValue ? 1 : 0 }
    }
}

// MARK: - ALG (Application-Level Gateway)

struct ALGConfig: Sendable, Hashable {
    /// Dynamic map of ALG protocol toggles (e.g., `["SIP": true]`; extensible if firmware adds FTP/H323/IPSec).
    var toggles: [String: Bool]

    var sipEnabled: Bool {
        get { toggles["SIP"] ?? true }
        set { toggles["SIP"] = newValue }
    }

    var sortedProtocolKeys: [String] {
        toggles.keys.sorted()
    }
}

// MARK: - IGMP / Multicast Setup, Stats & Logs

struct IGMPConfig: Codable, Sendable, Hashable {
    var igmpVer: Int
    var igmpQI: Int
    var igmpQRI: Int
    var igmpLMQI: Int
    var igmpRV: Int
    var igmpMaxGroups: Int
    var igmpMaxSources: Int
    var igmpMaxMembers: Int
    var igmpFastLeaveEnable: Int
    var igmpLan2LanMulticastEnable: Int
    var igmpJoinImmediateEnable: Int?
    var enblIgmpSnp: Int
    var enblIgmpMode: Int // 0 = Standard, 1 = Blocking

    var isSnoopingEnabled: Bool {
        get { enblIgmpSnp == 1 }
        set { enblIgmpSnp = newValue ? 1 : 0 }
    }
    var isFastLeaveEnabled: Bool {
        get { igmpFastLeaveEnable == 1 }
        set { igmpFastLeaveEnable = newValue ? 1 : 0 }
    }
    var isBlockingMode: Bool {
        get { enblIgmpMode == 1 }
        set { enblIgmpMode = newValue ? 1 : 0 }
    }
}

struct IGMPStatsResponse: Codable, Sendable, Hashable {
    let lan: LANStats?
    let wan: WANStats?

    struct LANStats: Codable, Sendable, Hashable {
        let ethernet: [EthernetCounter]?
        let wifi: [WiFiCounter]?
        let ethEntries: [ActiveGroupEntry]?
        let wifiEntries: [ActiveGroupEntry]?
        let gnQueryV1: Int?
        let gnQueryV2: Int?
        let gpQueryV2: Int?
        let gnQueryV3: Int?
        let gpQueryV3: Int?

        enum CodingKeys: String, CodingKey {
            case ethernet, wifi
            case ethEntries = "EthEntries"
            case wifiEntries = "WifiEntries"
            case gnQueryV1 = "GnQueryV1"
            case gnQueryV2 = "GnQueryV2"
            case gpQueryV2 = "GpQueryV2"
            case gnQueryV3 = "GnQueryV3"
            case gpQueryV3 = "GpQueryV3"
        }
    }

    struct EthernetCounter: Codable, Sendable, Identifiable, Hashable {
        let portName: String
        let v1RepIn: Int
        let v2RepIn: Int
        let v3RepIn: Int
        let v2LeaveIn: Int
        var id: String { portName }

        enum CodingKeys: String, CodingKey {
            case portName = "PortName"
            case v1RepIn = "V1RepIn"
            case v2RepIn = "V2RepIn"
            case v3RepIn = "V3RepIn"
            case v2LeaveIn = "V2LeaveIn"
        }
    }

    struct WiFiCounter: Codable, Sendable, Identifiable, Hashable {
        let ssid: String
        let v1RepIn: Int
        let v2RepIn: Int
        let v3RepIn: Int
        let v2LeaveIn: Int
        var id: String { ssid }

        enum CodingKeys: String, CodingKey {
            case ssid = "SSID"
            case v1RepIn = "V1RepIn"
            case v2RepIn = "V2RepIn"
            case v3RepIn = "V3RepIn"
            case v2LeaveIn = "V2LeaveIn"
        }
    }

    struct ActiveGroupEntry: Codable, Sendable, Identifiable, Hashable {
        let lanPort: String?
        let ssid: String?
        let groupAddr: String
        let repAddr: String
        let timeout: Int?

        var id: String { "\(lanPort ?? ssid ?? "port")-\(groupAddr)-\(repAddr)" }

        enum CodingKeys: String, CodingKey {
            case lanPort = "LanPort"
            case ssid = "SSID"
            case groupAddr = "GroupAddr"
            case repAddr = "RepAddr"
            case timeout = "Timeout"
        }
    }

    struct WANStats: Codable, Sendable, Hashable {
        let gnQueryInV1: Int?
        let gnQueryInV2: Int?
        let gpQueryInV2: Int?
        let gnQueryInV3: Int?
        let gpQueryInV3: Int?
        let v3ReportOut: Int?
        let v2ReportOut: Int?
        let v1ReportOut: Int?
        let v2LeaveOut: Int?

        enum CodingKeys: String, CodingKey {
            case gnQueryInV1 = "GnQueryInV1"
            case gnQueryInV2 = "GnQueryInV2"
            case gpQueryInV2 = "GpQueryInV2"
            case gnQueryInV3 = "GnQueryInV3"
            case gpQueryInV3 = "GpQueryInV3"
            case v3ReportOut = "V3ReportOut"
            case v2ReportOut = "V2ReportOut"
            case v1ReportOut = "V1ReportOut"
            case v2LeaveOut = "V2LeaveOut"
        }
    }
}

struct IGMPLogEntry: Codable, Sendable, Identifiable, Hashable {
    let time: String
    let dev: String
    let event: String
    let grpIp: String
    let mode: String
    let numSrc: String
    let srcIp: String
    let ver: String
    let tx: String

    var id: String { "\(time)-\(dev)-\(grpIp)-\(event)-\(tx)" }
}

// MARK: - Timezone & System Clock

struct TimezoneOption: Identifiable, Sendable, Hashable {
    let name: String
    let offsetSeconds: Int
    var id: String { name }

    static let commonZones: [TimezoneOption] = [
        .init(name: "Pacific Time (US, Canada)", offsetSeconds: -28800),
        .init(name: "Mountain Time (US, Canada)", offsetSeconds: -25200),
        .init(name: "Central Time (US, Canada)", offsetSeconds: -21600),
        .init(name: "Eastern Time (US, Canada)", offsetSeconds: -18000),
        .init(name: "Coordinated Universal Time", offsetSeconds: 0),
        .init(name: "Dublin, Edinburgh, Lisbon, London", offsetSeconds: 0),
        .init(name: "Amsterdam, Berlin, Bern, Rome, Stockholm, Vienna", offsetSeconds: 3600),
        .init(name: "Athens, Bucharest, Istanbul", offsetSeconds: 7200),
        .init(name: "Baghdad", offsetSeconds: 10800),
        .init(name: "Abu Dhabi, Muscat", offsetSeconds: 14400),
        .init(name: "Osaka, Sapporo, Tokyo", offsetSeconds: 32400),
        .init(name: "Canberra, Melbourne, Sydney", offsetSeconds: 36000)
    ]
}

struct TimezoneConfig: Codable, Sendable, Hashable {
    var timezone: String
    var daylightSaving: String
    let writable: Bool

    var isDaylightSavingEnabled: Bool {
        get { daylightSaving == "1" }
        set { daylightSaving = newValue ? "1" : "0" }
    }
}

// MARK: - Ping & Traceroute Diagnostics

struct PingStatistics: Codable, Sendable, Hashable {
    let sent: Int
    let receive: Int
    let loss: String
    let min: Double
    let max: Double
    let avg: Double

    enum CodingKeys: String, CodingKey {
        case sent, receive, loss, min, max, avg
    }

    init(sent: Int = 0, receive: Int = 0, loss: String = "0%", min: Double = 0, max: Double = 0, avg: Double = 0) {
        self.sent = sent
        self.receive = receive
        self.loss = loss
        self.min = min
        self.max = max
        self.avg = avg
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sent = (try? c.decode(Int.self, forKey: .sent)) ?? Int((try? c.decode(String.self, forKey: .sent)) ?? "") ?? 0
        receive = (try? c.decode(Int.self, forKey: .receive)) ?? Int((try? c.decode(String.self, forKey: .receive)) ?? "") ?? 0
        loss = (try? c.decode(String.self, forKey: .loss)) ?? "0%"
        min = (try? c.decode(Double.self, forKey: .min)) ?? Double((try? c.decode(String.self, forKey: .min)) ?? "") ?? 0
        max = (try? c.decode(Double.self, forKey: .max)) ?? Double((try? c.decode(String.self, forKey: .max)) ?? "") ?? 0
        avg = (try? c.decode(Double.self, forKey: .avg)) ?? Double((try? c.decode(String.self, forKey: .avg)) ?? "") ?? 0
    }
}

struct PingTestResult: Codable, Sendable, Hashable {
    let result: [String]?
    let statistic: PingStatistics?
    /// `0` = Idle, `1` = Running, `2` = Complete
    let status: Int
    let ipAddr: String?
    let packetSize: String?
    let sourceIp: String?
    let msg: String?

    enum CodingKeys: String, CodingKey {
        case result, statistic, status, msg
        case ipAddr = "ip_addr"
        case packetSize = "packet_size"
        case sourceIp = "source_ip"
    }

    var isRunning: Bool { status == 1 }
    var isComplete: Bool { status == 2 }

    /// Formats the structured JSON ping result into readable terminal output.
    var formattedOutput: String {
        var lines: [String] = []
        if let msg, !msg.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append(msg)
        }
        if let result, !result.isEmpty {
            lines.append(contentsOf: result)
        }
        if let stat = statistic, stat.sent > 0 {
            lines.append("---")
            lines.append("Packets: Sent \(stat.sent), Received \(stat.receive), Loss \(stat.loss)")
            lines.append(String(format: "RTT: min %.2f ms / avg %.2f ms / max %.2f ms", stat.min, stat.avg, stat.max))
        }
        return lines.joined(separator: "\n")
    }
}

enum TracerouteMode: String, CaseIterable, Sendable, Identifiable {
    case icmp
    case udp
    var id: String { rawValue }
    var title: String { rawValue.uppercased() }
}

struct TracerouteResult: Codable, Sendable, Hashable {
    let trace: [String]?
    /// `0` = Idle / Done, `1` = Tracing
    let status: Int
    let ipAddr: String?
    let mode: String?
    let reverseDns: String?
    let version: String?
    let msg1: String?
    let msg2: String?

    enum CodingKeys: String, CodingKey {
        case trace, status, mode, version, msg1, msg2
        case ipAddr = "ip_addr"
        case reverseDns = "reverse_dns"
    }

    var isRunning: Bool { status == 1 }

    var formattedOutput: String {
        var lines: [String] = []
        if let msg1, !msg1.isEmpty { lines.append(msg1) }
        if let msg2, !msg2.isEmpty { lines.append(msg2) }
        if let trace, !trace.isEmpty { lines.append(contentsOf: trace) }
        return lines.joined(separator: "\n")
    }
}

// MARK: - System, Firewall & Web Activity Logs

struct SystemLogEntry: Identifiable, Sendable, Hashable {
    let id: String
    let date: String
    let time: String
    let system: String
    let message: String
}

struct SystemLogConfig: Sendable, Hashable {
    var saveOnReboot: Bool
    var entries: [SystemLogEntry]
}

struct FirewallLogEntry: Identifiable, Sendable, Hashable {
    let id: String
    let timestamp: String
    let details: String
    let sourceIP: String?
    let destinationIP: String?
    let protocolName: String?
    let sourcePort: String?
    let destinationPort: String?
}

struct WebActivityLogEntry: Identifiable, Sendable, Hashable {
    let id: String
    let date: String
    let time: String
    let ipAddress: String
    let website: String
}

struct WebActivityLogConfig: Sendable, Hashable {
    var enabled: Bool
    var entries: [WebActivityLogEntry]
}

// MARK: - TR-069 Status (Read-Only, Secrets Redacted)

enum TR069Manager: String, CaseIterable, Sendable, Identifiable {
    case main
    case supplemental
    var id: String { rawValue }
    var title: String { self == .main ? "Primary ACS" : "Supplemental ACS" }
}

struct TR069Status: Sendable, Hashable {
    let manager: TR069Manager
    let isBootstrapped: Bool
    let connectionRequestURL: String
    let connectionRequestUsername: String
    let lastPeriodicInform: String
    let authenticationFailures: Int
    let acsURL: String
    let acsUsername: String
    let periodicInformEnabled: Bool
    let periodicInformIntervalSeconds: Int
    let boundWANInterface: String
    let stunEnabled: Bool
    let stunServerAddress: String
    let stunServerPort: String
    let stunMinKeepAliveSeconds: Int
    let stunMaxKeepAliveSeconds: Int
    let natDetected: Bool
    let udpConnectionRequestAddress: String
    let otherACSURL: String
    let ipVersion: String
}

// MARK: - One-Tap Router Optimizer

enum OptimizationCategory: String, Sendable, Hashable {
    case wifiPerformance = "Wi-Fi Performance"
    case security = "Security"
    case dnsSpeed = "DNS & Privacy"
    case networkHealth = "Network Hygiene"
}

enum OptimizationSeverity: Int, Sendable, Hashable, Comparable {
    case info = 0
    case recommended = 1
    case high = 2

    static func < (lhs: OptimizationSeverity, rhs: OptimizationSeverity) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    var label: String {
        switch self {
        case .info: return "Tip"
        case .recommended: return "Recommended"
        case .high: return "High Impact"
        }
    }
}

enum OptimizationActionKind: String, Sendable, Hashable {
    case disableLegacy80211b
    case enable5GHz80MHzAndMIMO
    case upgradePrimaryWiFiToWPA2AES
    case switchToCloudflareDNS
    case disableWPS
    case upgradeFirewallToMedium
    case enableARPSpoofProtection
    case enableWMM
}

struct OptimizationIssue: Identifiable, Sendable, Hashable {
    let id: String
    let kind: OptimizationActionKind
    let title: String
    let detail: String
    let currentValue: String
    let targetValue: String
    let category: OptimizationCategory
    let severity: OptimizationSeverity
    let requiresReboot: Bool
}

struct OptimizationReport: Sendable, Hashable {
    let generatedAt: Date
    let score: Int // 0..100
    let issues: [OptimizationIssue]

    var isOptimal: Bool { issues.isEmpty }
    var highImpactCount: Int { issues.filter { $0.severity == .high }.count }

    static let empty = OptimizationReport(generatedAt: Date(), score: 100, issues: [])
}
