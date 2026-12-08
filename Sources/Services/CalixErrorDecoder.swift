import Foundation

/// Decodes Calix 844G-1 `#ERROR_xxx` status codes (extracted from router `core.js`)
/// into human-readable messages for display in CalixControl.
enum CalixErrorDecoder: Sendable {

    /// Complete dictionary of Calix EWI error codes mapped to their human-readable descriptions.
    static let messages: [String: String] = [
        "#ERROR_001": "Check SIP configuration file type, please!",
        "#ERROR_002": "Is it a real SIP configuration file or something changed? Check it, please!",
        "#ERROR_003": "The configuration file is not Calix format!",
        "#ERROR_004": "The configuration file is broken or modified!",
        "#ERROR_005": "The configuration file can't be used in this product. Check it, please!",
        "#ERROR_006": "The configuration file can't be used in this model. Check it, please!",
        "#ERROR_007": "Check configuration file type, please!",
        "#ERROR_008": "Invalid configuration file! Can't find the real XML configuration file offset!",
        "#ERROR_009": "CRC of configuration file is incorrect!",
        "#ERROR_010": "The backup configuration file version is not based on the current service provision version!",
        "#ERROR_011": "Fail to decrypt the configuration file!",
        "#ERROR_012": "No configuration file selected!",
        "#ERROR_013": "Invalid firmware image!",
        "#ERROR_014": "Invalid Golden configuration file!",
        "#ERROR_015": "Invalid backup configuration file!",
        "#ERROR_016": "Invalid SIP configuration file!",
        "#ERROR_017": "Unknown configuration file! Choose a valid one, please!",
        "#ERROR_018": "Internal Error.",
        "#ERROR_019": "This page is not supported.",
        "#ERROR_020": "Invalid destination IP address!",
        "#ERROR_021": "Invalid destination subnet mask!",
        "#ERROR_022": "Invalid gateway IP address!",
        "#ERROR_023": "Fail to add the static route!",
        "#ERROR_024": "Invalid destination IPv6 address!",
        "#ERROR_025": "Invalid gateway IPv6 address!",
        "#ERROR_026": "Fail to remove the static routes!",
        "#ERROR_027": "Fail to set TimeZone!",
        "#ERROR_028": "Alert: Reached the maximum of this service!",
        "#ERROR_029": "No routed WAN service at all!",
        "#ERROR_030": "Alert: Reached the maximum of WAN services!",
        "#ERROR_031": "Only one L2 bridged WAN interface is allowed!",
        "#ERROR_032": "Only one routed PPPoE WAN service is allowed!",
        "#ERROR_033": "Only one untagged WAN service is allowed!",
        "#ERROR_034": "This VLAN ID has been used!",
        "#ERROR_035": "Only one IGMP WAN service is allowed!",
        "#ERROR_036": "Can't set the same service name for different WAN connections.",
        "#ERROR_037": "Only one IPv6 WAN is supported. Please remove other IPv6 WAN service first.",
        "#ERROR_038": "Only one IP tunnel can be created. Please remove other DS-Lite or 6RD WAN service first.",
        "#ERROR_039": "Fail to add WAN service!",
        "#ERROR_040": "Fail to add WAN Tunnel!",
        "#ERROR_041": "This WAN connection is associated with a voice profile. Detach it from the voice profile first, please.",
        "#ERROR_042": "Fail to modify WAN service.",
        "#ERROR_043": "The last WAN service cannot be removed!",
        "#ERROR_044": "Fail to get number of WAN connections!",
        "#ERROR_045": "Fail to delete WAN connection!",
        "#ERROR_046": "Fail to apply IPv6 LAN settings!",
        "#ERROR_047": "Invalid min/max interface ID. It should be the lower 64-bits of an IPv6 address.",
        "#ERROR_048": "IPv6 cannot be disabled on Primary Bridge!",
        "#ERROR_049": "Deny! Pinging in progress.",
        "#ERROR_050": "Deny! Traceroute in progress.",
        "#ERROR_051": "Cannot find PPP connection!",
        "#ERROR_052": "Unsupported operation!",
        "#ERROR_053": "QoS Classification configuration error!",
        "#ERROR_054": "Classification already exists.",
        "#ERROR_055": "Fail to enable QoS class!",
        "#ERROR_056": "Queue Management Configuration Error!",
        "#ERROR_057": "Fail to add static IP.",
        "#ERROR_058": "Fail to remove static IP!",
        "#ERROR_059": "Fail to apply URL filter!",
        "#ERROR_060": "Invalid IP address!",
        "#ERROR_061": "There's already the same DNS host mapping.",
        "#ERROR_062": "Reached the maximum of DNS host mappings!",
        "#ERROR_063": "Fail to add the DNS host mapping!",
        "#ERROR_064": "Fail to remove the DNS host mapping!",
        "#ERROR_065": "Invalid instance index.",
        "#ERROR_066": "Alert: Reached the maximum of supported MAC addresses!",
        "#ERROR_067": "Internal error. The buffer is empty!",
        "#ERROR_068": "Duplicated MAC address!",
        "#ERROR_069": "Both radios are off. Enable them first, please!",
        "#ERROR_070": "Cannot find WLAN configuration instance.",
        "#ERROR_071": "WPS connection failed.",
        "#ERROR_072": "Fail to start WPS operation!",
        "#ERROR_073": "Fail to set Wi-Fi configuration!",
        "#ERROR_074": "You do not have permission to access this information!",
        "#ERROR_075": "Unsupported Wi-Fi frequency!",
        "#ERROR_076": "Internal error: JSON root is null.",
        "#ERROR_077": "Invalid user account!",
        "#ERROR_078": "Unknown command!",
        "#ERROR_079": "This model does not support auto-framing.",
        "#ERROR_080": "Wireless Radio is disabled now.",
        "#ERROR_081": "Video SSID is disabled.",
        "#ERROR_082": "Primary SSID is disabled.",
        "#ERROR_083": "Either DS-Lite or 6RD can be configured.",
        "#ERROR_084": "NAT should be disabled when DS-Lite is enabled.",
        "#ERROR_085": "6RD WAN interface requires static IPv6 DNS Server Mode.",
        "#ERROR_086": "6RD IPv4 net mask length must be >= 0 and <= 32.",
        "#ERROR_087": "The value of (6RD prefix length - IPv4 Mask Length) must be <= 32.",
        "#ERROR_088": "Invalid 6RD prefix!",
        "#ERROR_089": "6RD prefix valid lifetime needs to be >= preferred lifetime.",
        "#ERROR_090": "No Layer 2 RG bridging with IPv6 WAN interface.",
        "#ERROR_091": "6RD cannot be enabled in Dual Stack mode.",
        "#ERROR_092": "Prefix Delegation (IAPD) needs to be enabled or Global Routing Prefix (GRP) needs to be specified.",
        "#ERROR_093": "Only one kind of Prefix Delegation can be enabled at a time.",
        "#ERROR_094": "Static IPv6 WAN interface requires GUA, GRP and Static Name Server.",
        "#ERROR_095": "GRP valid lifetime needs to be >= preferred lifetime.",
        "#ERROR_096": "Different accounts cannot use the same username, please try a different username.",
        "#ERROR_097": "Fail to configure DNS!",
        "#ERROR_098": "The selected web page is not implemented yet.",
        "#ERROR_099": "Please remove the bridged WAN interface first!",
        "#ERROR_100": "This interface is already used by another bridge. Disable the subnet setting, or remove it from the bridge.",
        "#ERROR_101": "There is already a subnet with the same settings!",
        "#ERROR_102": "Invalid start IP.",
        "#ERROR_103": "Invalid end IP.",
        "#ERROR_104": "Invalid subnet.",
        "#ERROR_105": "The gateway doesn't match the subnet or the DHCP IP pool.",
        "#ERROR_106": "Invalid IP pool range.",
        "#ERROR_107": "The gateway IP is not a valid private IP.",
        "#ERROR_108": "The subnet mask is not valid for a private IP.",
        "#ERROR_109": "Unknown error: no description for it!",
        "#ERROR_110": "Existing scheduling access rule!",
        "#ERROR_111": "Fail to add a rule!",
        "#ERROR_112": "Fail to remove the rule!",
        "#ERROR_113": "Get lock failed!",
        "#ERROR_114": "Invalid DNS suffix!",
        "#ERROR_115": "Existing DNS suffix!",
        "#ERROR_116": "Reached the maximum of DNS suffixes!",
        "#ERROR_117": "Fail to add the DNS suffix!",
        "#ERROR_118": "Fail to remove DNS suffix!",
        "#ERROR_119": "Configure failed due to management ownership of PoE!",
        "#ERROR_120": "Fail to configure PoE!",
        "#ERROR_121": "Golden configuration file cannot be created when WAN link has connected once.",
        "#ERROR_122": "WAN interface status is down.",
        "#ERROR_123": "An existing Layer 2 Service already has the IPTV SSID attached to it!",
        "#ERROR_124": "An existing Layer 2 Service already has the 2.4GHz Guest SSID attached to it!",
        "#ERROR_125": "An existing Layer 2 Service already has the 5GHz Guest SSID attached to it!",
        "#ERROR_126": "Only one APAS instance may use MAC Matching. Disable MAC Matching from the other APAS WAN first!",
        "#ERROR_127": "The main ACS URL is the same as the supplemental ACS URL. Make sure they have different host names.",
        "#ERROR_128": "Unsupported parameter value.",
        "#ERROR_129": "Backhaul SSID is disabled.",
        "#ERROR_130": "This route entry conflicts with an existing one.",
        "#ERROR_131": "Either Gateway or Output WAN can be configured for a route!",
        "#ERROR_132": "Invalid Output WAN!",
        "#ERROR_133": "Either Gateway or Output WAN should be specified!",
        "#ERROR_134": "LLDP Request is denied. Please change the LLDP management owner to 'NOT-OMCI' first.",
        "#ERROR_135": "Interface ID 1 and 2 are reserved for ONT use.",
        "#ERROR_136": "Existing subnet.",
        "#ERROR_137": "Backhaul SSID not supported.",
        "#ERROR_138": "Devices are blocked by mobile application. Please configure parental control via the mobile application.",
        "#ERROR_500": "No Service Rule is selected.",
        "#ERROR_501": "Port End value must be greater than Port Start value.",
        "#ERROR_502": "Existing rule.",
        "#ERROR_503": "The DHCP Server is disabled. Please enable it first in DHCP settings.",
        "#ERROR_504": "The Remote GUI Port conflicts with an existing port forwarding rule.",
        "#ERROR_505": "This route conflicts with an existing one.",
        "#ERROR_506": "Existing route.",
        "#ERROR_507": "Reserved username. Try another one, please.",
        "#ERROR_508": "Re-login is required after form applied.",
        "#ERROR_509": "No Application Rule is selected.",
        "#ERROR_510": "Only one device is allowed for DMZ. Remove the existing device to add another one.",
        "#ERROR_511": "Restore-Default will only reset all SIP parameters in the SIP config file to default.",
        "#ERROR_512": "Invalid Primary Proxy Server IP Address or FQDN.",
        "#ERROR_513": "Secondary Proxy Server is not a valid IP Address or FQDN.",
        "#ERROR_514": "Primary Proxy Server is an FQDN. Please leave the Secondary Proxy Server empty.",
        "#ERROR_515": "Primary Proxy Server is an IP Address. Please ensure the Secondary Proxy Server is also an IP Address.",
        "#ERROR_516": "Invalid server IP address.",
        "#ERROR_517": "Invalid Primary Controller IP Address or FQDN.",
        "#ERROR_518": "Secondary Controller is not a valid IP Address or FQDN.",
        "#ERROR_519": "Changing management protocol to TR-069 will trigger a reboot.",
        "#ERROR_520": "Changing Management Protocol from TR-069 to OMCI requires a factory default reset.",
        "#ERROR_521": "The ACS URL is the same as the other ACS URL.",
        "#ERROR_522": "Version must be in a.b.c.d numeric format (e.g. 8.0.10.20).",
        "#ERROR_533": "Confirm gateway reboot.",
        "#ERROR_534": "Restoring factory defaults will erase all custom user configurations.",
        "#ERROR_535": "Traceroute canceled.",
        "#ERROR_536": "Only upgrade the gateway with official software provided by your service provider.",
        "#ERROR_537": "The Local Port Start value must be less than or equal to the Local Port End value.",
        "#ERROR_538": "The Remote Port Start value must be less than or equal to the Remote Port End value.",
        "#ERROR_539": "Existing entry in the table.",
        "#ERROR_540": "Bridge mode cannot use UPnP!",
        "#ERROR_541": "Cannot disable WAP with IGMP active. Set back to WAP mode first.",
        "#ERROR_542": "Connection failed. Please retry.",
        "#ERROR_543": "Wireless device attached.",
        "#ERROR_544": "Please select a file.",
        "#ERROR_545": "The Local Port Start value must be less than or equal to the Local Port End value.",
        "#ERROR_546": "The Remote port range and the local port range are not consistent.",
        "#ERROR_547": "The Remote Port Start value must be less than or equal to the Remote Port End value."
    ]

