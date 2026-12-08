import Foundation

extension RouterStore {

    /// Inspects currently loaded router configuration and builds an actionable `OptimizationReport`.
    /// None of the flagged fixes require a router reboot.
    func recomputeOptimizationReport() {
        var issues: [OptimizationIssue] = []

        // 1. Legacy 802.11b enabled on 2.4 GHz
        if let r24 = radio24?.status, r24.enabled == 1 {
            let legacyModes: Set<String> = ["bgn", "bg", "b"]
            if legacyModes.contains(r24.mode.lowercased()) {
                issues.append(OptimizationIssue(
                    id: "opt-24g-legacy-b",
                    kind: .disableLegacy80211b,
                    title: "Disable Legacy 802.11b on 2.4 GHz",
                    detail: "802.11b compatibility forces slow 11 Mbps management beacons that waste airtime for all modern devices.",
                    currentValue: "802.11\(r24.mode)",
                    targetValue: "802.11g/n",
                    category: .wifiPerformance,
                    severity: .recommended,
                    requiresReboot: false
                ))
            }
        }

        // 2. 5 GHz not running at full 80 MHz 802.11ac + MU-MIMO
        if let r5 = radio5?.status, r5.enabled == 1 {
            if r5.mode != "ac" || r5.band < 80 || (r5.mimo ?? 1) != 1 {
                issues.append(OptimizationIssue(
                    id: "opt-5g-ac-80mhz",
                    kind: .enable5GHz80MHzAndMIMO,
                    title: "Unlock Full 5 GHz 80 MHz + MU-MIMO",
                    detail: "Enable 802.11ac, 80 MHz channel width, and MU-MIMO for maximum gigabit Wi-Fi throughput.",
                    currentValue: "\(r5.mode.uppercased()) / \(r5.band) MHz",
                    targetValue: "AC / 80 MHz + MU-MIMO",
                    category: .wifiPerformance,
                    severity: .recommended,
                    requiresReboot: false
                ))
            }
        }

        // 3. Primary Wi-Fi SSIDs using WPA/WPA2 mixed or TKIP instead of pure WPA2-AES
        let weakPrimary = (security24.prefix(1) + security5.prefix(1)).filter { entry in
            (entry.authMode == "psk+psk2" || entry.authMode == "psk" || entry.wpa.lowercased().contains("tkip"))
                && entry.wpaPsk.count >= 8
        }
        if !weakPrimary.isEmpty {
            let names = weakPrimary.map(\.name).joined(separator: ", ")
            issues.append(OptimizationIssue(
                id: "opt-wifi-wpa2-aes",
                kind: .upgradePrimaryWiFiToWPA2AES,
                title: "Enforce WPA2-PSK AES Only",
                detail: "TKIP/WPA1 compatibility degrades 802.11n/ac link speeds and weakens encryption on \(names).",
                currentValue: "WPA/WPA2 Mixed",
                targetValue: "WPA2-PSK (AES)",
                category: .security,
                severity: .high,
                requiresReboot: false
            ))
        }

        // 4. ISP Default DNS instead of Cloudflare 1.1.1.1
        if let dhcp = dhcpSettings, dhcp.isDHCPEnabled, dhcp.dnsType == "default" {
            issues.append(OptimizationIssue(
                id: "opt-dns-cloudflare",
                kind: .switchToCloudflareDNS,
                title: "Switch to Cloudflare 1.1.1.1 DNS",
                detail: "Replace ISP default resolvers with low-latency, privacy-first Cloudflare DNS (1.1.1.1 / 1.0.0.1).",
                currentValue: "ISP Default",
                targetValue: "1.1.1.1 / 1.0.0.1",
                category: .dnsSpeed,
                severity: .recommended,
                requiresReboot: false
            ))
        }

        // 5. WPS Enabled
        if wpsEnabled {
            issues.append(OptimizationIssue(
                id: "opt-disable-wps",
                kind: .disableWPS,
                title: "Disable WPS Push-Button",
                detail: "Disabling WPS closes unnecessary PIN/push-button pairing exposure when not actively pairing a device.",
                currentValue: "Enabled",
                targetValue: "Disabled",
                category: .security,
                severity: .high,
                requiresReboot: false
            ))
        }

        // 6. Firewall set to Basic (Off)
        if let fw = firewallConfig, fw.level == .basic {
            issues.append(OptimizationIssue(
                id: "opt-firewall-medium",
                kind: .upgradeFirewallToMedium,
                title: "Enable Stateful Firewall (Medium)",
                detail: "Your gateway firewall is currently set to Basic (Off). Medium blocks unsolicited inbound probes without breaking normal browsing or gaming.",
                currentValue: "Basic (Off)",
                targetValue: "Medium",
                category: .security,
                severity: .high,
                requiresReboot: false
            ))
        }

        // 7. ARP Spoof Protection Disabled
        if let arp = arpSpoofConfig, !arp.isEnabled {
            issues.append(OptimizationIssue(
                id: "opt-arp-spoof",
                kind: .enableARPSpoofProtection,
                title: "Enable ARP Spoof Protection",
                detail: "Protects LAN devices against local ARP cache poisoning and man-in-the-middle attacks.",
                currentValue: "Disabled",
                targetValue: "Enabled",
                category: .security,
                severity: .recommended,
                requiresReboot: false
            ))
        }

        // 8. WMM Disabled (caps 802.11n/ac to 54 Mbps!)
        if (wmm24?.wlWme == 0) || (wmm5?.wlWme == 0) {
            issues.append(OptimizationIssue(
                id: "opt-enable-wmm",
                kind: .enableWMM,
                title: "Enable Wi-Fi Multimedia (WMM)",
                detail: "Disabling WMM disables 802.11n/ac high-throughput framing and caps Wi-Fi speeds to 54 Mbps.",
                currentValue: "Disabled",
                targetValue: "Enabled",
                category: .wifiPerformance,
                severity: .high,
                requiresReboot: false
            ))
        }

        // Sort highest severity first
        issues.sort { $0.severity > $1.severity }

        let penalty = issues.reduce(0) { sum, issue in
            switch issue.severity {
            case .high: return sum + 15
            case .recommended: return sum + 8
            case .info: return sum + 3
            }
        }
        let score = max(0, min(100, 100 - penalty))

        optimizationReport = OptimizationReport(
            generatedAt: Date(),
            score: score,
            issues: issues
        )
    }

