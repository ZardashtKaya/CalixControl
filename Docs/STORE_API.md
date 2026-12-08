# CalixControl — Backend & `RouterStore` Public API Reference

> For UI engineers building SwiftUI views against `@Environment(RouterStore.self)`.
> All models are `Sendable` / `Identifiable` / `Hashable`, and `RouterStore` is `@MainActor @Observable`.

---

## Module Structure

### Models (`Sources/Models/`)
- **`GatewayModels.swift`**: `ConnectionStatusResponse`, `InternetStatusResponse`, `LANPortStatus`, `BoardCapabilities`, `SystemIdentity`, `SoftwareImageStatus`, `UpgradeHistoryEntry`, `NATTableEntry`, `RoutingTableEntry`, `DeviceIconType` (`0..17` with `.label` & `.systemImage` & `.selectableCases`), `RouterDevice`, `AssociatedWiFiClient` (with `.throughputMbps`, `.channelUtilizationPercent`, `.supports80211v`, `.iconType`), `WirelessSSIDClient`.
- **`WiFiModels.swift`**: `WiFiBand` (`.band24`, `.band5`), `WirelessSSIDStatus`, `RadioSetupResponse`, `RadioStatus`, `ChannelMap` (incl. `mhz20DFS`/`mhz40DFS`/`mhz80DFS`), `ChannelOption`, `AdvancedRadioSettings`, `RadioRFTelemetry` (`.channelFreePercent`, `.channelUtilizationPercent`, `.channelInterferencePercent`), `SSIDConfig` (with `.isGuest`, `.isPrimary`, `.isEnabled`, `.isBroadcastEnabled`, `.isClientIsolationEnabled`, `.isSeparateGuestSubnetEnabled`, `.roleLabel`), `WirelessSecurityEntry`, `WMMConfig`, `WPSSessionStatus`, `MACFilterMode`, `MACFilterSSIDConfig`, `MACFilterDeviceEntry`, `QuickWirelessStatus`, `CommunityWiFiConfig`, `CommunityWiFiStatus`.
- **`NetworkModels.swift`**: `DNSPreset` (`DNSPreset.presets`), `DHCPSettings`, `DHCPReservationResponse`, `StaticLease`, `LANIPv6Response`, `LANIPv6Setting`, `DNSHostMapping`, `DynamicDNSConfig`, `StaticRouteEntry`, `QoSDirection`, `QoSPriority`, `QoSRule`, `IPTVDNSSuffix`, `WebsiteBlockRule`, `ServicePortSpec`, `ServiceBlockRule`, `ServiceBlockAssociation`, `WeekdayMask`, `ScheduleAccessRule`.
- **`SecurityModels.swift`**: `PortForwardRule`, `ApplicationForwardRule`, `ApplicationForwardAssociation`, `DMZConfig`, `UPnPConfig`, `UPnPMapping`, `FirewallLevel`, `FirewallServiceDefinition` (`catalog`: all 52 services), `FirewallServiceRuleState`, `FirewallConfig` (`.applyPreset(for:)`), `ARPSpoofConfig`, `AdminAndRemoteGUIConfig`, `SecurityOverviewStatus`.
- **`SystemModels.swift`**: `LEDStealthMode`, `LEDSuppressionConfig`, `STPConfig`, `ALGConfig`, `IGMPConfig`, `IGMPStatsResponse`, `IGMPLogEntry`, `TimezoneOption` (`commonZones`), `TimezoneConfig`, `PingTestResult`, `PingStatistics`, `TracerouteMode`, `TracerouteResult`, `SystemLogConfig`, `SystemLogEntry`, `FirewallLogEntry`, `WebActivityLogConfig`, `WebActivityLogEntry`, `TR069Manager`, `TR069Status`, `OptimizationCategory`, `OptimizationSeverity`, `OptimizationActionKind`, `OptimizationIssue`, `OptimizationReport`.

### Services (`Sources/Services/`)
- `CalixRouterClient.swift` + `+WiFi.swift` + `+Network.swift` + `+Security.swift` + `+System.swift`
- `CalixErrorDecoder.swift` (all 176 `#ERROR_xxx` codes, integrated automatically into `RouterError.serverError`)
- `HTMLTableParser.swift` (`parseTables`, `parseFirstTable`, `parseRows`, `extractLogText`)
- `BiometricAuthService.swift` (Face ID / Touch ID / Optic ID)
- `LANSpeedMonitor.swift` (`LatencyMeasurement`, `LatencySummary`, bridges directly to DesignSystem `LatencySample`)
- `KeychainHelper.swift`

