import Foundation

// MARK: - DHCP & DNS

struct DNSPreset: Identifiable, Sendable, Hashable {
    let id: String
    let name: String
    let primary: String
    let secondary: String
    let subtitle: String

    static let presets: [DNSPreset] = [
        DNSPreset(id: "cloudflare", name: "Cloudflare", primary: "1.1.1.1", secondary: "1.0.0.1", subtitle: "Fast & Private"),
        DNSPreset(id: "cloudflare_family", name: "Cloudflare Malware", primary: "1.1.1.2", secondary: "1.0.0.2", subtitle: "Malware Blocking"),
        DNSPreset(id: "google", name: "Google", primary: "8.8.8.8", secondary: "8.8.4.4", subtitle: "Global Anycast"),
        DNSPreset(id: "quad9", name: "Quad9", primary: "9.9.9.9", secondary: "149.112.112.112", subtitle: "Security Filtered"),
        DNSPreset(id: "adguard", name: "AdGuard", primary: "94.140.14.14", secondary: "94.140.15.15", subtitle: "Ad & Tracker Blocking")
    ]
}

struct DHCPSettings: Codable, Sendable, Hashable {
    var dhcpEthStart: String
    var dhcpEthEnd: String
    var dhcpLeasedTime: String
    var enblDhcpSrv: String
    var enblDhcpReservation: String
    var ethIpAddress: String
    var ethSubnetMask: String
    var dnsType: String
    var dnsHostName: String
    var dnsDomainName: String
    var dhcpPrimaryDNS: String
    var dhcpSecondaryDNS: String
    // Extended CGI fields (optional for backward compatibility)
    var dhcpSubnetMask: String?
    var enblDhcpCfg: String?
    var dnsIfcsList: String?
    var voiceIp: String?

    var isDHCPEnabled: Bool { enblDhcpSrv == "1" }
    var isCustomDNS: Bool { dnsType == "custom" }
}

struct DHCPReservationResponse: Codable, Sendable {
    let dhcpEnbled: Int?
    let dhcpStart: String?
    let dhcpEnd: String?
    let staticIpLease: [StaticLease]?
}

struct StaticLease: Codable, Sendable, Identifiable, Hashable {
    let mac: String
    let ip: String
    var id: String { "\(mac)-\(ip)" }
}

// MARK: - IPv6 LAN

struct LANIPv6Response: Codable, Sendable {
    let options: LANIPv6Options?
    let setting: LANIPv6Setting?

    struct LANIPv6Options: Codable, Sendable {
        let lanArr: [LANOption]?

        enum CodingKeys: String, CodingKey {
            case lanArr = "lan_arr"
        }
    }

    struct LANOption: Codable, Sendable, Identifiable, Hashable {
        let label: String
        let value: String
        var id: String { value }

        enum CodingKeys: String, CodingKey {
            case label = "l"
            case value = "v"
        }
    }
}

struct LANIPv6Setting: Codable, Sendable, Hashable {
    var lanId: Int?
    var status: String
    var dhcpv6Server: String?
    var nameServerMode: String?
    var minIfaceId: String?
    var maxIfaceId: String?
    var primaryDnsField: String?
    var secondaryDnsField: String?

    enum CodingKeys: String, CodingKey {
        case lanId = "lan_id"
        case status
        case dhcpv6Server = "dhcpv6_server"
        case nameServerMode = "name_server_mode"
        case minIfaceId = "min_iface_id"
        case maxIfaceId = "max_iface_id"
        case primaryDnsField = "primary_dns_field"
        case secondaryDnsField = "secondary_dns_field"
    }
}

// MARK: - DNS Host Mapping (Local Split-Horizon DNS)

struct DNSHostMapping: Codable, Sendable, Identifiable, Hashable {
    let dns: String
    let ip: String

    var id: String { "\(dns.lowercased())-\(ip)" }
}

// MARK: - Dynamic DNS (DynDNS)

struct DynamicDNSConfig: Sendable, Hashable {
    var enabled: Bool
    var username: String
    var password: String
    var hostname: String
    var wanInterface: String
}

// MARK: - Static Routes

struct StaticRouteEntry: Codable, Sendable, Identifiable, Hashable {
    let destIpAddress: String
    let destSubnetMask: String
    let gatewayIpAddress: String
    let label: String?

    var id: String { "\(destIpAddress)/\(destSubnetMask)->\(gatewayIpAddress)" }
    var isSubscriberRoute: Bool { (label ?? "Subscriber") == "Subscriber" }

    enum CodingKeys: String, CodingKey {
        case destIpAddress = "DestIpAddress"
        case destSubnetMask
        case gatewayIpAddress = "GatewayIpAddress"
        case label
    }
}

// MARK: - QoS Classification Rules

enum QoSDirection: String, CaseIterable, Sendable, Identifiable {
    case upstream = "LAN"
    case downstream = "WAN"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .upstream: return "Upstream (LAN → WAN)"
        case .downstream: return "Downstream (WAN → LAN)"
        }
    }
}

enum QoSPriority: String, CaseIterable, Sendable, Identifiable {
    case high
    case medium
    case low
    case bestEffort

