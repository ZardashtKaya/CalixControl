import Foundation

// MARK: - Wi-Fi Band

enum WiFiBand: String, CaseIterable, Identifiable, Sendable {
    case band24 = "2dot4g"
    case band5 = "5g"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .band24: return "2.4 GHz"
        case .band5: return "5 GHz"
        }
    }
    var wlBandValue: String {
        switch self {
        case .band24: return "2.4GHz"
        case .band5: return "5GHz"
        }
    }
    var defaultInstanceIndex: Int {
        switch self {
        case .band24: return 1
        case .band5: return 9
        }
    }
    var guestInstanceIndex: Int {
        switch self {
        case .band24: return 2
        case .band5: return 10
        }
    }
}

// MARK: - Wireless Status (All 16 SSIDs)

struct WirelessSSIDStatus: Codable, Sendable, Identifiable, Hashable {
    let ssid: String
    let broadcast: Int?
    let radio: Int?
    let state: Int
    let mode: String
    let frequency: String
    let channelMode: Int?
    let channel: Int
    let secured: Int?
    let secureType: String
    let macAuthFilter: Int?
    let wps: Int?
    let wpsType: String?
    let wmm: Int?
    let wmmApsd: Int?
    let wirelessPacketsSent: Int?
    let wirelessPacketsReceived: Int?
    let wirelessPacketsSentIPv6: Int?
    let wirelessPacketsReceivedIPv6: Int?

    var id: String { "\(frequency)-\(ssid)" }
    var isEnabled: Bool { state == 1 }
    var is5GHz: Bool { frequency.localizedCaseInsensitiveContains("5") }

    enum CodingKeys: String, CodingKey {
        case ssid, broadcast, radio, state, mode, frequency, channelMode, channel, secured, secureType
        case macAuthFilter = "MACAuthFilter"
        case wps, wpsType, wmm
        case wmmApsd = "wmm_apsd"
        case wirelessPacketsSent, wirelessPacketsReceived
        case wirelessPacketsSentIPv6, wirelessPacketsReceivedIPv6
    }
}

// MARK: - Radio Setup & Channels

struct RadioSetupResponse: Codable, Sendable {
    var status: RadioStatus
    let options: RadioOptions?
}

struct RadioStatus: Codable, Sendable, Hashable {
    var instanceIndex: Int
    var enabled: Int
    var mode: String
    var band: Int
    var channel: Int
    var power: Int
    var multicastForwarding: Int?
    var airtimefairness: Int?
    var frameburst: Int?
    var dfs: Int?
    var fcs: Int?
    var mimo: Int?
    var pmf: Int?
    var suppressDfs: Int?

    init(
        instanceIndex: Int,
        enabled: Int,
        mode: String,
        band: Int,
        channel: Int,
        power: Int,
        multicastForwarding: Int? = nil,
        airtimefairness: Int? = nil,
        frameburst: Int? = nil,
        dfs: Int? = nil,
        fcs: Int? = nil,
        mimo: Int? = nil,
        pmf: Int? = nil,
        suppressDfs: Int? = nil
    ) {
        self.instanceIndex = instanceIndex
        self.enabled = enabled
        self.mode = mode
        self.band = band
        self.channel = channel
        self.power = power
        self.multicastForwarding = multicastForwarding
        self.airtimefairness = airtimefairness
        self.frameburst = frameburst
        self.dfs = dfs
        self.fcs = fcs
        self.mimo = mimo
        self.pmf = pmf
        self.suppressDfs = suppressDfs
    }

    enum CodingKeys: String, CodingKey {
        case instanceIndex, enabled, mode, band, channel, power
        case multicastForwarding = "multicast_forwarding"
        case airtimefairness, frameburst, dfs, fcs, mimo, pmf
        case suppressDfs = "suppress_dfs"
    }
}

struct RadioOptions: Codable, Sendable {
    let channel: ChannelMap?
}

struct ChannelMap: Codable, Sendable {
    let mhz20: [ChannelOption]?
    let mhz40: [ChannelOption]?
    let mhz80: [ChannelOption]?
    let mhz20DFS: [ChannelOption]?
    let mhz40DFS: [ChannelOption]?
    let mhz80DFS: [ChannelOption]?

