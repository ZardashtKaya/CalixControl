import Foundation

// MARK: - Port Forwarding

struct PortForwardRule: Identifiable, Sendable, Hashable {
    var protocolName: String // "TCP", "UDP", "TCP/UDP"
    var localIpAddress: String
    var localPortStart: Int
    var localPortEnd: Int
    var remoteIpAddress: String // "" or "0.0.0.0" = Any
    var remotePortStart: Int
    var remotePortEnd: Int

    var id: String {
        "\(protocolName)-\(localIpAddress)-\(localPortStart)-\(localPortEnd)-\(remoteIpAddress)-\(remotePortStart)-\(remotePortEnd)"
    }

    var localPortDisplay: String {
        localPortStart == localPortEnd ? "\(localPortStart)" : "\(localPortStart)–\(localPortEnd)"
    }

    var remotePortDisplay: String {
        remotePortStart == remotePortEnd ? "\(remotePortStart)" : "\(remotePortStart)–\(remotePortEnd)"
    }

    var remoteScopeDisplay: String {
        let trimmed = remoteIpAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        return (trimmed.isEmpty || trimmed == "0.0.0.0") ? "Any Remote IP" : trimmed
    }

    /// System-reserved TCP ports rejected by Calix 844G-1 GUI.
    static let reservedTCPPorts: Set<Int> = [8080, 30005, 30006, 30007]
}

// MARK: - Application Forwarding

struct ApplicationForwardRule: Identifiable, Sendable, Hashable {
    let categoryName: String
    let ruleName: String
    let isCustom: Bool
    let ports: [ServicePortSpec]

    var id: String { "\(categoryName)-\(ruleName)" }
}

struct ApplicationForwardAssociation: Identifiable, Sendable, Hashable {
    let ipAddress: String
    let ruleName: String

    var id: String { "\(ipAddress)-\(ruleName)" }
}

// MARK: - DMZ Hosting

struct DMZConfig: Sendable, Hashable {
    let isEnabled: Bool
    let hostIP: String

    static let disabled = DMZConfig(isEnabled: false, hostIP: "")
}

// MARK: - UPnP & Active Port Mappings

struct UPnPMapping: Identifiable, Sendable, Hashable {
    let internalIP: String
    let externalPortStart: String
    let externalPortEnd: String
    let internalPortStart: String
    let internalPortEnd: String
    let protocolName: String

    var id: String {
        "\(internalIP)-\(externalPortStart)-\(externalPortEnd)-\(internalPortStart)-\(internalPortEnd)-\(protocolName)"
    }

    var externalPortDisplay: String {
        externalPortStart == externalPortEnd ? externalPortStart : "\(externalPortStart)–\(externalPortEnd)"
    }

    var internalPortDisplay: String {
        internalPortStart == internalPortEnd ? internalPortStart : "\(internalPortStart)–\(internalPortEnd)"
    }
}

struct UPnPConfig: Sendable, Hashable {
    var enabled: Bool
    var natTraversalEnabled: Bool
    var activeMappings: [UPnPMapping]
}

// MARK: - Firewall Settings, Stealth Mode & 52-Service Catalog

enum FirewallLevel: String, CaseIterable, Sendable, Identifiable {
    case basic = "Basic"
    case low = "Low"
    case medium = "Medium"
    case high = "High"

    var id: String { rawValue }

    var summary: String {
        switch self {
        case .basic: return "Security Off — No active port filtering"
        case .low: return "Blocks Windows RPC/SMB inbound only"
        case .medium: return "Blocks most unsolicited inbound traffic (Recommended)"
        case .high: return "Strict inbound filtering including DNS & SIP"
        }
    }
}

struct FirewallServiceDefinition: Identifiable, Sendable, Hashable {
    let key: String
    let name: String
    let category: String
    let ports: String
    let lowIn: Bool
    let lowOut: Bool
    let medIn: Bool
    let medOut: Bool
    let highIn: Bool
    let highOut: Bool

    var id: String { key }

    func defaultBlocked(for level: FirewallLevel) -> (inbound: Bool, outbound: Bool) {
        switch level {
        case .basic: return (false, false)
        case .low: return (lowIn, lowOut)
        case .medium: return (medIn, medOut)
        case .high: return (highIn, highOut)
        }
    }