    var id: String { rawValue }
    var title: String {
        switch self {
        case .high: return "High"
        case .medium: return "Medium"
        case .low: return "Low"
        case .bestEffort: return "Best Effort"
        }
    }

    func queueKey(for direction: QoSDirection) -> String {
        switch (direction, self) {
        case (.upstream, .high): return "5"
        case (.upstream, .medium): return "6"
        case (.upstream, .low): return "7"
        case (.upstream, .bestEffort): return "8"
        case (.downstream, .high): return "9"
        case (.downstream, .medium): return "10"
        case (.downstream, .low): return "11"
        case (.downstream, .bestEffort): return "12"
        }
    }

    static func from(queueKey: String) -> QoSPriority {
        switch queueKey {
        case "5", "9": return .high
        case "6", "10": return .medium
        case "7", "11": return .low
        default: return .bestEffort
        }
    }
}

struct QoSRule: Identifiable, Sendable, Hashable {
    var ruleName: String
    var direction: QoSDirection
    var dscpCheck: String
    var queueKey: String
    var srcAddr: String
    var srcMask: String
    var srcPortStart: String
    var srcPortEnd: String
    var dstAddr: String
    var dstMask: String
    var dstPortStart: String
    var dstPortEnd: String

    var id: String { "\(ruleName)-\(direction.rawValue)" }
    var priority: QoSPriority { QoSPriority.from(queueKey: queueKey) }
    var dscpLabel: String { Self.dscpMap[dscpCheck]?.uppercased() ?? dscpCheck }

    static let dscpMap: [String: String] = [
        "-1": "default", "32": "cs1", "40": "af11", "48": "af12", "56": "af13",
        "64": "cs2", "72": "af21", "80": "af22", "88": "af23", "96": "cs3",
        "104": "af31", "112": "af32", "120": "af33", "128": "cs4", "136": "af41",
        "144": "af42", "152": "af43", "160": "cs5", "184": "ef", "192": "cs6", "224": "cs7"
    ]
}

// MARK: - IPTV DNS Suffixes

struct IPTVDNSSuffix: Codable, Sendable, Identifiable, Hashable {
    let urlname: String
    var id: String { urlname.lowercased() }
}

// MARK: - Website Blocking, Service Blocking & Scheduled Access

struct WebsiteBlockRule: Identifiable, Sendable, Hashable {
    let ipAddress: String
    let websiteUrl: String

    var id: String { "\(ipAddress)-\(websiteUrl.lowercased())" }
    var appliesToAllDevices: Bool { ipAddress == "0.0.0.0" }
}

struct ServicePortSpec: Identifiable, Sendable, Hashable {
    let protocolName: String
    let portStart: String
    let portEnd: String
    let internalPort: String?

    var id: String { "\(protocolName):\(portStart)-\(portEnd)" }
    var portRangeDisplay: String {
        portStart == portEnd ? portStart : "\(portStart)–\(portEnd)"
    }
}

struct ServiceBlockRule: Identifiable, Sendable, Hashable {
    let ruleName: String
    let isCustom: Bool
    let ports: [ServicePortSpec]

    var id: String { ruleName }
}

struct ServiceBlockAssociation: Identifiable, Sendable, Hashable {
    let ipAddress: String
    let serviceName: String

    var id: String { "\(ipAddress)-\(serviceName)" }
}

struct WeekdayMask: OptionSet, Sendable, Hashable {
    let rawValue: Int

    static let monday    = WeekdayMask(rawValue: 1)
    static let tuesday   = WeekdayMask(rawValue: 2)
    static let wednesday = WeekdayMask(rawValue: 4)
    static let thursday  = WeekdayMask(rawValue: 8)
    static let friday    = WeekdayMask(rawValue: 16)
    static let saturday  = WeekdayMask(rawValue: 32)
    static let sunday    = WeekdayMask(rawValue: 64)
    static let allDays   = WeekdayMask(rawValue: 127)
    static let weekdays: WeekdayMask = [.monday, .tuesday, .wednesday, .thursday, .friday]
    static let weekend: WeekdayMask  = [.saturday, .sunday]

    var shortLabel: String {
        if rawValue == 127 { return "Every Day" }
        if self == .weekdays { return "Weekdays" }
        if self == .weekend { return "Weekends" }
        var parts: [String] = []
        if contains(.monday) { parts.append("Mon") }
        if contains(.tuesday) { parts.append("Tue") }
        if contains(.wednesday) { parts.append("Wed") }
        if contains(.thursday) { parts.append("Thu") }
        if contains(.friday) { parts.append("Fri") }
        if contains(.saturday) { parts.append("Sat") }
        if contains(.sunday) { parts.append("Sun") }
        return parts.isEmpty ? "None" : parts.joined(separator: ", ")
    }
}

struct ScheduleAccessRule: Identifiable, Sendable, Hashable {
    let id: String
    let macAddress: String
    let daysRaw: String
    let startTime: String
    let endTime: String

    /// Formats a minutes-from-midnight integer (`540`) into `"09:00"`.
    static func formatMinutes(_ minutes: Int) -> String {
        let clamped = max(0, min(1440, minutes))
        let h = clamped / 60
        let m = clamped % 60
        return String(format: "%02d:%02d", h, m)
    }
}

struct AppsStatusResponse: Codable, Sendable {
    let scheduleType: String?
}