    enum CodingKeys: String, CodingKey {
        case mhz20 = "_20MHz"
        case mhz40 = "_40MHz"
        case mhz80 = "_80MHz"
        case mhz20DFS = "_20MHz_DFS"
        case mhz40DFS = "_40MHz_DFS"
        case mhz80DFS = "_80MHz_DFS"
    }
}

struct ChannelOption: Codable, Sendable, Identifiable, Hashable {
    let label: String
    let value: Int

    var id: Int { value }

    enum CodingKeys: String, CodingKey {
        case label = "l"
        case value = "v"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        value = try container.decode(Int.self, forKey: .value)
        if let str = try? container.decode(String.self, forKey: .label) {
            label = str
        } else if let num = try? container.decode(Int.self, forKey: .label) {
            label = String(num)
        } else {
            label = String(value)
        }
    }

    init(label: String, value: Int) {
        self.label = label
        self.value = value
    }
}

// MARK: - Advanced Radio Setup (Country Code & 802.11v)

struct AdvancedRadioSettings: Codable, Sendable, Hashable {
    var countryCode: String
    let supportedCountries: String
    var non11vEnable: Int

    var supportedCountryList: [String] {
        supportedCountries
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    var isNon11vSteeringEnabled: Bool {
        get { non11vEnable == 1 }
        set { non11vEnable = newValue ? 1 : 0 }
    }

    enum CodingKeys: String, CodingKey {
        case countryCode
        case supportedCountries
        case non11vEnable = "Non_11v_enable"
    }
}

// MARK: - Wireless Analyzer RF Telemetry

struct RadioRFTelemetry: Codable, Sendable, Hashable {
    let wirelessRadio: Int?
    let wirelessMode: String?
    let frequency: String?
    let channelMode: Int?
    let operatingChannel: Int?
    let channelBandwidth: Int?
    /// Raw tenths-of-a-percent (`902` = 90.2%).
    let channelFreeTimeRaw: Int?
    /// Raw tenths-of-a-percent (`75` = 7.5%).
    let channelUtilizationRaw: Int?
    /// Raw tenths-of-a-percent (`23` = 2.3%).
    let channelInterferenceTimeRaw: Int?
    let wirelessPacketsSent: Int?
    let wirelessPacketsReceived: Int?
    let wirelessPacketsDropped: Int?

    var channelFreePercent: Double { Double(channelFreeTimeRaw ?? 0) / 10.0 }
    var channelUtilizationPercent: Double { Double(channelUtilizationRaw ?? 0) / 10.0 }
    var channelInterferencePercent: Double { Double(channelInterferenceTimeRaw ?? 0) / 10.0 }
    var isAutoChannel: Bool { channelMode == 1 }

    enum CodingKeys: String, CodingKey {
        case wirelessRadio = "wireless_radio"
        case wirelessMode = "wireless_mode"
        case frequency
        case channelMode = "channel_mode"
        case operatingChannel = "operating_channel"
        case channelBandwidth = "channel_bandwidth"
        case channelFreeTimeRaw = "channel_free_time"
        case channelUtilizationRaw = "channel_utilization"
        case channelInterferenceTimeRaw = "channel_interference_time"
        case wirelessPacketsSent = "wireless_packets_sent"
        case wirelessPacketsReceived = "wireless_packets_received"
        case wirelessPacketsDropped = "wireless_packets_dropped"
    }
}

// MARK: - Multiple SSIDs & Guest Wi-Fi Configuration

struct SSIDConfig: Codable, Sendable, Identifiable, Hashable {
    let instanceIndex: Int
    var name: String
    var broadcast: Int
    var l2bridge: Int
    var enable: Int
    /// NOTE: Router semantics are inverted! `1` = stations CAN communicate (isolation OFF), `0` = client isolation ON.
    var clientsIsolation: Int
    var splitHorizon: Int?
    var interIsolation: Int?
    var startIP: String?
    var endIP: String?
    var mask: String?
    var gateway: String?
    var rateLimitEnabled: Int?
    var upstreamLimit: Int?
    var downstreamLimit: Int?
    var communitywifi: Int?
    var vlan: Int?
    var pbit: Int?
    var clientLimits: Int?
    var blackLists: String?
    var apasRGGNState: Int?
    var apasVlanID: Int?
    var apasPriority: Int?

