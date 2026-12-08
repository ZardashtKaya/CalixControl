import CoreTransferable
import Foundation
import Observation
import UniformTypeIdentifiers

/// `Transferable` file wrapper so SwiftUI views can pass config backups and logs directly to `ShareLink`.
struct RouterExportFile: Transferable, Sendable {
    let data: Data
    let filename: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .data) { item in
            item.data
        }
        .suggestedFileName { item in
            item.filename
        }
    }
}

@MainActor
@Observable
final class RouterStore {
    let client = CalixRouterClient()
    let biometricService = BiometricAuthService()
    let speedMonitor = LANSpeedMonitor()

    // MARK: - Auth, Session & App Lock

    var host: String = KeychainHelper.read(account: "router_host") ?? "192.168.1.1"
    var username: String = KeychainHelper.read(account: "router_user") ?? "support"
    var password: String = KeychainHelper.read(account: "router_pass") ?? ""
    var isAuthenticated = false
    var isBusy = false
    var errorMessage: String?
    var toastMessage: String?

    var biometricLockEnabled: Bool = UserDefaults.standard.bool(forKey: "calix_biometric_lock")
    var isAppLocked: Bool = false

    var availableBiometry: BiometricAuthService.BiometryKind {
        biometricService.availableBiometry()
    }

    var canUseBiometrics: Bool {
        biometricService.canAuthenticate(allowPasscodeFallback: true)
    }

    // MARK: - Dashboard & Live Telemetry

    var connectionStatus: ConnectionStatusResponse?
    var internetStatus: InternetStatusResponse?
    var boardCapabilities: BoardCapabilities?
    var systemIdentity: SystemIdentity?
    var lanPorts: [LANPortStatus] = []
    var ssidStatuses: [WirelessSSIDStatus] = []
    var softwareImages: SoftwareImageStatus?
    var upgradeHistory: [UpgradeHistoryEntry] = []

    // Live LAN / WAN Latency Sparkline Telemetry
    var latencyMeasurements: [LatencyMeasurement] = []
    var isMonitoringLatency = false
    @ObservationIgnored private var latencyTask: Task<Void, Never>?

    var gatewayLatencySamples: [LatencySample] {
        latencyMeasurements.compactMap(\.gatewayChartSample)
    }

    var internetLatencySamples: [LatencySample] {
        latencyMeasurements.compactMap(\.internetChartSample)
    }

    var latencySummary: LatencySummary {
        LANSpeedMonitor.summarize(latencyMeasurements)
    }

    // MARK: - Wi-Fi (2.4 GHz, 5 GHz, Guest / Multi-SSID, WPS, MAC Filter, Analyzer)

    var radio24: RadioSetupResponse?
    var radio5: RadioSetupResponse?
    var radioTelemetry24: RadioRFTelemetry?
    var radioTelemetry5: RadioRFTelemetry?
    var advancedRadio: AdvancedRadioSettings?
    var ssidConfigs24: [SSIDConfig] = []
    var ssidConfigs5: [SSIDConfig] = []
    var security24: [WirelessSecurityEntry] = []
    var security5: [WirelessSecurityEntry] = []
    var wmm24: WMMConfig?
    var wmm5: WMMConfig?
    var wpsEnabled: Bool = false
    var wpsSessionStatus: WPSSessionStatus?
    var isWPSActive: Bool = false
    var macFilters24: [MACFilterSSIDConfig] = []
    var macFilters5: [MACFilterSSIDConfig] = []
    var quickWireless: QuickWirelessStatus?
    var communityWiFiConfig: CommunityWiFiConfig?
    var communityWiFiStatus: CommunityWiFiStatus?

    // MARK: - Devices & Access Control

    var devices: [RouterDevice] = []
    var associatedWiFi: [AssociatedWiFiClient] = []
    var reservations: [StaticLease] = []
    var dhcpReservationPool: DHCPReservationResponse?
    var websiteBlockRules: [WebsiteBlockRule] = []
    var serviceBlockRules: [ServiceBlockRule] = []
    var serviceBlockAssociations: [ServiceBlockAssociation] = []
    var scheduleAccessType: String = "ewi"
    var scheduleAccessRules: [ScheduleAccessRule] = []