### State (`Sources/State/`)
- `RouterStore.swift`, `RouterStore+Actions.swift`, `RouterStore+Optimizer.swift`, plus `RouterExportFile: Transferable` for `ShareLink`.

---

## `RouterStore` Properties & Methods by Tab / Domain

### 1. Auth, Session & Biometrics
- **State:** `host`, `username`, `password`, `isAuthenticated`, `isBusy`, `errorMessage`, `toastMessage`, `biometricLockEnabled`, `isAppLocked`, `availableBiometry`, `canUseBiometrics`, `hasSavedCredentials`
- **Methods:**
  - `signIn(saveCredentials: Bool = true) async`
  - `signInWithBiometrics() async`
  - `signOut(clearSaved: Bool = false)`
  - `setBiometricLockEnabled(_ enabled: Bool)`
  - `lockIfBiometricEnabled()`
  - `unlockWithBiometrics(reason:) async -> Bool`
  - `clearError()`, `showToast(_:)`

### 2. Overview / Dashboard & Live Telemetry
- **State:** `connectionStatus`, `internetStatus`, `boardCapabilities`, `systemIdentity`, `lanPorts`, `ssidStatuses`, `softwareImages`, `upgradeHistory`, `onlineDeviceCount`, `isGuestWiFiEnabled`, `isLEDStealthEnabled`
- **Live Latency Sparkline:**
  - `latencyMeasurements: [LatencyMeasurement]`
  - `gatewayLatencySamples: [LatencySample]` *(pass directly to `LatencySparklineChart(samples:)`)*
  - `internetLatencySamples: [LatencySample]`
  - `latencySummary: LatencySummary`
  - `isMonitoringLatency: Bool`
  - `startLatencyMonitoring(interval: .seconds(2), includeInternetProbe: true)`
  - `stopLatencyMonitoring()`
  - `measureLatencyNow(includeInternetProbe: true) async`
- **One-Tap Router Optimizer:**
  - `optimizationReport: OptimizationReport` (`.score` `0...100`, `.issues: [OptimizationIssue]`, `.isOptimal`, `.highImpactCount`)
  - `isOptimizing: Bool`
  - `recomputeOptimizationReport()`
  - `applyOptimization(_ issue: OptimizationIssue) async`
  - `applyAllSafeOptimizations() async` *(never reboots!)*
- **Refresh:** `refreshAll() async`, `refreshDashboard() async`, `reconnectWAN(connectionID:) async`

### 3. Wi-Fi (Radio, Multi-SSID / Guest, Security, WMM, WPS, MAC Filter, Analyzer)
- **State:** `radio24`, `radio5`, `radioTelemetry24`, `radioTelemetry5`, `advancedRadio`, `ssidConfigs24`, `ssidConfigs5`, `allSSIDConfigs`, `guestSSIDs`, `security24`, `security5`, `wmm24`, `wmm5`, `wpsEnabled`, `wpsSessionStatus`, `isWPSActive`, `macFilters24`, `macFilters5`, `quickWireless`, `communityWiFiConfig`, `communityWiFiStatus`
- **Methods:**
  - `refreshWiFi(band:) async`, `refreshWiFiExtras() async`
  - `saveRadio(band:status:) async`
  - `saveAdvancedRadio(_:) async`
  - `saveSSIDConfig(_:) async`
  - `setGuestWiFiEnabled(_ enabled: Bool, band: WiFiBand? = nil) async`
  - `saveSecurity(band:entry:) async`
  - `saveWMM(band:config:) async`
  - `setWPSEnabled(_:) async`, `startWPSSession() async`
  - `saveMACFilter(band:instanceIndex:enabled:mode:macAddresses:) async`