    var id: Int { instanceIndex }
    var isPrimary: Bool { instanceIndex == 1 || instanceIndex == 9 }
    var isGuest: Bool { instanceIndex == 2 || instanceIndex == 10 }
    var isBackhaul: Bool { instanceIndex == 16 }
    var isIPTV: Bool { instanceIndex == 11 }
    var band: WiFiBand { instanceIndex <= 8 ? .band24 : .band5 }

    var isEnabled: Bool {
        get { enable == 1 }
        set { enable = newValue ? 1 : 0 }
    }

    var isBroadcastEnabled: Bool {
        get { broadcast == 1 }
        set { broadcast = newValue ? 1 : 0 }
    }

    /// Human-friendly client isolation flag (`true` = isolate wireless clients from each other).
    /// Handles the Calix inverted `clientsIsolation` (`wlAPIsolation`) encoding automatically.
    var isClientIsolationEnabled: Bool {
        get { clientsIsolation == 0 }
        set { clientsIsolation = newValue ? 0 : 1 }
    }

    var isSeparateGuestSubnetEnabled: Bool {
        get { (interIsolation ?? 0) == 1 }
        set { interIsolation = newValue ? 1 : 0 }
    }

    var trimmedGateway: String {
        let g = (gateway ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return g.isEmpty && isGuest ? "192.168.9.1" : g
    }

    var trimmedStartIP: String {
        let s = (startIP ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty && isGuest ? "192.168.9.2" : s
    }

    var trimmedEndIP: String {
        let e = (endIP ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return e.isEmpty && isGuest ? "192.168.9.254" : e
    }

    var trimmedMask: String {
        let m = (mask ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return m.isEmpty && isGuest ? "255.255.255.0" : m
    }

    var roleLabel: String {
        switch instanceIndex {
        case 1, 9: return "Primary"
        case 2, 10: return "Guest"
        case 11: return "IPTV / Video"
        case 16: return "Mesh Backhaul"
        default: return "Operator #\(instanceIndex <= 8 ? instanceIndex - 2 : instanceIndex - 11)"
        }
    }

    enum CodingKeys: String, CodingKey {
        case instanceIndex, name, broadcast, l2bridge, enable, clientsIsolation, splitHorizon, interIsolation
        case startIP, endIP, mask, gateway
        case rateLimitEnabled = "rate_limit_enabled"
        case upstreamLimit = "upstream_limit"
        case downstreamLimit = "downstream_limit"
        case communitywifi, vlan, pbit
        case clientLimits = "client_limits"
        case blackLists = "black_lists"
        case apasRGGNState, apasVlanID, apasPriority
    }
}

// MARK: - Wireless Security (Per SSID)

struct WirelessSecurityEntry: Codable, Sendable, Identifiable, Hashable {
    let instanceIndex: Int
    let name: String
    var authMode: String
    let authType: String?
    var wpaPsk: String
    var wpa: String
    let isCustom: String
    let defaultWpaPsk: String?
    let customWpaPsk: String?
    var serverip: String?
    var secret: String?
    var port: Int?
    var groupKeyInterval: Int?

    var id: Int { instanceIndex }

    enum CodingKeys: String, CodingKey {
        case instanceIndex, name, authMode, authType, wpaPsk, wpa, isCustom, defaultWpaPsk
        case customWpaPsk, serverip, secret, port
        case groupKeyInterval = "group_key_interval"
    }

    init(
        instanceIndex: Int,
        name: String,
        authMode: String,
        authType: String? = nil,
        wpaPsk: String,
        wpa: String,
        isCustom: String = "1",
        defaultWpaPsk: String? = nil,
        customWpaPsk: String? = nil,
        serverip: String? = nil,
        secret: String? = nil,
        port: Int? = nil,
        groupKeyInterval: Int? = nil
    ) {
        self.instanceIndex = instanceIndex
        self.name = name
        self.authMode = authMode
        self.authType = authType
        self.wpaPsk = wpaPsk
        self.wpa = wpa
        self.isCustom = isCustom
        self.defaultWpaPsk = defaultWpaPsk
        self.customWpaPsk = customWpaPsk
        self.serverip = serverip
        self.secret = secret
        self.port = port
        self.groupKeyInterval = groupKeyInterval
    }
}

// MARK: - WMM

struct WMMConfig: Codable, Sendable, Hashable {
    var wlWme: Int
    var wlWmeApsd: Int
}

// MARK: - WPS (Push-Button & Enable State)

struct WPSEnableResponse: Codable, Sendable {
    let enable: Int
}

enum WPSSessionStatus: Int, Sendable, Hashable {
    case failedOrTimeout = 0
    case idleOrInProgress = 1
    case attached = 2
    case overlapError = 3

    var label: String {
        switch self {
        case .failedOrTimeout: return "Failed or Timed Out"
        case .idleOrInProgress: return "Listening for Device..."
        case .attached: return "Wireless Device Connected"
        case .overlapError: return "WPS Session Overlap Error"
        }
    }
}

// MARK: - MAC Authentication Filter (Obfuscated A..K JSON Schema)

enum MACFilterMode: Int, Codable, Sendable, CaseIterable, Identifiable {
    case allow = 0
    case deny = 1

    var id: Int { rawValue }
    var apiValue: String {
        switch self {
        case .allow: return "allow"
        case .deny: return "deny"
        }
    }
    var title: String {
        switch self {
        case .allow: return "Allow Only Listed (Whitelist)"
        case .deny: return "Block Listed (Blacklist)"
        }
    }
}

struct MACFilterDeviceEntry: Codable, Sendable, Identifiable, Hashable {
    let iconIndex: Int
    let hostName: String
    let ipAddress: String
    let macAddress: String
    let connectionType: String
    var inAllowList: Int
    var inDenyList: Int

    var id: String { macAddress.lowercased() }
    var displayName: String {
        let trimmed = hostName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? macAddress.uppercased() : trimmed
    }

    enum CodingKeys: String, CodingKey {
        case iconIndex = "E"
        case hostName = "F"
        case ipAddress = "G"
        case macAddress = "H"
        case connectionType = "I"
        case inAllowList = "J"
        case inDenyList = "K"
    }
}

struct MACFilterSSIDConfig: Codable, Sendable, Identifiable, Hashable {
    let ssidName: String
    let instanceIndex: Int
    var enabled: Int
    var restrictModeRaw: Int
    var devices: [MACFilterDeviceEntry]

    var id: Int { instanceIndex }
    var isEnabled: Bool {
        get { enabled == 1 }
        set { enabled = newValue ? 1 : 0 }
    }
    var mode: MACFilterMode {
        get { MACFilterMode(rawValue: restrictModeRaw) ?? .deny }
        set { restrictModeRaw = newValue.rawValue }
    }
    var activeMACAddresses: [String] {
        switch mode {
        case .allow:
            return devices.filter { $0.inAllowList == 1 }.map(\.macAddress)
        case .deny:
            return devices.filter { $0.inDenyList == 1 }.map(\.macAddress)
        }
    }

    enum CodingKeys: String, CodingKey {
        case ssidName = "A"
        case instanceIndex
        case enabled = "B"
        case restrictModeRaw = "C"
        case devices = "D"
    }
}

// MARK: - Quick Wireless & Community Wi-Fi

struct QuickWirelessStatus: Codable, Sendable {
    let wlEnbl: Int
    let wlRadioEnbl: Int
    let wlSsid: String
    let wlWpaPsk: String?
    let wapMode: Int
    let soniqEnable: Int?

    enum CodingKeys: String, CodingKey {
        case wlEnbl, wlRadioEnbl, wlSsid, wlWpaPsk, wapMode
        case soniqEnable = "SoniqEnable"
    }
}

struct CommunityWiFiConfig: Codable, Sendable, Hashable {
    var enabled: Int
    var primaryTunnelDestinationIP: String
    var circuitIdType: String
    var remoteIdType: String
    var uniqueString: String
    var availableSSIDs: [String]

    enum CodingKeys: String, CodingKey {
        case enabled
        case primaryTunnelDestinationIP = "primary_tunnel_destination_ip"
        case circuitIdType = "circuit_id_type"
        case remoteIdType = "remote_id_type"
        case uniqueString = "unique_string"
        case availableSSIDs = "available_ssids"
    }
}

struct CommunityWiFiStatus: Codable, Sendable, Hashable {
    let primaryTunnelState: String
    let primaryTunnelUptime: String
    let rxPackets: Int
    let txPackets: Int
    let numOfUsers: Int

    enum CodingKeys: String, CodingKey {
        case primaryTunnelState = "primary_tunnel_state"
        case primaryTunnelUptime = "primary_tunnel_uptime"
        case rxPackets = "rx_packets"
        case txPackets = "tx_packets"
        case numOfUsers = "num_of_users"
    }
}
