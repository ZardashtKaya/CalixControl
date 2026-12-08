import Foundation

extension CalixRouterClient {

    // MARK: - Wireless Status & Analyzer Telemetry

    func fetchWirelessStatus() async throws -> [WirelessSSIDStatus] {
        try await postJSON("wlinfo.cmd", params: ["action": "get_status"])
    }

    func fetchWirelessClients(ssidInstanceIndex: Int) async throws -> [WirelessSSIDClient] {
        try await postJSONArrayOrEmpty("wireless_device.cmd", params: [
            "action": "loadTableData",
            "instanceIndex": String(ssidInstanceIndex)
        ])
    }

    func fetchRadioRFTelemetry(band: WiFiBand) async throws -> RadioRFTelemetry {
        let idx = band == .band24 ? "1" : "2"
        return try await postJSON("wlinfo.cmd", params: [
            "action": "get_radio_status",
            "frequency": band.rawValue,
            "idx": idx
        ])
    }

    /// Fetches associated Wi-Fi clients for a single radio band (`2dot4g` or `5g`).
    func fetchAssociatedWiFiClients(band: WiFiBand) async throws -> [AssociatedWiFiClient] {
        let idx = band == .band24 ? "1" : "2"
        let resp: AssociatedDevicesResponse = try await postJSON("wlinfo.cmd", params: [
            "action": "get_radio_associated_devices",
            "frequency": band.rawValue,
            "idx": idx
        ])
        return resp.table ?? []
    }

    /// Fetches associated Wi-Fi clients across BOTH 2.4 GHz AND 5 GHz radios concurrently.
    /// (Calling `get_radio_associated_devices` without `frequency` silently omits 5 GHz clients.)
    func fetchAssociatedWiFiClients() async throws -> [AssociatedWiFiClient] {
        async let clients24 = fetchAssociatedWiFiClients(band: .band24)
        async let clients5 = fetchAssociatedWiFiClients(band: .band5)
        let (c24, c5) = try await (clients24, clients5)
        return c24 + c5
    }

    // MARK: - Radio Setup (2.4 GHz & 5 GHz) & Advanced Radio

    func fetchRadioSetup(band: WiFiBand) async throws -> RadioSetupResponse {
        try await postJSON("wlinfo.cmd", params: [
            "action": "get_radio_setup",
            "frequency": band.rawValue
        ])
    }

    func saveRadioSetup(band: WiFiBand, status: RadioStatus) async throws {
        var bandwidth = status.band
        var mimo = status.mimo ?? 1
        switch band {
        case .band24:
            if !status.mode.contains("n") {
                bandwidth = 20
            }
        case .band5:
            if status.mode != "ac" && bandwidth == 80 {
                bandwidth = 40
            }
            if status.mode == "n" {
                mimo = 0
            }
        }

        var params: [String: String] = [
            "wlRadioEnbl": String(status.enabled),
            "wlBand": band.wlBandValue,
            "wlBandwidth": String(bandwidth),
            "wlChannel": String(status.channel),
            "wlTxPwrPcnt": String(status.power),
            "wlMode": status.mode,
            "instanceIndex": String(status.instanceIndex),
            "wlHasWmf": band == .band5 ? "1" : String(status.multicastForwarding ?? 1)
        ]

        switch band {
        case .band24:
            params["wlFrameBurst"] = String(status.frameburst ?? 1)
            params["wlatf"] = String(status.airtimefairness ?? 1)
        case .band5:
            params["dfs"] = String(status.dfs ?? 0)
            params["fcs"] = String(status.fcs ?? 0)
            params["mimo"] = String(mimo)
            params["pmf"] = String(status.pmf ?? 0)
        }

        _ = try await postText("wireless_radiosetup.wl", params: params)
    }

    func fetchAdvancedRadioSettings() async throws -> AdvancedRadioSettings {
        try await postJSON("wlinfo.cmd", params: ["action": "get_radio_setup_advance"])
    }

    func saveAdvancedRadioSettings(_ settings: AdvancedRadioSettings) async throws {
        _ = try await postText("wladv.cmd", params: [
            "countryCode": settings.countryCode,
            "Non_11v_enable": String(settings.non11vEnable)
        ])
    }