    /// Complete 52-service Calix 844G-1 firewall table (exact case-sensitive keys).
    static let catalog: [FirewallServiceDefinition] = [
        .init(key: "directx", name: "DirectX", category: "Multimedia Control", ports: "2300–2400, 47624, 6073 UDP", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "stb1", name: "DirectTV STB 1", category: "Multimedia Service", ports: "27161–27163", lowIn: false, lowOut: false, medIn: false, medOut: false, highIn: false, highOut: false),
        .init(key: "stb2", name: "DirectTV STB 2", category: "Multimedia Service", ports: "27164–27166", lowIn: false, lowOut: false, medIn: false, medOut: false, highIn: false, highOut: false),
        .init(key: "stb3", name: "DirectTV STB 3", category: "Multimedia Service", ports: "27167–27169", lowIn: false, lowOut: false, medIn: false, medOut: false, highIn: false, highOut: false),
        .init(key: "dns", name: "DNS", category: "Domain Name Service", ports: "53 TCP/UDP", lowIn: false, lowOut: false, medIn: false, medOut: false, highIn: true, highOut: false),
        .init(key: "ftp", name: "FTP", category: "File Transfer", ports: "20, 21", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "ftps", name: "FTPS", category: "Secure File Transfer", ports: "990", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "gmail", name: "Gmail", category: "Mail Service", ports: "995, 465", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "h323", name: "H.323", category: "Video", ports: "1720", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "http", name: "HTTP", category: "Web Service", ports: "80", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "https", name: "HTTPS", category: "Secure Web Service", ports: "443", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "icmp1", name: "ICMP Echo Request", category: "Web Service", ports: "IPv4 Type 8 / IPv6 Type 128", lowIn: false, lowOut: false, medIn: false, medOut: false, highIn: false, highOut: false),
        .init(key: "icmp2", name: "ICMP Echo Reply", category: "Web Service", ports: "IPv4 Type 0 / IPv6 Type 129", lowIn: false, lowOut: false, medIn: false, medOut: false, highIn: false, highOut: false),
        .init(key: "icmp3", name: "ICMP TTL Expire", category: "Web Service", ports: "IPv4 Type 11 / IPv6 Type 3", lowIn: false, lowOut: false, medIn: false, medOut: false, highIn: false, highOut: false),
        .init(key: "icmp4", name: "ICMP Trace Route", category: "Web Service", ports: "Windows Traceroute", lowIn: false, lowOut: false, medIn: false, medOut: false, highIn: false, highOut: false),
        .init(key: "imap", name: "IMAP", category: "Mail Service", ports: "143", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "imaps", name: "IMAPS", category: "Mail Service", ports: "993", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "ipp", name: "IPP", category: "Remote Printing", ports: "631", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "ipsec", name: "IPsec", category: "VPN Service", ports: "50, 51–500 UDP", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "irc", name: "IRC", category: "Chat Service", ports: "113, 194, 1024–1034, 6661–7000", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "l2tp", name: "L2TP", category: "VPN Service", ports: "1701 UDP", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "msn_gaming", name: "MSN Gaming", category: "Gaming Service", ports: "28800–29100 TCP/UDP", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "mysql", name: "MySQL", category: "Database Management", ports: "3306", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "nntp", name: "NNTP", category: "Newsgroup", ports: "119", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "NTP", name: "NTP", category: "Network Time", ports: "123", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "oracle", name: "Oracle SQL", category: "Database Management", ports: "66, 1525", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "pcanywhere", name: "PC Anywhere", category: "Remote Management", ports: "66, 1525, 5631, 5532", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "pptp", name: "PPTP", category: "VPN Service", ports: "GRE, 1723", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "pop3", name: "POP3", category: "Mail Service", ports: "110", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "pop3s", name: "POP3S", category: "Secure Mail Service", ports: "995", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "ps23", name: "PlayStation (PS2/PS3)", category: "Game Console", ports: "4658–4659 TCP/UDP", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "rip", name: "RIP", category: "Web Service", ports: "520 UDP", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "realav", name: "Real A/V", category: "Audio/Video", ports: "7070", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "realserver", name: "Real Server / QuickTime", category: "Audio/Video", ports: "7070, 6970–7170 UDP", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "rtp", name: "RTP", category: "Remote Transfer Protocol", ports: "1634–16482 TCP", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "sftp", name: "SFTP", category: "Secure File Transfer", ports: "22, 115", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "sip", name: "SIP", category: "Session Control", ports: "5060, 5063 TCP/UDP", lowIn: false, lowOut: false, medIn: false, medOut: false, highIn: true, highOut: false),
        .init(key: "sling", name: "SlingBox", category: "Media Service", ports: "5001", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "smtp", name: "SMTP", category: "Mail Service", ports: "25", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "SQL", name: "SQL", category: "Database Management", ports: "1433", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "ssh", name: "SSH", category: "Secure Remote Management", ports: "22", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "t120", name: "T.120", category: "Conferencing Service", ports: "1503", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "telnet", name: "Telnet", category: "Remote Management", ports: "23", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "vnc", name: "VNC", category: "Remote Management", ports: "5500, 5800–5801, 5900–5901", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "wm", name: "Windows Messaging", category: "Windows Messaging", ports: "1024–1030 TCP", lowIn: true, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "ws", name: "Windows Service", category: "Windows Service", ports: "135–139, 445, 1434", lowIn: true, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "xbox", name: "Xbox", category: "Game Console", ports: "53, 88 UDP, 3074", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "xbox2", name: "Xbox 360 #2", category: "Game Console", ports: "15980 TCP", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "xbox3", name: "Xbox 360 #3", category: "Game Console", ports: "24687 TCP/UDP", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "xboxk", name: "Xbox 360 Kinect", category: "Game Console", ports: "1863 TCP/UDP", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "yahoo", name: "Yahoo Messenger", category: "Chat Service", ports: "500–5010, 5050, 5100, 6600–6699", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false),
        .init(key: "all_other_ports", name: "All Other Ports", category: "All Other Ports", ports: "All unlisted ports", lowIn: false, lowOut: false, medIn: true, medOut: false, highIn: true, highOut: false)
    ]
}