    // MARK: - Network, Routing & QoS

    var dhcpSettings: DHCPSettings?
    var lanIPv6: LANIPv6Setting?
    var lanIPv6Options: [LANIPv6Response.LANOption] = []
    var dnsHostMappings: [DNSHostMapping] = []
    var dynamicDNS: DynamicDNSConfig?
    var staticRoutes: [StaticRouteEntry] = []
    var qosEnabled: Bool = false
    var qosRules: [QoSRule] = []
    var iptvDNSSuffixes: [IPTVDNSSuffix] = []

    // MARK: - Security & NAT

    var securityOverview: SecurityOverviewStatus?
    var portForwardRules: [PortForwardRule] = []
    var appForwardRules: [ApplicationForwardRule] = []
    var appForwardAssociations: [ApplicationForwardAssociation] = []
    var dmzConfig: DMZConfig = .disabled
    var upnpConfig: UPnPConfig?
    var firewallConfig: FirewallConfig?
    var arpSpoofConfig: ARPSpoofConfig?
    var adminRemoteConfig: AdminAndRemoteGUIConfig?

    // MARK: - Power-User Tools, Tables, Logs & Diagnostics

    var ledSuppression: LEDSuppressionConfig?
    var stpConfig: STPConfig?
    var algConfig: ALGConfig?
    var igmpConfig: IGMPConfig?
    var igmpStats: IGMPStatsResponse?
    var igmpLogs: [IGMPLogEntry] = []
    var timezoneConfig: TimezoneConfig?
    var routerDateTime: String = ""
    var natTable: [NATTableEntry] = []
    var routingTable: [RoutingTableEntry] = []
    var systemLogs: SystemLogConfig?
    var firewallLogs: [FirewallLogEntry] = []
    var webActivityLogs: WebActivityLogConfig?
    var tr069Status: TR069Status?

    // Diagnostics
    var pingOutput: String = ""
    var pingResult: PingTestResult?
    var isPinging = false
    var tracerouteOutput: String = ""
    var tracerouteResult: TracerouteResult?
    var isTracingRoute = false

    // Exports
    var lastConfigBackup: RouterExportFile?

    // One-Tap Router Optimizer
    var optimizationReport: OptimizationReport = .empty
    var isOptimizing = false

    // MARK: - Computed Helpers

    var hasSavedCredentials: Bool {
        !(KeychainHelper.read(account: "router_pass") ?? "").isEmpty
    }

    var onlineDeviceCount: Int {
        devices.filter(\.isOnline).count
    }

    var allSSIDConfigs: [SSIDConfig] {
        ssidConfigs24 + ssidConfigs5
    }

    var guestSSIDs: [SSIDConfig] {
        allSSIDConfigs.filter(\.isGuest)
    }

    var isGuestWiFiEnabled: Bool {
        guestSSIDs.contains(where: \.isEnabled)
    }

    var isLEDStealthEnabled: Bool {
        ledSuppression?.isStealthActive ?? false
    }

    var isScheduleManagedByMobileApp: Bool {
        scheduleAccessType.lowercased() == "map"
    }

    // MARK: - Lifecycle & Auth

    func signIn(saveCredentials: Bool = true) async {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }

        do {
            try await client.configure(host: host, username: username, password: password)
            try await client.login()
            if saveCredentials {
                KeychainHelper.save(host, account: "router_host")
                KeychainHelper.save(username, account: "router_user")
                KeychainHelper.save(password, account: "router_pass")
            }
            isAuthenticated = true
            isAppLocked = false
            await refreshAll()
        } catch {
            isAuthenticated = false
            errorMessage = error.localizedDescription
        }
    }

    func signOut(clearSaved: Bool = false) {
        stopLatencyMonitoring()
        isAuthenticated = false
        isAppLocked = false
        Task { await client.clearSessionCookies() }
        if clearSaved {
            KeychainHelper.delete(account: "router_pass")
            password = ""
        }
    }

    func setBiometricLockEnabled(_ enabled: Bool) {
        biometricLockEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: "calix_biometric_lock")
        if !enabled {
            isAppLocked = false
        }
    }

    func lockIfBiometricEnabled() {
        if biometricLockEnabled && isAuthenticated {
            isAppLocked = true
        }
    }

    @discardableResult
    func unlockWithBiometrics(reason: String = "Unlock CalixControl to manage your gateway") async -> Bool {
        do {
            let ok = try await biometricService.authenticate(reason: reason, allowPasscodeFallback: true)
            if ok {
                isAppLocked = false
            }
            return ok
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    /// Authenticates via Face ID / Touch ID and automatically signs into the router using Keychain credentials.
    func signInWithBiometrics() async {
        guard hasSavedCredentials else {
            errorMessage = "No saved router password in Keychain."
            return
        }
        let unlocked = await unlockWithBiometrics(reason: "Sign in to your Calix gateway with \(availableBiometry.displayName)")
        if unlocked {
            host = KeychainHelper.read(account: "router_host") ?? host
            username = KeychainHelper.read(account: "router_user") ?? username
            password = KeychainHelper.read(account: "router_pass") ?? password
            await signIn(saveCredentials: false)
        }
    }

    // MARK: - Live Latency Monitoring

    func startLatencyMonitoring(interval: Duration = .seconds(2), includeInternetProbe: Bool = true) {
        guard latencyTask == nil else { return }
        isMonitoringLatency = true
        let targetHost = host
        let monitor = speedMonitor

        latencyTask = Task { [weak self] in
            let stream = monitor.monitorStream(
                gatewayHost: targetHost,
                interval: interval,
                includeInternetProbe: includeInternetProbe
            )
            for await measurement in stream {
                guard let self, !Task.isCancelled else { break }
                self.appendLatencyMeasurement(measurement)
            }
            await MainActor.run { [weak self] in
                self?.isMonitoringLatency = false
                self?.latencyTask = nil
            }
        }
    }

    func stopLatencyMonitoring() {
        latencyTask?.cancel()
        latencyTask = nil
        isMonitoringLatency = false
    }

    func measureLatencyNow(includeInternetProbe: Bool = true) async {
        let sample = await speedMonitor.measureOnce(
            gatewayHost: host,
            includeInternetProbe: includeInternetProbe
        )
        appendLatencyMeasurement(sample)
    }

    private func appendLatencyMeasurement(_ measurement: LatencyMeasurement) {
        latencyMeasurements.append(measurement)
        if latencyMeasurements.count > 40 {
            latencyMeasurements.removeFirst(latencyMeasurements.count - 40)
        }
    }

    // MARK: - Domain Refresh Orchestrators

    func refreshAll() async {
        isBusy = true
        errorMessage = nil
        defer {
            isBusy = false
            recomputeOptimizationReport()
        }

        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.refreshDashboard() }
            group.addTask { await self.refreshWiFi(band: .band24) }
            group.addTask { await self.refreshWiFi(band: .band5) }
            group.addTask { await self.refreshWiFiExtras() }
            group.addTask { await self.refreshDevices() }
            group.addTask { await self.refreshNetwork() }
            group.addTask { await self.refreshSecurity() }
            group.addTask { await self.refreshSystemExtras() }
        }
    }

    func refreshDashboard() async {
        do {
            async let conn = client.fetchConnectionStatus()
            async let ssids = client.fetchWirelessStatus()
            connectionStatus = try await conn
            ssidStatuses = try await ssids
        } catch {
            errorMessage = error.localizedDescription
        }

        // Extended telemetry (gracefully tolerate firmware/account differences)
        async let internet = try? client.fetchInternetStatus()
        async let ports = try? client.fetchLANPortStatuses()
        async let identity = try? client.fetchSystemIdentity()
        async let caps = try? client.fetchBoardCapabilities()
        async let sw = try? client.fetchSoftwareImages()

        if let val = await internet { internetStatus = val }
        if let val = await ports { lanPorts = val }
        if let val = await identity { systemIdentity = val }
        if let val = await caps { boardCapabilities = val }
        if let val = await sw { softwareImages = val }
    }

    func refreshWiFi(band: WiFiBand) async {
        do {
            async let radio = client.fetchRadioSetup(band: band)
            async let sec = client.fetchSecurity(band: band)
            async let wmm = client.fetchWMM(band: band)
            let (r, s, w) = try await (radio, sec, wmm)
            switch band {
            case .band24:
                radio24 = r
                security24 = s
                wmm24 = w
            case .band5:
                radio5 = r
                security5 = s
                wmm5 = w
            }
        } catch {
            errorMessage = error.localizedDescription
        }

        // Multi-SSID, MAC Filter & RF Analyzer telemetry for this band
        async let ssids = try? client.fetchSSIDConfigs(band: band)
        async let macs = try? client.fetchMACFilters(band: band)
        async let rf = try? client.fetchRadioRFTelemetry(band: band)

        switch band {
        case .band24:
            if let v = await ssids { ssidConfigs24 = v }
            if let v = await macs { macFilters24 = v }
            if let v = await rf { radioTelemetry24 = v }
        case .band5:
            if let v = await ssids { ssidConfigs5 = v }
            if let v = await macs { macFilters5 = v }
            if let v = await rf { radioTelemetry5 = v }
        }

        recomputeOptimizationReport()
    }

    func refreshWiFiExtras() async {
        async let adv = try? client.fetchAdvancedRadioSettings()
        async let wps = try? client.fetchWPSEnabled()
        async let quick = try? client.fetchQuickWireless()
        async let communityCfg = try? client.fetchCommunityWiFiConfig()
        async let communitySt = try? client.fetchCommunityWiFiStatus()

        if let v = await adv { advancedRadio = v }
        if let v = await wps { wpsEnabled = v }
        if let v = await quick { quickWireless = v }
        if let v = await communityCfg { communityWiFiConfig = v }
        if let v = await communitySt { communityWiFiStatus = v }
        recomputeOptimizationReport()
    }

    func refreshDevices() async {
        do {
            async let devs = client.fetchDevices()
            async let assoc = client.fetchAssociatedWiFiClients()
            async let res = client.fetchDHCPReservations()
            devices = try await devs
            associatedWiFi = try await assoc
            let reservationResp = try await res
            dhcpReservationPool = reservationResp
            reservations = reservationResp.staticIpLease ?? []
        } catch {
            errorMessage = error.localizedDescription
        }

        await refreshAccessControls()
    }

    func refreshAccessControls() async {
        async let webRules = try? client.fetchWebsiteBlockRules()
        async let svcRules = try? client.fetchServiceBlockRules()
        async let svcAssocs = try? client.fetchServiceBlockAssociations()
        async let schedType = try? client.fetchScheduleAccessType()
        async let schedRules = try? client.fetchScheduleAccessRules()

        if let v = await webRules { websiteBlockRules = v }
        if let v = await svcRules { serviceBlockRules = v }
        if let v = await svcAssocs { serviceBlockAssociations = v }
        if let v = await schedType { scheduleAccessType = v }
        if let v = await schedRules { scheduleAccessRules = v }
    }

    func refreshNetwork() async {
        do {
            async let dhcp = client.fetchDHCPSettings()
            async let ipv6 = client.fetchLANIPv6()
            async let qos = client.fetchQoSEnabled()
            dhcpSettings = try await dhcp
            let ipv6Resp = try await ipv6
            lanIPv6 = ipv6Resp.setting
            lanIPv6Options = ipv6Resp.options?.lanArr ?? []
            qosEnabled = try await qos
        } catch {
            errorMessage = error.localizedDescription
        }

        async let dnsHosts = try? client.fetchDNSHostMappings()
        async let ddns = try? client.fetchDynamicDNS()
        async let routes = try? client.fetchStaticRoutes()
        async let qRules = try? client.fetchQoSRules()
        async let iptv = try? client.fetchIPTVDNSSuffixes()

        if let v = await dnsHosts { dnsHostMappings = v }
        if let v = await ddns { dynamicDNS = v }
        if let v = await routes { staticRoutes = v }
        if let v = await qRules { qosRules = v }
        if let v = await iptv { iptvDNSSuffixes = v }

        recomputeOptimizationReport()
    }

    func refreshSecurity() async {
        async let overview = try? client.fetchSecurityOverview()
        async let pf = try? client.fetchPortForwardRules()
        async let appRules = try? client.fetchApplicationForwardRules()
        async let appAssocs = try? client.fetchApplicationForwardAssociations()
        async let dmz = try? client.fetchDMZConfig()
        async let upnp = try? client.fetchUPnPConfig()
        async let fw = try? client.fetchFirewallConfig()
        async let arp = try? client.fetchARPSpoofConfig()
        async let admin = try? client.fetchAdminAndRemoteGUIConfig()

        if let v = await overview { securityOverview = v }
        if let v = await pf { portForwardRules = v }
        if let v = await appRules { appForwardRules = v }
        if let v = await appAssocs { appForwardAssociations = v }
        if let v = await dmz { dmzConfig = v }
        if let v = await upnp { upnpConfig = v }
        if let v = await fw { firewallConfig = v }
        if let v = await arp { arpSpoofConfig = v }
        if let v = await admin { adminRemoteConfig = v }

        recomputeOptimizationReport()
    }

    func refreshSystemExtras() async {
        async let led = try? client.fetchLEDSuppression()
        async let stp = try? client.fetchSTPConfig()
        async let alg = try? client.fetchALGConfig()
        async let igmp = try? client.fetchIGMPConfig()
        async let tz = try? client.fetchTimezone()
        async let dt = try? client.fetchRouterDateTime()
        async let tr69 = try? client.fetchTR069Status(manager: .main)
        async let history = try? client.fetchUpgradeHistory()

        if let v = await led { ledSuppression = v }
        if let v = await stp { stpConfig = v }
        if let v = await alg { algConfig = v }
        if let v = await igmp { igmpConfig = v }
        if let v = await tz { timezoneConfig = v }
        if let v = await dt { routerDateTime = v }
        if let v = await tr69 { tr069Status = v }
        if let v = await history { upgradeHistory = v }
    }

    func refreshTablesAndLogs() async {
        isBusy = true
        defer { isBusy = false }

        async let nat = try? client.fetchNATTable()
        async let routes = try? client.fetchRoutingTable()
        async let sysLog = try? client.fetchSystemLogs()
        async let fwLog = try? client.fetchFirewallLogs()
        async let webLog = try? client.fetchWebActivityLogs()
        async let mcStats = try? client.fetchIGMPStats()
        async let mcLog = try? client.fetchIGMPLogs()

        if let v = await nat { natTable = v }
        if let v = await routes { routingTable = v }
        if let v = await sysLog { systemLogs = v }
        if let v = await fwLog { firewallLogs = v }
        if let v = await webLog { webActivityLogs = v }
        if let v = await mcStats { igmpStats = v }
        if let v = await mcLog { igmpLogs = v }
    }

    // MARK: - Toast & Error Helpers

    func clearError() {
        errorMessage = nil
    }

    func showToast(_ message: String) {
        toastMessage = message
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            if self?.toastMessage == message {
                self?.toastMessage = nil
            }
        }
    }

    func performMutation(
        successMessage: String? = nil,
        _ work: () async throws -> Void
    ) async -> Bool {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            try await work()
            if let successMessage {
                showToast(successMessage)
            }
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}