    // MARK: - Multiple SSIDs & Guest Wi-Fi

    func fetchSSIDConfigs(band: WiFiBand) async throws -> [SSIDConfig] {
        try await postJSON("wlinfo.cmd", params: [
            "action": "get_ssid_setup",
            "frequency": band.rawValue
        ])
    }

    func saveSSIDConfig(_ config: SSIDConfig) async throws {
        var params: [String: String] = [
            "instanceIndex": String(config.instanceIndex),
            "wlEnbl": String(config.enable)
        ]

        if config.enable == 1 {
            params["wlBroadcast"] = String(config.broadcast)
            params["wlSsid"] = config.name.trimmingCharacters(in: .whitespacesAndNewlines)
            params["wlAPIsolation"] = String(config.clientsIsolation)
            params["l2bridge"] = String(config.l2bridge)
            if let splitHorizon = config.splitHorizon {
                params["splitHorizon"] = String(splitHorizon)
            }

            if !config.isPrimary {
                let interIso = config.l2bridge == 1 ? 0 : (config.interIsolation ?? 0)
                params["wlInterIsolation"] = String(interIso)
                if interIso == 1 {
                    params["gateway"] = config.trimmedGateway
                    params["startIP"] = config.trimmedStartIP
                    params["endIP"] = config.trimmedEndIP
                    params["netmask"] = config.trimmedMask
                }
                if let apas = config.apasRGGNState {
                    params["apasRGGNState"] = String(apas)
                    if apas == 1 {
                        if let vlan = config.apasVlanID { params["apasVlanID"] = String(vlan) }
                        if let prio = config.apasPriority { params["apasPriority"] = String(prio) }
                    }
                }
                if let community = config.communitywifi, community == 1 {
                    params["communitywifi"] = "1"
                    params["client_limits"] = String(config.clientLimits ?? 32)
                    params["rate_limit_enabled"] = String(config.rateLimitEnabled ?? 0)
                    params["upstream_limit"] = String(config.upstreamLimit ?? 0)
                    params["downstream_limit"] = String(config.downstreamLimit ?? 0)
                    params["vlan"] = String(config.vlan ?? 0)
                    params["pbit"] = String(config.pbit ?? 0)
                    let bl = (config.blackLists ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    params["black_lists"] = bl
                }
            }
        }

        _ = try await postText("wireless_multiplessid.wl", params: params)
    }

    // MARK: - Per-SSID Wireless Security

    func fetchSecurity(band: WiFiBand) async throws -> [WirelessSecurityEntry] {
        try await postJSON("wlinfo.cmd", params: [
            "action": "get_security",
            "frequency": band.rawValue
        ])
    }

    func saveSecurity(entry: WirelessSecurityEntry) async throws {
        var params: [String: String] = [
            "instanceIndex": String(entry.instanceIndex)
        ]

        switch entry.authMode {
        case "off", "disabled":
            // Calix read returns "off", write requires "disabled" + "open"
            params["wlAuthMode"] = "disabled"
            params["wlAuthType"] = "open"
        case "psk2", "psk+psk2", "psk":
            params["wlAuthMode"] = entry.authMode
            params["wlWpa"] = entry.authMode == "psk2" ? "aes" : (entry.wpa.isEmpty ? "tkip aes" : entry.wpa)
            params["isCustom"] = "1"
            params["wlWpaPsk"] = entry.wpaPsk
        case "8021x":
            params["wlAuthMode"] = "8021x"
            params["serverip"] = entry.serverip ?? ""
            params["port"] = String(entry.port ?? 1812)
            params["secret"] = entry.secret ?? ""
            params["group_key_interval"] = String(entry.groupKeyInterval ?? 0)
        default:
            params["wlAuthMode"] = entry.authMode
        }

        _ = try await postText("wireless_security.wl", params: params)
    }

    // MARK: - WMM (Wi-Fi Multimedia)

    func fetchWMM(band: WiFiBand = .band24) async throws -> WMMConfig {
        let idx = band == .band24 ? "0" : "1"
        return try await postJSON("wlinfo.cmd", params: [
            "action": "get_wmm",
            "wlInstanceIndex": idx
        ])
    }

    func saveWMM(band: WiFiBand = .band24, config: WMMConfig) async throws {
        // Router `wmm.wl` expects `instanceIndex=1` (NOT `wlInstanceIndex`).
        _ = try await postText("wmm.wl", params: [
            "wlWme": String(config.wlWme),
            "wlWmeApsd": String(config.wlWme == 0 ? 0 : config.wlWmeApsd),
            "instanceIndex": "1"
        ])
    }

    // MARK: - WPS & Backhaul WPS

    func fetchWPSEnabled() async throws -> Bool {
        let resp: WPSEnableResponse = try await postJSON("wlinfo.cmd", params: ["action": "get_wps_enable"])
        return resp.enable == 1
    }

    func setWPSEnabled(_ enabled: Bool) async throws {
        _ = try await postText("wps.cmd", params: [
            "action": "set",
            "wpsEnable": enabled ? "1" : "0"
        ])
    }

    func startWPS() async throws {
        _ = try await postText("wps.cmd", params: ["action": "start"])
    }

    func checkWPSStatus() async throws -> WPSSessionStatus {
        let text = try await postText("wps.cmd", params: ["action": "check"])
        let code = Int(text.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        return WPSSessionStatus(rawValue: code) ?? .failedOrTimeout
    }

    func startBackhaulWPS() async throws {
        _ = try await postText("backhaul_wps.cmd", params: ["action": "start"])
    }

    func checkBackhaulWPSStatus() async throws -> WPSSessionStatus {
        let text = try await postText("backhaul_wps.cmd", params: ["action": "check"])
        let code = Int(text.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        return WPSSessionStatus(rawValue: code) ?? .failedOrTimeout
    }

    // MARK: - Wireless MAC Authentication Filter

    func fetchMACFilters(band: WiFiBand) async throws -> [MACFilterSSIDConfig] {
        try await postJSON("wlinfo.cmd", params: [
            "action": "get_MAC_authentication",
            "frequency": band.rawValue
        ])
    }

    func saveMACFilter(
        instanceIndex: Int,
        enabled: Bool,
        mode: MACFilterMode,
        macAddresses: [String]
    ) async throws {
        let cleaned = macAddresses
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }

        if !enabled || cleaned.isEmpty {
            _ = try await postText("wlmacflt.cmd", params: [
                "instanceIndex": String(instanceIndex),
                "enabled": "0"
            ])
        } else {
            _ = try await postText("wlmacflt.cmd", params: [
                "instanceIndex": String(instanceIndex),
                "enabled": "1",
                "restrictType": mode.apiValue,
                "macList": cleaned.joined(separator: ",")
            ])
        }
    }

    // MARK: - Quick Wireless & Community Wi-Fi (JSON Body)

    func fetchQuickWireless() async throws -> QuickWirelessStatus {
        try await postJSON("wlinfo.cmd", params: ["action": "get_wireless_quick"])
    }

    func fetchCommunityWiFiConfig() async throws -> CommunityWiFiConfig {
        try await postJSONBody("community_wifi.cmd", body: ["action": "get_cfg"])
    }

    func fetchCommunityWiFiStatus() async throws -> CommunityWiFiStatus {
        try await postJSONBody("community_wifi.cmd", body: ["action": "get_status"])
    }

    func saveCommunityWiFiConfig(_ config: CommunityWiFiConfig) async throws {
        struct ApplyPayload: Encodable, Sendable {
            let action = "apply"
            let enabled: String
            let primary_tunnel_destination_ip: String
            let circuit_id_type: String
            let remote_id_type: String
            let unique_string: String
            let selected_ssid: [String]
        }
        let payload = ApplyPayload(
            enabled: String(config.enabled),
            primary_tunnel_destination_ip: config.primaryTunnelDestinationIP,
            circuit_id_type: config.circuitIdType,
            remote_id_type: config.remoteIdType,
            unique_string: config.uniqueString,
            selected_ssid: config.availableSSIDs
        )
        _ = try await postJSONBodyText("community_wifi.cmd", body: payload)
    }
}