### 4. Devices & Access Control
- **State:** `devices`, `associatedWiFi` *(both 2.4 GHz & 5 GHz merged with full analyzer PHY stats)*, `reservations`, `dhcpReservationPool`, `websiteBlockRules`, `serviceBlockRules`, `serviceBlockAssociations`, `scheduleAccessType`, `isScheduleManagedByMobileApp`, `scheduleAccessRules`
- **Methods:**
  - `refreshDevices() async`, `refreshAccessControls() async`
  - `renameDevice(_ device: RouterDevice, newName: String, icon: DeviceIconType) async`
  - `addDHCPReservation(mac:ip:) async`, `removeDHCPReservation(_ lease:) async`
  - `addWebsiteBlock(ipAddress:website:) async`, `removeWebsiteBlock(_ rule:) async`
  - `addServiceBlockAssociation(ipAddress:ruleName:) async`, `removeServiceBlockAssociation(_:) async`, `createCustomServiceBlockRule(ruleName:protocolName:portStart:portEnd:) async`
  - `addScheduleAccessRule(mac:days:startMinute:endMinute:) async`, `removeScheduleAccessRule(_:) async`

### 5. Network, Routing & QoS
- **State:** `dhcpSettings`, `lanIPv6`, `lanIPv6Options`, `dnsHostMappings`, `dynamicDNS`, `staticRoutes`, `qosEnabled`, `qosRules`, `iptvDNSSuffixes`
- **Methods:**
  - `refreshNetwork() async`
  - `saveDHCP(_:) async`, `applyDNSPreset(_ preset: DNSPreset) async`
  - `saveLANIPv6(_:) async`
  - `addDNSHostMapping(hostName:ip:) async`, `removeDNSHostMapping(_:) async`
  - `saveDynamicDNS(_:) async`
  - `addStaticRoute(destination:subnetMask:gateway:) async`, `removeStaticRoute(_:) async`
  - `setQoSEnabled(_:) async`, `addQoSRule(_:) async`, `removeQoSRule(_:) async`
  - `addIPTVDNSSuffix(_:) async`, `removeIPTVDNSSuffix(_:) async`

### 6. Security & NAT
- **State:** `securityOverview`, `portForwardRules`, `appForwardRules`, `appForwardAssociations`, `dmzConfig`, `upnpConfig`, `firewallConfig`, `arpSpoofConfig`, `adminRemoteConfig`
- **Methods:**
  - `refreshSecurity() async`
  - `addPortForwardRule(_:) async`, `removePortForwardRule(_:) async`
  - `addApplicationForwardAssociation(ipAddress:ruleName:) async`, `removeApplicationForwardAssociation(_:) async`
  - `setDMZHost(ip:) async`, `disableDMZHost() async`
  - `setUPnP(enabled:natTraversalEnabled:) async`, `removeUPnPMapping(_:) async`
  - `saveFirewallConfig(_:) async` *(automatically fetches CSRF `sessionKey`)*
  - `setARPSpoofEnabled(_:) async`
  - `setRemoteGUIEnabled(_:) async`, `setReadOnlySubscriberMode(_:) async`, `updateAdminCredentials(required:username:password:) async`

### 7. Tools, Support Extras, Logs & Exports
- **State:** `ledSuppression`, `stpConfig`, `algConfig`, `igmpConfig`, `igmpStats`, `igmpLogs`, `timezoneConfig`, `routerDateTime`, `natTable`, `routingTable`, `systemLogs`, `firewallLogs`, `webActivityLogs`, `tr069Status`, `pingOutput`, `pingResult`, `isPinging`, `tracerouteOutput`, `tracerouteResult`, `isTracingRoute`, `lastConfigBackup`
- **Methods:**
  - `refreshSystemExtras() async`, `refreshTablesAndLogs() async`
  - `setLEDStealthMode(_ mode: LEDStealthMode) async`, `saveLEDSuppression(_:) async`
  - `saveSTPConfig(_:) async`, `saveALGConfig(_:) async`
  - `saveIGMPConfig(_:) async`, `clearIGMPStats() async`, `clearIGMPLogs() async`
  - `setTimezone(name:offsetSeconds:daylightSaving:) async`
  - `runPing(host:version:packetSize:) async`
  - `runTraceroute(host:mode:reverseDNS:version:) async`, `cancelTraceroute() async`
  - `setSystemLogSaveOnReboot(_:) async`, `clearFirewallLogs() async`, `setWebActivityLoggingEnabled(_:) async`
  - `exportConfigBackup() async -> RouterExportFile?`, `exportSystemLog() async -> RouterExportFile?`, `exportIGMPLog() async -> RouterExportFile?`
  - `rebootRouter() async` *(explicit confirmation dialog required in UI)*