struct FirewallServiceRuleState: Identifiable, Sendable, Hashable {
    let key: String
    var blockInbound: Bool
    var blockOutbound: Bool

    var id: String { key }
}

struct FirewallConfig: Sendable, Hashable {
    var level: FirewallLevel
    var stealthMode: Bool
    var serviceRules: [String: FirewallServiceRuleState]

    /// Applies preset inbound/outbound defaults for a selected `FirewallLevel`.
    mutating func applyPreset(for newLevel: FirewallLevel) {
        level = newLevel
        var updated: [String: FirewallServiceRuleState] = [:]
        for def in FirewallServiceDefinition.catalog {
            let pair = def.defaultBlocked(for: newLevel)
            updated[def.key] = FirewallServiceRuleState(
                key: def.key,
                blockInbound: pair.inbound,
                blockOutbound: pair.outbound
            )
        }
        serviceRules = updated
    }

    /// Serializes all 52 services into the exact `firewallInfo` wire format required by `advancedsetup_firewallsettings.cmd`.
    func serializedFirewallInfo() -> String {
        FirewallServiceDefinition.catalog.map { def in
            let state: (Bool, Bool)
            if level == .basic {
                state = (false, false)
            } else if let custom = serviceRules[def.key] {
                state = (custom.blockInbound, custom.blockOutbound)
            } else {
                state = def.defaultBlocked(for: level)
            }
            return "\(def.key)_in:\(state.0 ? "1" : "0")|\(def.key)_out:\(state.1 ? "1" : "0")"
        }.joined(separator: "|")
    }
}

// MARK: - ARP Spoof Protection

struct ARPSpoofConfig: Codable, Sendable, Hashable {
    var enabled: Int

    var isEnabled: Bool {
        get { enabled == 1 }
        set { enabled = newValue ? 1 : 0 }
    }
}

// MARK: - Admin Access, Remote GUI & Security Overview

struct AdminAndRemoteGUIConfig: Sendable, Hashable {
    var adminCredentialsRequired: Bool
    var adminUserName: String
    var supportUserName: String
    var remoteGUIEnabled: Bool
    var supportRemoteGUIEnabled: Bool
    var remoteGUIPort: String
    var remoteGUIPortUPnPConflict: Bool
    var readOnlySubscriberMode: Bool
    var wanIPv4Address: String
    var wanIPv6Address: String

    var remoteIPv4URL: String? {
        guard !wanIPv4Address.isEmpty, !remoteGUIPort.isEmpty else { return nil }
        let scheme = remoteGUIPort == "8443" ? "https" : "http"
        return "\(scheme)://\(wanIPv4Address):\(remoteGUIPort)"
    }
}

struct SecurityOverviewStatus: Sendable, Hashable {
    let firewallLevel: FirewallLevel
    let isNATEnabled: Bool
    let isUPnPEnabled: Bool
    let dmz: DMZConfig
    let activeUPnPMappings: [UPnPMapping]
    let portForwardSummaryCount: Int
    let appForwardSummaryCount: Int
}