    /// Extracts the first `#ERROR_NNN` code from a raw router response string, if present.
    static func extractErrorCode(from raw: String) -> String? {
        guard let range = raw.range(of: #"#ERROR_\d+"#, options: .regularExpression) else {
            return nil
        }
        return String(raw[range])
    }

    /// Returns `true` if the response text contains a Calix `#ERROR_xxx` marker.
    /// Note: `#ERROR_122` ("WAN interface status is down") is informational in EWI,
    /// so callers may opt in or out via `ignoreNonFatal`.
    static func isErrorResponse(_ raw: String, ignoreNonFatal: Bool = false) -> Bool {
        guard let code = extractErrorCode(from: raw) else { return false }
        if ignoreNonFatal && code == "#ERROR_122" {
            return false
        }
        return true
    }

    /// Returns a human-readable description for a raw router response or `#ERROR_xxx` code.
    static func decode(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let code = extractErrorCode(from: trimmed) {
            if let description = messages[code] {
                return "\(description) (\(code))"
            }
            return "Gateway error \(code)"
        }
        return trimmed.isEmpty ? "Unknown router error." : trimmed
    }

    /// Returns only the human-readable message without appending the code suffix.
    static func message(forCode code: String) -> String? {
        messages[code.trimmingCharacters(in: .whitespacesAndNewlines)]
    }
}
