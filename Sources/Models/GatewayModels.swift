import Foundation

// MARK: - Connection Status

struct ConnectionStatusResponse: Codable, Sendable {
    let connection: ConnectionHealth
    let gateway: [GatewayParam]

    struct ConnectionHealth: Codable, Sendable {
        let wan: LinkState?
        let ipv4: LinkState?
        let ipv6: LinkState?

        init(wan: LinkState?, ipv4: LinkState?, ipv6: LinkState? = nil) {
            self.wan = wan
            self.ipv4 = ipv4
            self.ipv6 = ipv6
        }
    }

    struct LinkState: Codable, Sendable {
        let state: Int
        let color: String
        let connId: String?

        enum CodingKeys: String, CodingKey {
            case state, color
            case connId = "conn_id"
        }

        init(state: Int, color: String, connId: String? = nil) {
            self.state = state
            self.color = color
            self.connId = connId
        }
    }

    struct GatewayParam: Codable, Sendable, Identifiable, Hashable {
        let param: String
        let value: String
        var id: String { param }
    }

    /// Convenience lookup for a gateway parameter by exact or case-insensitive key.
    func gatewayValue(for paramName: String) -> String? {
        gateway.first { $0.param.caseInsensitiveCompare(paramName) == .orderedSame }?
            .value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Internet Status (Mixed String / Int Values)

struct InternetStatusResponse: Codable, Sendable {
    let status: [InternetStatusItem]?
    let settings: [InternetStatusItem]?
    let ipv4Addressing: [InternetStatusItem]?
    let ipv6Addressing: [InternetStatusItem]?
    let dsLite: [InternetStatusItem]?
    let sixRD: [InternetStatusItem]?

    enum CodingKeys: String, CodingKey {
        case status, settings
        case ipv4Addressing = "ipv4_addressing"
        case ipv6Addressing = "ipv6_addressing"
        case dsLite = "ds_lite"
        case sixRD = "_6rd"
    }

    struct InternetStatusItem: Codable, Sendable, Identifiable, Hashable {
        let param: String
        let value: String
        let color: String?

        var id: String { param }

        enum CodingKeys: String, CodingKey {
            case param, value, color
        }

        init(param: String, value: String, color: String? = nil) {
            self.param = param
            self.value = value
            self.color = color
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            param = try container.decode(String.self, forKey: .param)
            color = try container.decodeIfPresent(String.self, forKey: .color)
            if let str = try? container.decode(String.self, forKey: .value) {
                value = str.trimmingCharacters(in: .whitespacesAndNewlines)
            } else if let intVal = try? container.decode(Int.self, forKey: .value) {
                value = String(intVal)
            } else if let dblVal = try? container.decode(Double.self, forKey: .value) {
                value = String(dblVal)
            } else {
                value = ""
            }
        }
    }

    var deviceUptime: String? {
        settings?.first { $0.param.localizedCaseInsensitiveContains("Device Uptime") }?.value
    }

    var linkUptime: String? {
        ipv4Addressing?.first { $0.param.localizedCaseInsensitiveContains("Link Uptime") }?.value
    }

    var activeTCPConnections: Int? {
        settings?.first { $0.param.localizedCaseInsensitiveContains("TCP Connection") }
            .flatMap { Int($0.value) }
    }

    var ipv4PacketsSent: Int? {
        ipv4Addressing?.first { $0.param.localizedCaseInsensitiveContains("Packets Sent") }
            .flatMap { Int($0.value) }
    }

    var ipv4PacketsReceived: Int? {
        ipv4Addressing?.first { $0.param.localizedCaseInsensitiveContains("Packets Received") }
            .flatMap { Int($0.value) }
    }
}

// MARK: - Ethernet / LAN Port Status

struct LANPortStatus: Codable, Sendable, Identifiable, Hashable {
    let type: String
    let rate: String
    let portId: Int
    let packetsSentIPv4: Int
    let packetsReceivedIPv4: Int
    let packetsSentIPv6: Int
    let packetsReceivedIPv6: Int

    var id: Int { portId }
    var displayName: String { "GE\(portId)" }
    var isConnected: Bool { rate.caseInsensitiveCompare("Disconnected") != .orderedSame && !rate.isEmpty }

    enum CodingKeys: String, CodingKey {
        case type, rate
        case portId = "port_id"
        case packetsSentIPv4 = "packetsSent_ipv4"
        case packetsReceivedIPv4 = "packetRecv_ipv4"
        case packetsSentIPv6 = "packetsSent_ipv6"
        case packetsReceivedIPv6 = "packetRecv_ipv6"
    }
}

// MARK: - Hardware Board Capabilities & Identity

struct BoardCapabilities: Codable, Sendable, Hashable {
    let ethPorts: Int
    let fethPorts: Int
    let gethPorts: Int
    let potsPorts: Int
    let rfPorts: Int
    let usbPorts: Int
    let wlPorts: Int
    let wl24Ports: Int
    let wl5Ports: Int
    let wl5Type: String
    let upsSupport: Int
    let gwSupport: Int
    let poeSupport: Int

    var supportsFCSOn5G: Bool { wl5Type.lowercased() == "bcm" }
    var supportsPoE: Bool { poeSupport == 1 }
    var supportsUPS: Bool { upsSupport == 1 }

    enum CodingKeys: String, CodingKey {
        case ethPorts = "eth ports"
        case fethPorts = "feth ports"
        case gethPorts = "geth ports"
        case potsPorts = "pots ports"
        case rfPorts = "rf ports"
        case usbPorts = "usb ports"
        case wlPorts = "wl ports"
        case wl24Ports = "2.4wl ports"
        case wl5Ports = "5wl ports"
        case wl5Type = "5wl type"
        case upsSupport = "ups support"
        case gwSupport = "gw support"
        case poeSupport = "poe support"
    }
}

struct SystemIdentity: Sendable, Hashable {
    let model: String
    let serialNumber: String
    let fsan: String
    let softwareVersion: String
    let wanType: String
    let wanMACAddress: String
    let operationalMode: String
    let managementProtocol: String
    let isSupportSession: Bool
    let isReadOnlySession: Bool
    let supportsSmartActivate: Bool

    var isWAPMode: Bool {
        operationalMode.localizedCaseInsensitiveContains("WAP")
    }
}

// MARK: - Dual-Bank Firmware Images & Upgrade History

struct SoftwareImageStatus: Codable, Sendable, Hashable {
    let activeImage: String
    let image1Status: String
    let image1Version: String
    let image2Status: String
    let image2Version: String

    enum CodingKeys: String, CodingKey {
        case activeImage = "active_image"
        case image1Status = "image1_status"
        case image1Version = "image1_version"
        case image2Status = "image2_status"
        case image2Version = "image2_version"
    }
}

struct UpgradeHistoryResponse: Codable, Sendable {
    let history: [UpgradeHistoryEntry]?
}

struct UpgradeHistoryEntry: Codable, Sendable, Identifiable, Hashable {
    let version: String
    let time: String
    let date: String
    let type: String
    let image: Int
    let status: String

    var id: String { "\(image)-\(version)-\(date)-\(time)" }
}

// MARK: - Active NAT Table & Kernel Routing Table

struct NATTableEntry: Identifiable, Sendable, Hashable {
    let id: String
    let protocolName: String
    let protocolNumber: Int
    let timeoutSeconds: Int
    let state: String?
    let sourceIP: String
    let sourcePort: String
    let destinationIP: String
    let destinationPort: String
}

struct RoutingTableEntry: Identifiable, Sendable, Hashable {
    let id: String
    let destination: String
    let gateway: String
    let netmask: String
    let flags: String
    let metric: String
    let refCount: String
    let interfaceName: String
}

// MARK: - Devices & Associated Clients

enum DeviceIconType: Int, CaseIterable, Codable, Sendable, Identifiable {
    case camera = 0
    case cellPhone = 1
    case computer = 2
    case gamingConsole = 3
    case iPhone = 4
    case iptvSTB = 5
    case ipPhone = 6
    case printer = 7
    case ps3 = 8
    case router = 9
    case satelliteReceiver = 10
    case server = 11
    case videoCamera = 12
    case wii = 13
    case xbox = 14
    case tablet = 15
    case smartTV = 16
    case unhealthy = 17

    var id: Int { rawValue }

    /// Icons selectable by users when editing a device (`0..16`).
    static var selectableCases: [DeviceIconType] {
        allCases.filter { $0 != .unhealthy }
    }

    var label: String {
        switch self {
        case .camera: return "Camera"
        case .cellPhone: return "Cell Phone"
        case .computer: return "Computer"
        case .gamingConsole: return "Gaming Console"
        case .iPhone: return "iPhone"
        case .iptvSTB: return "IPTV Set-Top Box"
        case .ipPhone: return "IP Phone"
        case .printer: return "Printer"
        case .ps3: return "PlayStation"
        case .router: return "Router / AP"
        case .satelliteReceiver: return "Satellite Receiver"
        case .server: return "Server"
        case .videoCamera: return "Video Camera"
        case .wii: return "Nintendo Console"
        case .xbox: return "Xbox"
        case .tablet: return "Tablet / iPad"
        case .smartTV: return "Smart TV"
        case .unhealthy: return "Unhealthy Device"
        }
    }

    var systemImage: String {
        switch self {
        case .camera: return "camera"
        case .cellPhone: return "iphone.gen1"
        case .computer: return "desktopcomputer"
        case .gamingConsole, .ps3, .wii, .xbox: return "gamecontroller"
        case .iPhone: return "iphone"
        case .iptvSTB: return "appletv"
        case .ipPhone: return "phone"
        case .printer: return "printer"
        case .router: return "wifi.router"
        case .satelliteReceiver: return "antenna.radiowaves.left.and.right"
        case .server: return "server.rack"
        case .videoCamera: return "video"
        case .tablet: return "ipad"
        case .smartTV: return "tv"
        case .unhealthy: return "exclamationmark.triangle"
        }
    }
}

struct RouterDevice: Codable, Sendable, Identifiable, Hashable {
    let deviceName: String
    let ipAddress: String
    let macAddress: String
    let interfaceType: String
    let addressSource: String?
    let icon: Int?
    let isActive: Int

    var id: String { "\(macAddress)-\(ipAddress)" }
    var displayName: String {
        let trimmed = deviceName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? ipAddress : trimmed
    }
    var isOnline: Bool { isActive == 1 }
    var isEthernet: Bool { interfaceType.localizedCaseInsensitiveContains("Ethernet") }
    var iconType: DeviceIconType {
        DeviceIconType(rawValue: icon ?? 2) ?? .computer
    }

    init(
        deviceName: String,
        ipAddress: String,
        macAddress: String,
        interfaceType: String,
        addressSource: String?,
        icon: Int? = nil,
        isActive: Int
    ) {
        self.deviceName = deviceName
        self.ipAddress = ipAddress
        self.macAddress = macAddress
        self.interfaceType = interfaceType
        self.addressSource = addressSource
        self.icon = icon
        self.isActive = isActive
    }
}

struct AssociatedDevicesResponse: Codable, Sendable {
    let table: [AssociatedWiFiClient]?
}

struct AssociatedWiFiClient: Codable, Sendable, Identifiable, Hashable {
    let ssid: String
    let name: String?
    let ip: String
    let mac: String
    let `protocol`: String?
    let sigStrength: Int?
    let dsDataRate: Int?
    let usDataRate: Int?
    let txRetries: Int?
    let uptime: Int?
    // Newly decoded live Wireless Analyzer telemetry fields
    let type: Int?
    let status: Int?
    let datarate: Int?
    let stachanutilization: Int?
    let bssTransition: Int?

    var id: String { "\(mac.lowercased())-\(ssid)" }

    /// Active downstream throughput in Mbps (`datarate` is reported in Kbps).
    var throughputMbps: Double? {
        guard let datarate else { return nil }
        return Double(datarate) / 1000.0
    }

    /// Per-station channel airtime utilization percentage (`stachanutilization` is in tenths of a percent).
    var channelUtilizationPercent: Double? {
        guard let stachanutilization else { return nil }
        return Double(stachanutilization) / 10.0
    }

    /// Whether the client advertises 802.11v BSS Transition Management support.
    var supports80211v: Bool { bssTransition == 1 }

    var iconType: DeviceIconType {
        DeviceIconType(rawValue: type ?? 2) ?? .computer
    }

    enum CodingKeys: String, CodingKey {
        case ssid, name, ip, mac, `protocol`, uptime, type, status, datarate, stachanutilization
        case sigStrength = "sig_strength"
        case dsDataRate = "ds_data_rate"
        case usDataRate = "us_data_rate"
        case txRetries = "tx_retries"
        case bssTransition = "bss_transition"
    }
}

/// Client row returned by `wireless_device.cmd` (`action=loadTableData&instanceIndex=<0..15>`).
struct WirelessSSIDClient: Codable, Sendable, Identifiable, Hashable {
    let type: Int?
    let name: String?
    let ip: String
    let mac: String
    let `protocol`: String?
    let status: Int?
    let sigStrength: Int?
    let dsDataRate: Int?
    let usDataRate: Int?

    var id: String { mac.lowercased() }

    enum CodingKeys: String, CodingKey {
        case type, name, ip, mac, `protocol`, status
        case sigStrength = "sig_strength"
        case dsDataRate = "ds_data_rate"
        case usDataRate = "us_data_rate"
    }
}