    /// Applies a single optimization fix safely without rebooting the gateway.
    func applyOptimization(_ issue: OptimizationIssue) async {
        isOptimizing = true
        errorMessage = nil
        defer { isOptimizing = false }

        do {
            try await executeOptimizationKind(issue.kind)
            showToast("Applied: \(issue.title)")
            await refreshAll()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// One-Tap Router Optimizer: applies every flagged non-reboot optimization sequentially and refreshes state.
    func applyAllSafeOptimizations() async {
        let pending = optimizationReport.issues.filter { !$0.requiresReboot }
        guard !pending.isEmpty else {
            showToast("Gateway is already optimized!")
            return
        }

        isOptimizing = true
        errorMessage = nil
        defer { isOptimizing = false }

        var appliedCount = 0
        var lastError: String?

        for issue in pending {
            do {
                try await executeOptimizationKind(issue.kind)
                appliedCount += 1
            } catch {
                lastError = error.localizedDescription
            }
        }

        await refreshAll()

        if let lastError, appliedCount == 0 {
            errorMessage = lastError
        } else if appliedCount > 0 {
            showToast("Optimized \(appliedCount) gateway setting\(appliedCount == 1 ? "" : "s") (no reboot needed).")
        }
    }

    private func executeOptimizationKind(_ kind: OptimizationActionKind) async throws {
        switch kind {
        case .disableLegacy80211b:
            guard var status = radio24?.status else { return }
            status.mode = "gn"
            try await client.saveRadioSetup(band: .band24, status: status)

        case .enable5GHz80MHzAndMIMO:
            guard var status = radio5?.status else { return }
            status.mode = "ac"
            status.band = 80
            status.mimo = 1
            try await client.saveRadioSetup(band: .band5, status: status)

        case .upgradePrimaryWiFiToWPA2AES:
            let targets = (security24.prefix(1) + security5.prefix(1)).filter {
                ($0.authMode == "psk+psk2" || $0.authMode == "psk" || $0.wpa.lowercased().contains("tkip"))
                    && $0.wpaPsk.count >= 8
            }
            for var entry in targets {
                entry.authMode = "psk2"
                entry.wpa = "aes"
                try await client.saveSecurity(entry: entry)
            }

        case .switchToCloudflareDNS:
            guard var settings = dhcpSettings else { return }
            settings.dnsType = "custom"
            settings.dhcpPrimaryDNS = "1.1.1.1"
            settings.dhcpSecondaryDNS = "1.0.0.1"
            try await client.saveDHCPSettings(settings)

        case .disableWPS:
            try await client.setWPSEnabled(false)

        case .upgradeFirewallToMedium:
            var config = firewallConfig ?? FirewallConfig(level: .medium, stealthMode: false, serviceRules: [:])
            config.applyPreset(for: .medium)
            try await client.saveFirewallConfig(config)

        case .enableARPSpoofProtection:
            try await client.setARPSpoofEnabled(true)

        case .enableWMM:
            let currentAPSD = wmm24?.wlWmeApsd ?? 0
            try await client.saveWMM(band: .band24, config: WMMConfig(wlWme: 1, wlWmeApsd: currentAPSD))
        }
    }
}
