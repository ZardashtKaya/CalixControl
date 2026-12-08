# Calix 844G-1 Residential Gateway — Complete HTTP API Specification

> **Target Device Verified:** Calix 844G-1 (`OPTICAL_GPON`, 2.4 GHz Broadcom + 5 GHz Quantenna `qtn`, 4× GigE, 2× POTS, 1× USB)  
> **Firmware Verified:** `12.2.12.0.184` (Web Server: `micro_httpd`, AngularJS EWI frontend `EWI.js` + `core.js`)  
> **Base URL:** `http://192.168.1.1`  
> **Verification Status:** 100% of frontend controllers (`core.js` / `EWI.js`) and HTML templates extracted; 85+ read-only endpoints verified live against the target 844G-1. All secrets, passwords, PSKs, WEP keys, and private identifiers are redacted (`<REDACTED>` / anonymized placeholders).

---

## Table of Contents

- [0. Protocol Fundamentals, Auth & Client Pitfalls](#0-protocol-fundamentals-auth--client-pitfalls)
- [1. Status & Live Telemetry](#1-status--live-telemetry)
- [2. Full Wi-Fi Control](#2-full-wi-fi-control)
- [3. Devices & Access Control](#3-devices--access-control)
- [4. Network, Routing & QoS](#4-network-routing--qos)
- [5. Security & NAT](#5-security--nat)
- [6. Power-User / Support Extras & Logs](#6-power-user--support-extras--logs)
- [7. Full `#ERROR_xxx` Code Map (All 176 Codes)](#7-full-error_xxx-code-map-all-176-codes)
- [8. Critical Implementation Notes & Gotchas for Swift Client](#8-critical-implementation-notes--gotchas-for-swift-client)

---

## 0. Protocol Fundamentals, Auth & Client Pitfalls

### 0.1 Authentication & Session Management

#### Login
- **Endpoint:** `POST /login.cgi`
- **Content-Type:** `application/x-www-form-urlencoded;charset=utf-8;`
- **Body Parameters:**
  - `Username`: e.g. `support` (full support/admin access) or `admin` (subscriber access; hides Support tab and some hidden fields)
  - `Password`: account password (`<REDACTED>`)
- **Success Response:** HTTP `200 OK` with `Set-Cookie: Authorization=<token>; path=/`.
- **Failure Response:** HTTP `204`, `404`, `500`, or HTML containing `"Login Failed"` / `"Login - Residential Gateway"`.
- **Session Expiry Detection:** Any authenticated endpoint returns the `login.html` page (contains `"Login - Residential Gateway"`) or `#ERROR_052` / `#ERROR_074`. Re-POST `/login.cgi` and retry the request once.
- **Logout:** Client-side cookie deletion (`Authorization`, `CLINK_SESSION_ID`, `hide_2dot4G`, `hide_5G`, `unit_type`, `dashboard`, `operationalMode`). No server logout endpoint exists.

### 0.2 Transport Conventions

| Convention | Details |
| --- | --- |
| **Default Request Format** | `POST /<endpoint>` with `Content-Type: application/x-www-form-urlencoded;charset=utf-8;` (`connection.send()` in `core.js`) |
| **JSON Request Exception** | `community_wifi.cmd` MUST use `POST` with `Content-Type: application/json;` (`connection.send_json()` in `core.js`) |
| **File Download Endpoints** | `GET /backupsettings.conf`, `GET /syslog.conf`, `GET /backupIgmpLog.conf`, `GET /var/log/logproxy.tar.gz`, `GET /html/support/goldencfg.conf` |
| **Multipart File Upload** | `POST` with `multipart/form-data`, file field name `file_restore_field`, query param `?sessionKey=<key>` (for config restore/provision) |
| **Response Content-Type** | Router almost always returns `Content-Type: text/html` even when body is valid JSON, CSV, pipe-delimited text, or empty string `""` (empty string on write usually means success!) |
| **Error Sentinel** | Plain text starting with `#ERROR_` (e.g., `#ERROR_019`, `#ERROR_073`). Exception: `iptvdns.cmd` `add` returns `#0|...` on success. |
| **CSRF `sessionKey`** | Required by `advancedsetup_firewallsettings.cmd`, `utilities_configurationsave.cgi`, and `support_cfg_provision.cgi`. Fetch fresh via `POST /cgi_parameter_value.cmd` with `action=get&ejGetOtherVal=sessionKey`. |

### 0.3 Universal Parameter Gateway: `POST /cgi_parameter_value.cmd`

Used across the entire router UI to read NVRAM/Broadcom CMS values (`ejGetVal`) and computed dynamic tables (`ejGetOtherVal`).

- **Method:** `POST /cgi_parameter_value.cmd`
- **Parameters:**
  - `action`: `get`
  - `ejGetVal` *(optional)*: comma-separated list of scalar CMS variable names
  - `ejGetOtherVal` *(optional)*: comma-separated list of computed values / tables
- **Response:** JSON object keyed by the exact requested names (all values returned as strings).

**Complete `ejGetVal` Registry (35 keys from `core.js`):**
`adminCredentialsRequired`, `adminPassword`, `adminRemEnbl`, `adminUserName`, `dhcpEthEnd`, `dhcpEthStart`, `dhcpLeasedTime`, `dhcpPrimaryDNS`, `dhcpSecondaryDNS`, `dhcpSubnetMask`, `dnsDomainName`, `dnsHostName`, `dnsIfcsList`, `dnsType`, `enblDhcpCfg`, `enblDhcpReservation`, `enblDhcpSrv`, `enblLan2`, `enblUpnp`, `enblUpnpnat`, `ethIpAddress`, `ethSubnetMask`, `fwInVal`, `fwLevel`, `fwOutVal`, `fwStealthMode`, `fwip`, `logFlag`, `readOnlyFlag`, `remGuiPort`, `remGuiPort_upnp`, `sptPassword`, `sptRemEnbl`, `sptUserName`, `voiceIp`

**Complete `ejGetOtherVal` Registry (33 keys from `core.js` & `EWI.js`):**
`HiddenPage.readOnly.start`, `HiddenPage.support.start`, `PortForwarding`, `allVlanIp`, `appForwardTable`, `connectionInfo`, `currUpnpRule`, `currVrtSrv_tr69`, `dmzHost`, `enblWebActivityLog`, `firewallVal`, `getSysLogs`, `getWebActivityLog`, `hsiIps`, `nattable`, `scheduleAccessList`, `selectip_level`, `sessionKey`, `swRelease`, `sysInfo.DevInfo`, `sysInfo.SupportSmartActive`, `sysInfo.ddnsInfo`, `sysInfo.dnsPrimary`, `sysInfo.dnsSecondary`, `sysInfo.enblNat`, `sysInfo.mgmtprotocol`, `sysInfo.operationalMode`, `sysInfo.routeTable`, `sysInfo.wanInterface`, `sysInfo.wanL2IfName`, `tr069SupportIfNames`, `vendorCfgFileVer`, `wanInterfaces.ewan0`

---

## 1. Status & Live Telemetry

### 1.1 Hardware Board Capabilities
- **Endpoint:** `POST /board_capabilities.cmd`
- **Body:** *(empty)*
- **Live Response (844G-1):**
```json
{
  "eth ports": 4,
  "feth ports": 0,
  "geth ports": 4,
  "pots ports": 2,
  "rf ports": 0,
  "usb ports": 1,
  "wl ports": 2,
  "2.4wl ports": 1,
  "5wl ports": 1,
  "5wl type": "qtn",
  "ups support": 1,
  "gw support": 1,
  "poe support": 0
}
```
> Note: `"5wl type"` is `"qtn"` (Quantenna) on 844G-1 vs `"bcm"` (Broadcom) on some other models (`fcs` checkbox on 5 GHz only shows when `"5wl type" == "bcm"`).

### 1.2 System Identity, Role Flags & Release Info
- **Endpoint:** `POST /cgi_parameter_value.cmd`
- **Body:** `action=get&ejGetOtherVal=HiddenPage.readOnly.start,HiddenPage.support.start,sysInfo.DevInfo,sysInfo.operationalMode,sysInfo.mgmtprotocol,sysInfo.SupportSmartActive,swRelease`
- **Live Response (sanitized):**
```json
{
  "HiddenPage.readOnly.start": "",
  "HiddenPage.support.start": "",
  "sysInfo.DevInfo": "844G-1|CXNK00XXXXXX|12.2.12.0.184|OPTICAL_GPON",
  "sysInfo.operationalMode": "RG",
  "sysInfo.mgmtprotocol": "OMCI",
  "sysInfo.SupportSmartActive": "no",
  "swRelease": "844G-1|261909000000|CXNK00XXXXXX|12.2.12.0.184|48:77:46:xx:xx:xx"
}
```
- **Parsing Rules:**
  - `HiddenPage.readOnly.start`: truthy/non-empty hides Advanced/Wireless/Utilities (read-only subscriber mode).
  - `HiddenPage.support.start`: truthy/non-empty hides Support pages (non-support user). Empty string `""` = full support session.
  - `sysInfo.DevInfo`: pipe-delimited `Model|FSAN|SoftwareVersion|WanType` (`WanType`: `OPTICAL_GPON`, `COPPER_ETHERNET`, `OPTICAL_AUTO_SENSE_AE`, `COPPER_GFAST`).
  - `swRelease`: pipe-delimited `Model|SerialNumber|FSAN|SoftwareVersion|WanMacAddress`.
  - `sysInfo.operationalMode`: `"RG"` (Residential Gateway) or contains `"WAP"` (Wireless Access Point bridge mode).
  - `sysInfo.mgmtprotocol`: `"OMCI"` or `"TR69"`.

### 1.3 Connection Status & Manual WAN Reconnect
- **Read Endpoint:** `POST /status_connection.cmd`
- **Body:** `action=getStatus`
- **Live Response (sanitized):**
```json
{
  "connection": {
    "wan": { "state": 2, "color": "green" },
    "ipv4": { "state": 2, "color": "green" }
  },
  "gateway": [
    { "param": "Model Number", "value": "844G-1" },
    { "param": "Serial Number", "value": "CXNK00XXXXXX" },
    { "param": "Software Version", "value": "12.2.12.0.184" },
    { "param": "WAN MAC Address", "value": "48:77:46:xx:xx:xx" },
    { "param": "Upstream Rate", "value": " 1000 Mbps" },
    { "param": "Downstream Rate", "value": "1000 Mbps" },
    { "param": "ISP Protocol", "value": "IP_Routed" },
    { "param": "IPv4 IP Address", "value": "10.x.x.x" },
    { "param": "DNS Address #1", "value": "x.x.x.x" },
    { "param": "DNS Address #2", "value": "x.x.x.x" },
    { "param": "Any Port Any Service", "value": "FALSE" }
  ]
}
```
- **State Enum:** `0` = Disconnected (may include `conn_id` for manual reconnect), `1` = Connecting, `2` = Connected. Optional `connection.ipv6` object has identical shape `{ state, color, conn_id? }`.
- **Manual Reconnect (write, only when `state == 0` and `conn_id` present):**
  - `POST /status_connection.cmd` with `action=connect&conn_id=<conn_id>`

### 1.4 Internet Status (IPv4 / IPv6 / DS-Lite / 6RD / Counters)
- **Endpoint:** `POST /internet_status.cmd`
- **Body:** `action=getStatus`
- **Live Response (sanitized):**
```json
{
  "status": [
    { "param": "IPv4 Connection", "value": "Connected", "color": "green" }
  ],
  "settings": [
    { "param": "WAN Protocol", "value": "IP_Routed" },
    { "param": "Device Uptime", "value": "0D 3H 52M 50S" },
    { "param": "MTU Size", "value": 1500 },
    { "param": "MSS Size", "value": 1460 },
    { "param": "TCP Connection", "value": 79 },
    { "param": "RWIN Size", "value": 180224 }
  ],
  "ipv4_addressing": [
    { "param": "Device IPv4 Address", "value": "10.x.x.x" },
    { "param": "Device IPv4 Subnet Mask", "value": "255.255.0.0" },
    { "param": "DNS Address #1", "value": "x.x.x.x" },
    { "param": "DNS Address #2", "value": "x.x.x.x" },
    { "param": "Remote Gateway Address", "value": "10.x.0.1" },
    { "param": "IPv4 Packets Sent", "value": 37897022 },
    { "param": "IPv4 Packets Received", "value": 33953230 },
    { "param": "Link Uptime", "value": "0D 2H 56M 31S" }
  ]
}
```
- **Decoding Note:** `value` can be either `String` OR `Int` (e.g., `MTU Size: 1500`, `IPv4 Packets Sent: 37897022`). Use a flexible decoder (`String` or `Int` -> `String`). Optional top-level arrays when configured: `ipv6_addressing`, `ds_lite`, `_6rd`.

### 1.5 Ethernet / LAN Port Status
- **Endpoint:** `POST /status_lanstatus_ipv6.cmd`
- **Body:** *(empty)*
- **Live Response:**
```json
[
  {
    "type": "Ethernet",
    "rate": "Disconnected",
    "port_id": 1,
    "packetsSent_ipv4": 0,
    "packetRecv_ipv4": 0,
    "packetsSent_ipv6": 0,
    "packetRecv_ipv6": 0
  },
  {
    "type": "Ethernet",
    "rate": "1000M",
    "port_id": 4,
    "packetsSent_ipv4": 3859421,
    "packetRecv_ipv4": 7752274,
    "packetsSent_ipv6": 2,
    "packetRecv_ipv6": 0
  }
]
```

### 1.6 Wireless Status (All 16 SSIDs) & Per-SSID Connected Clients
- **All SSIDs Status:** `POST /wlinfo.cmd` with `action=get_status`
- **Live Response:** Array of 16 objects (indices `0..7` = 2.4 GHz, `8..15` = 5 GHz):
```json
[
  {
    "ssid": "HomeWiFi-2.4G",
    "broadcast": 1,
    "radio": 1,
    "state": 1,
    "mode": "gn",
    "frequency": "2.4GHz",
    "channelMode": 1,
    "channel": 1,
    "secured": 1,
    "secureType": "psk2",
    "MACAuthFilter": 0,
    "wps": 1,
    "wpsType": "Push Button",
    "wmm": 1,
    "wmm_apsd": 0,
    "wirelessPacketsSent": 8326798,
    "wirelessPacketsReceived": 6187359,
    "wirelessPacketsSentIPv6": 2,
    "wirelessPacketsReceivedIPv6": 0
  }
]
```
- **Per-SSID Wireless Clients:** `POST /wireless_device.cmd` with `action=loadTableData&instanceIndex=<0..15>` (0-based index into `wlinfo.cmd get_status` array!)
- **Live Response (`instanceIndex=0`):**
```json
[
  {
    "type": 2,
    "name": "archmac",
    "ip": "192.168.1.22",
    "mac": "aa:bb:cc:dd:ee:01",
    "protocol": "n",
    "status": 3,
    "sig_strength": -63,
    "ds_data_rate": 144,
    "us_data_rate": 104
  }
]
```
- **Wi-Fi Config Visibility:** `POST /wlinfo.cmd` with `action=get_wifi_config` -> `{"hide_2dot4G": 0, "hide_5G": 0}`

### 1.7 Wireless Analyzer (Channel Utilization, Interference & Full Client PHY Telemetry)
Two endpoints power the Support → Wireless Analyzer page:

1. **Radio RF Telemetry:** `POST /wlinfo.cmd`
   - **Params:** `action=get_radio_status&frequency=2dot4g&idx=1` (or `frequency=5g&idx=2`; `idx` is a monotonic counter echoed back)
   - **Live Response (`5g`):**
   ```json
   {
     "idx": "2",
     "wireless_radio": 1,
     "wireless_mode": "ac",
     "frequency": "5GHz",
     "channel_mode": 1,
     "operating_channel": 36,
     "channel_bandwidth": 80,
     "channel_free_time": 902,
     "channel_utilization": 75,
     "channel_interference_time": 23,
     "wireless_packets_sent": 6595976,
     "wireless_packets_received": 7724769,
     "wireless_packets_dropped": 371
   }
   ```
   - **Scaling:** `channel_utilization`, `channel_interference_time`, and `channel_free_time` are in **tenths of a percent** (`÷ 10.0`, e.g., `902` = `90.2%`, `75` = `7.5%`, `23` = `2.3%`). `channel_mode`: `1` = Auto Select, `0` = Manual.

2. **Associated Wi-Fi Devices (Per Radio):** `POST /wlinfo.cmd`
   - **Params:** `action=get_radio_associated_devices&frequency=2dot4g&idx=1` AND `action=get_radio_associated_devices&frequency=5g&idx=2`
   - **CRITICAL:** Calling without `frequency` returns ONLY 2.4 GHz devices! You MUST call once for `2dot4g` and once for `5g` and merge the `table` arrays.
   - **Live Response (`5g`, sanitized):**
   ```json
   {
     "table": [
       {
         "type": 2,
         "ssid": "HomeWiFi-5G",
         "name": "DESKTOP-WORK",
         "ip": "192.168.1.5",
         "mac": "aa:bb:cc:dd:ee:02",
         "protocol": "ac",
         "status": 3,
         "sig_strength": -64,
         "ds_data_rate": 585,
         "us_data_rate": 650,
         "tx_retries": 0,
         "uptime": 893,
         "datarate": 4040,
         "stachanutilization": 31,
         "bss_transition": 1
       }
     ]
   }
   ```
   - **Field Meanings & Units:**
     - `type`: Device icon index (`0..17`, see Section 3.1)
     - `status`: Signal quality bar level (`0..4`)
     - `sig_strength`: RSSI in dBm (e.g., `-64`)
     - `ds_data_rate` / `us_data_rate`: PHY rate in Mbps
     - `tx_retries`: Transmit retry packet count
     - `uptime`: Associated session uptime in seconds
     - `datarate`: Current active DS throughput in **Kbps** (`÷ 1000.0` = Mbps, e.g., `4040` = `4.04 Mbps`)
     - `stachanutilization`: Per-station channel airtime in **tenths of a percent** (`÷ 10.0`, e.g., `31` = `3.1%`)
     - `bss_transition`: `1` = 802.11v BSS Transition Supported, `0` = Not Supported

### 1.8 Active NAT Conntrack Table
- **Endpoint:** `POST /cgi_parameter_value.cmd`
- **Params:** `action=get&ejGetOtherVal=nattable`
- **Live Response:**
```json
{
  "nattable": "udp      17 30 src=192.168.1.243 dst=157.180.28.32 sport=41641 dport=3478 src=157.180.28.32 dst=10.x.x.x sport=3478 dport=1030 mark=0 use=2|tcp      6 431999 ESTABLISHED src=192.168.1.22 dst=140.82.113.4 sport=54210 dport=443 ..."
}
```
- **Parsing Rules (from `statusNattableController`):**
  - If `nattable` contains `"NAT is disabled."` -> empty / disabled.
  - Split on `|` into raw Linux `nf_conntrack` entries; skip entries with `length < 10` or containing `"unknown"`.
  - Strip first 9 chars (`entry.substring(9)`), split on `" "` (whitespace).
    - Token `[0]`: IP protocol number (`6` = `tcp`, `17` = `udp`, `1` = `icmp`, `2` = `igmp`, `47` = `gre`, `50` = `esp`, `51` = `ah`, etc. — full IANA 0..137 table in `core.js`).
    - Token `[1]`: Remaining conntrack timeout in seconds.
    - First occurrence of `src=`, `dst=`, `sport=`, `dport=` (within first 8 tokens) gives LAN source IP/port and remote destination IP/port; skip if `src == dst` or any of the 4 is missing.

### 1.9 Kernel Routing Table
- **Endpoint:** `POST /cgi_parameter_value.cmd`
- **Params:** `action=get&ejGetOtherVal=sysInfo.routeTable`
- **Live Response:**
```json
{
  "sysInfo.routeTable": "0.0.0.0 | 10.41.0.1 | 0.0.0.0| UG | 0 |  | veip0.1,10.41.0.0 | 0.0.0.0 | 255.255.0.0| U | 0 |  | veip0.1,192.168.1.0 | 0.0.0.0 | 255.255.255.0| U | 0 |  | br0"
}
```
- **Parsing Rules:** Split by `,` into rows, then split each row by `|` (trimming whitespace):
  - `[0]` Destination Network, `[1]` Gateway, `[2]` Netmask, `[3]` Flags (`UG`/`U`), `[4]` Metric, `[5]` Ref/Use, `[6]` Interface (`veip0.1`, `br0`).

### 1.10 Security Overview Status
- **Endpoint:** `POST /cgi_parameter_value.cmd`
- **Params:**
  - `action=get`
  - `ejGetOtherVal=appForwardTable,currVrtSrv_tr69,PortForwarding,dmzHost,selectip_level,sysInfo.enblNat,currUpnpRule`
  - `ejGetVal=fwInVal,fwOutVal,fwLevel,fwip,enblLan2,enblUpnp`
- **Live Response:**
```json
{
  "fwInVal": "00000000000000",
  "fwOutVal": "00000000000000",
  "fwLevel": "Basic",
  "fwip": "0.0.0.0",
  "enblLan2": "0",
  "enblUpnp": "1",
  "appForwardTable": "",
  "currVrtSrv_tr69": "",
  "PortForwarding": "",
  "dmzHost": "0|",
  "selectip_level": "",
  "sysInfo.enblNat": "1",
  "currUpnpRule": "192.168.1.249/34721/34721/41641/41641/UDP|192.168.1.22/31550/31550/41641/41641/UDP"
}
```
- **Parsing Rules:**
  - `dmzHost`: `<0|1>|<ip>`
  - `currUpnpRule`: `|`-delimited rows of `internalIP/extPortStart/extPortEnd/intPortStart/intPortEnd/protocol`
  - `PortForwarding`: `|`-delimited rows of `portStart/portEnd,proto,localIP,...,...,enabled(0|1)`
  - `appForwardTable`: `|`-delimited rows of `appName/localIP`
  - `currVrtSrv_tr69`: `|`-delimited rows of `.../ruleDesc/localIP`
  - Default `fwInVal`/`fwOutVal` signatures: Low = `79FFFFFFFFFFFF` / `7FFFFFFFFFFFFF`, Medium = `0000000001E0FC` / `7FFFFFFFFFFFFF`, High = `0000000001E0DC` / `7FFFFFFFFFFFDF`.

### 1.11 WAN Type, G.fast Status & Firmware Dual-Bank Info
- **WAN Link Type:** `POST /wantype.cmd` (empty body) -> plain text `"OPTICAL_GPON"`
- **G.fast Status:** `POST /gfast_status.cmd` with `action=getGfastStatus`
  - On GPON 844G-1 returns `#ERROR_019` ("This page is not supported.").
  - On 844F/G.fast models returns JSON `{ "generalStatusObj": { "Bonding Mode": 0|1, "Line 1": 0|1, "Line 2": 0|1, "Connection Status": 0|1, "Connection Up Time": <sec>, "Firmware Version": "..." }, "line Status": [...] }`.
- **WAN Link Check (Golden Config guard):** `POST /wanlinkstatuscheck.cmd` -> `#ERROR_121` (if WAN has ever linked) or `#ERROR_122` (if WAN down).
- **Dual-Bank Software Image Status:** `POST /software.cmd` (empty body):
  ```json
  {
    "active_image": "Image1",
    "image1_status": "COMPLETE",
    "image1_version": "12.2.12.0.184",
    "image2_status": "COMPLETE",
    "image2_version": "12.2.8.9.14"
  }
  ```
- **Firmware Upgrade History:** `POST /upgrade_history.cmd` (empty body):
  ```json
  {
    "history": [
      { "version": "12.2.8.9.14", "time": "10:26 AM", "date": "5/17/2020", "type": "OMCI", "image": 2, "status": "Complete" },
      { "version": "12.2.12.0.184", "time": "5:28 AM", "date": "8/15/2021", "type": "OMCI", "image": 1, "status": "Complete" }
    ]
  }
  ```

---

## 2. Full Wi-Fi Control

### SSID `instanceIndex` Map (Calix 844G-1)

| `instanceIndex` | Band | Role | Default/Example Name | Notes |
| --- | --- | --- | --- | --- |
| `1` | 2.4 GHz | Primary SSID | `HomeWiFi-2.4G` | Main 2.4 GHz network |
| `2` | 2.4 GHz | Guest SSID | `2.4GHz_GuestXXXXXX` | Supports isolated Guest subnet (`192.168.9.0/24`) & APAS |
| `3`–`4` | 2.4 GHz | Operator 1–2 | `2.4GHz_Operator_1..2` | Supports L2 bridge & isolated subnet |
| `5`–`8` | 2.4 GHz | Operator 3–6 | `2.4GHz_Operator_3..6` | Also supports Community Wi-Fi (rate limit, client limit, VLAN, blacklist) |
| `9` | 5 GHz | Primary SSID | `HomeWiFi-5G` | Main 5 GHz network |
| `10` | 5 GHz | Guest SSID | `5GHz_GuestXXXXXX` | Supports isolated Guest subnet (`192.168.9.0/24`) & APAS |
| `11` | 5 GHz | IPTV / Video SSID | `5GHz_IPTV_SSIDXXXXXX` | Dedicated Video WPS SSID |
| `12`–`15` | 5 GHz | Operator 1–4 | `5GHz_Operator_1..4` | Index `13..15` support Community Wi-Fi parameters |
| `16` | 5 GHz | Mesh Backhaul SSID | `5GHz_Backhaul_SSIDXXXXXX` | Hidden backhaul SSID (`enable: 1`, `broadcast: 0`) |

### 2.1 Radio Setup (2.4 GHz & 5 GHz)
- **Read:** `POST /wlinfo.cmd` with `action=get_radio_setup&frequency=2dot4g` (or `5g`)
- **Live Response (2.4 GHz):**
```json
{
  "status": {
    "instanceIndex": 1,
    "enabled": 1,
    "mode": "gn",
    "band": 20,
    "channel": 0,
    "power": 100,
    "multicast_forwarding": 1,
    "airtimefairness": 1,
    "frameburst": 1,
    "fcs": 0
  },
  "options": {
    "channel": {
      "_20MHz": [{ "l": "Auto", "v": 0 }, { "l": 1, "v": 1 }, "... up to 11"],
      "_40MHz": [{ "l": "Auto", "v": 0 }, { "l": 1, "v": 1 }, "... up to 7"]
    }
  }
}
```
- **Live Response (5 GHz):**
```json
{
  "status": {
    "instanceIndex": 9,
    "enabled": 1,
    "mode": "ac",
    "band": 80,
    "power": 100,
    "dfs": 0,
    "fcs": 0,
    "suppress_dfs": 0,
    "multicast_forwarding": 1,
    "channel": 0,
    "mimo": 1,
    "pmf": 0
  },
  "options": {
    "channel": {
      "_20MHz": [{ "l": "Auto", "v": 0 }, { "l": 36, "v": 36 }, "... 40,44,48,149,153,157,161"],
      "_40MHz": [{ "l": "Auto", "v": 0 }, { "l": 36, "v": 36 }, { "l": 44, "v": 44 }, { "l": 149, "v": 149 }, { "l": 157, "v": 157 }],
      "_80MHz": [{ "l": "Auto", "v": 0 }, { "l": 36, "v": 36 }, { "l": 149, "v": 149 }],
      "_20MHz_DFS": ["Auto, 36..64, 100..112, 132, 136, 149..161"],
      "_40MHz_DFS": ["Auto, 36, 44, 52, 60, 100, 108, 132, 149, 157"],
      "_80MHz_DFS": ["Auto, 36, 52, 100, 149"]
    }
  }
}
```
- **Write:** `POST /wireless_radiosetup.wl`
  - **Common Params:**
    - `wlRadioEnbl`: `0` | `1`
    - `wlBand`: `"2.4GHz"` | `"5GHz"`
    - `wlBandwidth`: `"20"` | `"40"` (2.4 GHz; forced to `"20"` when mode has no `"n"`) | `"20"` | `"40"` | `"80"` (5 GHz; `"80"` only when `wlMode == "ac"`)
    - `wlChannel`: `0` (Auto) or valid channel integer from `options.channel`
    - `wlTxPwrPcnt`: `10`, `20`, `30`, `40`, `50`, `60`, `70`, `80`, `90`, `100`
    - `wlMode`: 2.4 GHz: `"bgn"`, `"gn"`, `"n"`, `"bg"`, `"g"`, `"b"`; 5 GHz: `"ac"` (802.11ac+n), `"n"` (802.11n only)
    - `instanceIndex`: `1` (2.4 GHz) | `9` (5 GHz)
    - `wlHasWmf`: `0` | `1` (Wireless Multicast Forwarding; 5 GHz always sends `1`)
  - **2.4 GHz-only Params:**
    - `wlFrameBurst`: `0` | `1`
    - `wlatf`: `0` | `1` (Airtime Fairness)
  - **5 GHz-only Params:**
    - `dfs`: `0` | `1` (Dynamic Frequency Selection channels 52–144)
    - `fcs`: `0` | `1` (Fast Channel Select; Broadcom `5wl type == "bcm"` & Auto channel only)
    - `mimo`: `0` | `1` (MU-MIMO; forced `0` when `wlMode == "n"`)
    - `pmf`: `0` | `1` (802.11w Protected Management Frames)

### 2.2 Advanced Radio Setup (Country Code & Non-802.11v Band Steering)
- **Read:** `POST /wlinfo.cmd` with `action=get_radio_setup_advance`
- **Live Response:**
```json
{
  "countryCode": "US",
  "supportedCountries": "AU,CA,US",
  "Non_11v_enable": 0
}
```
- **Write:** `POST /wladv.cmd`
  - **Params:**
    - `countryCode`: 2-letter ISO code from `supportedCountries` (e.g., `"US"`, `"CA"`, `"AU"`) — **Warning:** changing `countryCode` re-initializes both radios!
    - `Non_11v_enable`: `0` (Disable) | `1` (Enable steering for non-802.11v legacy clients)

### 2.3 Multiple SSIDs & Guest Wi-Fi Configuration
- **Read:** `POST /wlinfo.cmd` with `action=get_ssid_setup&frequency=2dot4g` (or `5g`)
- **Live Response (Primary, Guest, and Operator/Community entries):**
```json
[
  {
    "instanceIndex": 1,
    "name": "HomeWiFi-2.4G",
    "broadcast": 1,
    "l2bridge": 0,
    "enable": 1,
    "clientsIsolation": 1,
    "splitHorizon": 0,
    "apasRGGNState": 0
  },
  {
    "instanceIndex": 2,
    "name": "2.4GHz_GuestXXXXXX",
    "broadcast": 1,
    "l2bridge": 0,
    "enable": 0,
    "clientsIsolation": 0,
    "splitHorizon": 0,
    "interIsolation": 1,
    "startIP": " ",
    "endIP": " ",
    "mask": " ",
    "gateway": " ",
    "apasRGGNState": 0
  },
  {
    "instanceIndex": 5,
    "name": "2.4GHz_Operator_3",
    "broadcast": 0,
    "l2bridge": 0,
    "enable": 0,
    "clientsIsolation": 1,
    "splitHorizon": 0,
    "interIsolation": 0,
    "startIP": " ",
    "endIP": " ",
    "mask": " ",
    "gateway": " ",
    "rate_limit_enabled": 0,
    "upstream_limit": 0,
    "downstream_limit": 0,
    "communitywifi": 0,
    "vlan": 0,
    "pbit": 0,
    "client_limits": 0,
    "black_lists": " ",
    "apasRGGNState": 0
  }
]
```
> **Subtlety:** Unconfigured string fields (`startIP`, `endIP`, `mask`, `gateway`, `black_lists`) come back as a single space `" "`! For Guest SSID (`instanceIndex == 2`, `6`, or `10`), the UI defaults blank subnet values to `gateway="192.168.9.1"`, `startIP="192.168.9.2"`, `endIP="192.168.9.254"`, `mask="255.255.255.0"`.  
> **Semantics Warning:** In the UI HTML, `clientsIsolation` (`wlAPIsolation`) is labeled **"Allow WiFi stations to communicate with each other"** — so `1` = stations CAN talk (isolation OFF), `0` = stations CANNOT talk (client isolation ON)! Conversely, `splitHorizon=1` forwards client traffic to WAN only, and `interIsolation=1` isolates the SSID onto its own separate LAN subnet.

- **Write:** `POST /wireless_multiplessid.wl`
  - **Always Sent:**
    - `instanceIndex`: `1..8` (2.4 GHz) or `9..16` (5 GHz)
    - `wlEnbl`: `0` | `1` (if `0`, no other params need to be sent)
  - **When `wlEnbl == 1`:**
    - `wlBroadcast`: `0` (Hidden) | `1` (Broadcast)
    - `wlSsid`: 1–32 chars (must be unique across SSIDs on that band)
    - `wlAPIsolation`: `0` | `1` (see semantics warning above)
    - `l2bridge`: `0` | `1` (mutually exclusive with `wlInterIsolation` and `communitywifi`)
    - `splitHorizon`: `0` | `1` (Support-level account only: forward to WAN only)
  - **For Non-Primary SSIDs (array index > 0, i.e., Guest/Operator):**
    - `wlInterIsolation`: `0` | `1` (separate Guest subnet; must be `0` in WAP mode)
    - *(If `wlInterIsolation == 1`)* `gateway`, `startIP`, `endIP`, `netmask`
    - `apasRGGNState`: `0` | `1` (Any Port Any Service Guest VLAN; if `1`, also `apasVlanID` `1..4093`, `apasPriority` `0..7`)
    - `communitywifi`: `0` | `1` (array index ≥ 4 only)
    - *(If `communitywifi == 1`)* `client_limits` (`1..64`), `rate_limit_enabled` (`0`|`1`), `upstream_limit` (Kbps), `downstream_limit` (Kbps), `vlan` (`0` untagged or `1..4093`), `pbit` (`0..7`), `black_lists` (comma-separated MACs)

### 2.4 Wireless Security (Per SSID)
- **Read:** `POST /wlinfo.cmd` with `action=get_security&frequency=2dot4g` (or `5g`)
- **Live Response (redacted):**
```json
[
  {
    "instanceIndex": 1,
    "name": "HomeWiFi-2.4G",
    "authMode": "psk2",
    "authType": "open",
    "wpaPsk": "<REDACTED>",
    "wpa": "aes",
    "customWpaPsk": "<REDACTED>",
    "isCustom": "1",
    "defaultWpaPsk": "<REDACTED>",
    "serverip": "",
    "secret": "<REDACTED>",
    "port": 1812,
    "group_key_interval": 0,
    "wepKeyTable": {
      "key1": { "value": "<REDACTED>", "bits": 1, "checked": 1 },
      "key2": { "value": "<REDACTED>", "bits": 1, "checked": 0 },
      "key3": { "value": "<REDACTED>", "bits": 1, "checked": 0 },
      "key4": { "value": "<REDACTED>", "bits": 1, "checked": 0 }
    }
  }
]
```
- **Write:** `POST /wireless_security.wl`
  - **Always Sent:** `instanceIndex` (`1..16`)
  - **WPA / WPA2-Personal (`authMode` in `"psk2"`, `"psk+psk2"`, `"psk"`):**
    - `wlAuthMode`: `"psk2"` | `"psk+psk2"` | `"psk"`
    - `wlWpa`: `"aes"` (mandatory for `psk2`) | `"tkip aes"` | `"tkip"`
    - `isCustom`: `"0"` (factory default PSK) | `"1"` (custom PSK)
    - `wlWpaPsk`: 8–63 printable ASCII chars (`/^[\x20-\x7e]*$/`)
  - **Security Off (`authMode == "off"`):**
    - `wlAuthMode`: `"disabled"` *(NOTE: Read returns `"off"`, Write expects `"disabled"`!)*
    - `wlAuthType`: `"open"`
  - **WPA2-Enterprise RADIUS (`authMode == "8021x"`):**
    - `wlAuthMode`: `"8021x"`, `serverip` (IPv4), `port` (`0..65535`, default `1812`), `secret` (8–63 alphanumeric), `group_key_interval` (integer)
  - **WEP (legacy, `authMode == "wep"`):**
    - `wlAuthMode`: `"wep"`, `wlKeyIndex`: `1..4`, `wlKey<n>`: key string, `wlKeyBit`: `"1"` (64-bit: 5 ASCII / 10 hex) | `"0"` (128-bit: 13 ASCII / 26 hex), `wlAuthType`: `"open"` | `"shared"`

### 2.5 WMM (Wi-Fi Multimedia)
- **Read:** `POST /wlinfo.cmd` with `action=get_wmm` *(accepts optional `wlInstanceIndex`, router ignores it and returns global WMM)*
- **Live Response:**
```json
{ "wlWme": 1, "wlWmeApsd": 0 }
```
- **Write:** `POST /wmm.wl`
  - **Params (verified in `wireless2dot4gWmmController`):**
    - `wlWme`: `0` | `1` (WMM QoS)
    - `wlWmeApsd`: `0` | `1` (WMM Power Save / U-APSD; forced `0` if `wlWme == 0`)
    - `instanceIndex`: `1` *(Note: `core.js` sends `instanceIndex`, NOT `wlInstanceIndex`!)*

### 2.6 WPS (Push-Button + Master Enable/Disable)
- **Read WPS Enable State:** `POST /wlinfo.cmd` with `action=get_wps_enable` -> `{"enable": 1}`
- **Toggle WPS Enable/Disable:** `POST /wps.cmd` with `action=set&wpsEnable=0` (or `1`)
- **Start WPS PBC Session (120s window):** `POST /wps.cmd` with `action=start` (returns `""` on success, or `#ERROR_xxx` string on error)
- **Poll WPS Session Status:** `POST /wps.cmd` with `action=check`
  - **Returns plain integer:**
    - `0` = Failed / Timeout
    - `1` = Idle / In Progress (still searching when active)
    - `2` = Wireless device attached (Success!)
    - `3` = Failed / Overlap error

### 2.7 Wireless MAC Authentication Filter (Per SSID)
- **Read:** `POST /wlinfo.cmd` with `action=get_MAC_authentication&frequency=2dot4g` (or `5g`)
- **Live Response (obfuscated single-letter schema `A..K`):**
```json
[
  {
    "A": "HomeWiFi-2.4G",
    "instanceIndex": 1,
    "B": 0,
    "C": 1,
    "D": [
      {
        "E": 2,
        "F": "archmac",
        "G": "192.168.1.22",
        "H": "aa:bb:cc:dd:ee:01",
        "I": "802.11",
        "J": 0,
        "K": 0
      }
    ]
  }
]
```
- **Field Key Map:**
  - `A`: SSID Name (`String`)
  - `instanceIndex`: SSID instance index (`1..8` for 2.4G, `9..16` for 5G)
  - `B`: Filter Enabled (`0` = Disabled, `1` = Enabled)
  - `C`: Restrict Mode (`0` = Allow / Whitelist, `1` = Deny / Blacklist)
  - `D`: Array of known/configured devices:
    - `E`: Device icon index (`0..17`)
    - `F`: Device hostname
    - `G`: IP address
    - `H`: MAC address (`xx:xx:xx:xx:xx:xx`)
    - `I`: Connection type (`"802.11"`, `"Ethernet"`, etc.)
    - `J`: Checked in Allow-list (`0` | `1`)
    - `K`: Checked in Deny-list (`0` | `1`)
- **Write:** `POST /wlmacflt.cmd`
  - **Disable filter:** `instanceIndex=<n>&enabled=0`
  - **Enable/Update filter:** `instanceIndex=<n>&enabled=1&restrictType=allow` (or `deny`) `&macList=aa:bb:cc:dd:ee:01,aa:bb:cc:dd:ee:02`
  - **Note:** `macList` is the **complete** comma-separated list of active MACs for that mode (at least 1 MAC required when `enabled=1`). Removing a MAC means re-POSTing `macList` without it (or setting `enabled=0` if empty).

### 2.8 Quick Wireless, Backhaul WPS, Video WPS & WAP Mode Setup
- **Quick Wireless Read:** `POST /wlinfo.cmd` with `action=get_wireless_quick`
  ```json
  {
    "wlEnbl": 1, "wlRadioEnbl": 1, "wlSsid": "HomeWiFi-2.4G",
    "wlWpaPsk": "<REDACTED>", "wapMode": 0,
    "wlOtherSsid": [{ "name": "2.4GHz_GuestXXXXXX" }], "SoniqEnable": 0
  }
  ```
- **Quick Wireless Write:** `POST /html/quick/quick_wireless.wl` with `wlEnbl`, `wlRadioEnbl`, `wlSsid`, `wlWpaPsk`, `wlAuthMode=psk+psk2`, `instanceIndex=1`, `wapMode` (`0`=RG, `1`=WAP, `2`=WAP+IGMP), `SoniqEnable` (`0`|`1` — Calix Soniq Mesh). *(Changing `wapMode` triggers a reboot!)*
- **5 GHz Backhaul WPS:** `POST /backhaul_wps.cmd` with `action=start` and `action=check` (same `0/1/2/3` return codes as `wps.cmd`).
- **5 GHz Video/IPTV WPS:** `POST /video_wps.cmd` with `action=start` and `action=check` (returns `#ERROR_081` when IPTV SSID is disabled).
- **WAP Setup Read:** `POST /wapSetup.cmd` with `action=get` -> `{"wap_mode": 2}` (when in WAP mode also returns `ip_mode`, `static_ip_addr`, `static_gateway`, `static_subnet_mask`).
- **WAP Setup Write *(REBOOTS ROUTER)*:** `POST /wapSetup.cmd` with `action=set&ip_mode=DHCP` (or `ip_mode=Static&static_ip_addr=...&static_gateway=...&static_subnet_mask=...&static_dns=...&static_dns2=...`).

---

## 3. Devices & Access Control

### 3.1 Connected Devices Table & Rename / Icon Edit
- **Read All Devices (Active + Inactive):** `POST /device_table.cmd` with `action=get`
- **Live Response (sanitized):**
```json
[
  {
    "deviceName": "DESKTOP-WORK",
    "ipAddress": "192.168.1.236",
    "macAddress": "aa:bb:cc:dd:ee:03",
    "interfaceType": "Ethernet",
    "addressSource": "DHCP",
    "icon": 2,
    "isActive": 1
  }
]
```
- **Edit / Rename Device & Change Icon:** `POST /device_table.cmd`
  - **Params:**
    - `action`: `set`
    - `lan_device_ip`: current device IPv4 address (e.g. `192.168.1.22`)
    - `lan_device_mac`: device MAC address (e.g. `aa:bb:cc:dd:ee:01`)
    - `new_device_name`: alphanumeric + `-` + `_` only (`/^[A-Za-z0-9-_]*$/`, max 15 chars)
    - `icon_index`: string `"0"`..`"16"`

**Device Icon Index Map (`icon` / `icon_index` / `type`):**

| Index | Label | CSS Class | Index | Label | CSS Class |
| --- | --- | --- | --- | --- | --- |
| `0` | Camera | `icon-digital-camera` | `9` | Router | `icon-ethernet-wireless-router` |
| `1` | Cell Phone | `icon-cellphone` | `10` | Satellite Receiver | `icon-rf-satelite` |
| `2` | Computer | `icon-computer` | `11` | Server | `icon-server` |
| `3` | Gaming Console | `icon-game-console` | `12` | Video Camera | `icon-video-camera` |
| `4` | iPhone | `icon-iphone` | `13` | Wii | `icon-wii` |
| `5` | IPTV STB | `icon-iptv` | `14` | X-Box 360 | `icon-xbox` |
| `6` | Phone | `icon-ip-phone` | `15` | Tablet | `icon-ipad` |
| `7` | Printer | `icon-printer` | `16` | Smart TV | `icon-ethernet-tv` |
| `8` | PS-3 | `icon-ps3` | `17` | *(Unhealthy / status only)* | `icon-unhealthy` |

### 3.2 DHCP Static Reservations (Read / Add / Remove)
- **Read:** `POST /dhcp_reservation.cmd` with `action=init`
- **Live Response:**
```json
{
  "dhcpEnbled": 1,
  "dhcpStart": "192.168.1.2",
  "dhcpEnd": "192.168.1.254",
  "staticIpLease": [
    { "mac": "aa:bb:cc:dd:ee:04", "ip": "192.168.1.100" }
  ]
}
```
> Note spelling: `"dhcpEnbled"` (missing `a`) in router JSON!
- **Add Static Lease:** `POST /dhcpdstaticlease.cmd`
  - **Params:** `action=add&mac=aa:bb:cc:dd:ee:04&static_ip=192.168.1.100`
- **Remove Static Lease:** `POST /dhcpdstaticlease.cmd`
  - **Params:** `action=remove&rmLst=aa:bb:cc:dd:ee:04` (MAC address)

### 3.3 Website Blocking (URL Filter)
- **Read All Rules:** `POST /websiteBlockingAssociation.cmd` with `action=readall`
  - **Response:** Empty string `""` if none, or pipe-delimited rows of `ipAddress,websiteUrl`:
    `0.0.0.0,example.com|192.168.1.22,facebook.com`
    (`0.0.0.0` = "All LAN Devices").
- **Add Rule:** `POST /websiteBlockingAssociation.cmd`
  - **Params:** `action=add&ipAddress=0.0.0.0&website=example.com` (strip trailing `/`; `0.0.0.0` blocks for all LAN devices, or pass a specific LAN subnet IP).
- **Remove Rule:** `POST /websiteBlockingAssociation.cmd`
  - **Params:** `action=remove&ipAddress=0.0.0.0&website=example.com`

### 3.4 Service Blocking (Port-Based Outbound Blocking)
Uses 4 endpoints: catalog rules (`serviceBlockingRules.cmd`, `serviceBlockingRule.cmd`) and per-device associations (`serviceBlockingAssociations.cmd`, `serviceBlockingAssociation.cmd`).

1. **List Available Service Rules (Factory + Custom):**
   - `POST /serviceBlockingRules.cmd` with `action=readall`
   - **Live Response (pipe-delimited):**
     `RuleName,isCustom,Proto:PortStart:PortEnd:InternalPort;Proto2:Start:End:Int|...`
     Example: `FTP,0,TCP:21:21:21|E-mail,0,TCP:25:25:25;TCP:110:110:110;TCP:143:143:143`
     (`isCustom`: `"0"` = factory preset, `"1"` = custom rule).
2. **Read Single Rule:** `POST /serviceBlockingRule.cmd` with `action=readall&ruleName=<name>`
3. **Create Custom Service Rule:** `POST /serviceBlockingRule.cmd`
   - **Params:** `action=add&ruleName=<name>&protocol=TCP|UDP|TCP/UDP&portStart=<1..65535>&portEnd=<1..65535>&isCustom=1`
4. **Edit Custom Service Rule:** `POST /serviceBlockingRule.cmd`
   - **Params:** `action=edit&oldRuleName=<n>&newRuleName=<n>&oldPortStart=<s>&newPortStart=<s>&oldPortEnd=<e>&newPortEnd=<e>&oldProtocol=<p>&newProtocol=<p>`
5. **Remove Custom Service Rule Port Entry:** `POST /serviceBlockingRule.cmd`
   - **Params:** `action=remove&ruleName=<n>&protocol=<p>&portStart=<s>&portEnd=<e>&isCustom=1`
6. **List Blocked Service Associations:** `POST /serviceBlockingAssociations.cmd` with `action=readall`
   - **Response:** `""` or pipe-delimited `ipAddress,serviceName|...`
7. **Block Service for Device/IP:** `POST /serviceBlockingAssociation.cmd`
   - **Params:** `action=add&ipAddress=192.168.1.22&ruleName=FTP`
8. **Unblock Service for Device/IP:** `POST /serviceBlockingAssociation.cmd`
   - **Params:** `action=remove&ipAddress=192.168.1.22&ruleName=FTP`

### 3.5 Scheduled Access (Parental Controls / Time-of-Day Rules)
- **Check Parental Control Ownership:** `POST /apps_status.cmd` (empty body) -> `{"scheduleType": "ewi"}` (if `"map"`, parental control is locked to mobile app and returns `#ERROR_138`).
- **Read Rules:** `POST /cgi_parameter_value.cmd` with `action=get&ejGetOtherVal=scheduleAccessList`
  - **Response:** `{"scheduleAccessList": ""}` or pipe-delimited rows of `id/macAddress/days/startTime/endTime`
- **Add Schedule Rule:** `POST /detail_access.tod`
  - **Params:**
    - `action`: `add`
    - `mac`: `aa:bb:cc:dd:ee:01` (colon-separated)
    - `days`: integer bitmask sum:
      - `Monday = 1`, `Tuesday = 2`, `Wednesday = 4`, `Thursday = 8`, `Friday = 16`, `Saturday = 32`, `Sunday = 64`, `All Days = 127`
    - `start_time`: minutes from midnight in 15-min steps (`0..1425`, e.g. `540` = `09:00`)
    - `end_time`: minutes from midnight in 15-min steps (`15..1440`, e.g. `1320` = `22:00`; must be `> start_time`)
    - `username`: `<mac>_<days><start_time><end_time>` (unique rule ID used by router)
- **Remove Schedule Rule:** `POST /detail_access.tod`
  - **Params:** `action=remove&rmLst=<rule.id>` (the `id` from `scheduleAccessList` field `[0]`, i.e., `username`)

---

## 4. Network, Routing & QoS

### 4.1 DHCP Server & LAN DNS Settings
- **Read:** `POST /cgi_parameter_value.cmd`
  - **Params:** `action=get&ejGetVal=dhcpEthStart,dhcpEthEnd,dhcpSubnetMask,dhcpLeasedTime,enblDhcpSrv,enblDhcpReservation,enblDhcpCfg,ethIpAddress,ethSubnetMask,dnsType,dnsIfcsList,dnsHostName,dnsDomainName,voiceIp,dhcpPrimaryDNS,dhcpSecondaryDNS`
- **Live Response:**
```json
{
  "dhcpEthStart": "192.168.1.2",
  "dhcpEthEnd": "192.168.1.254",
  "dhcpSubnetMask": "255.255.255.0",
  "dhcpLeasedTime": "86400",
  "enblDhcpSrv": "1",
  "enblDhcpReservation": "0",
  "enblDhcpCfg": "0",
  "ethIpAddress": "192.168.1.1",
  "ethSubnetMask": "255.255.255.0",
  "dnsType": "custom",
  "dnsIfcsList": "veip0.1",
  "dnsHostName": "DeviceDHCP",
  "dnsDomainName": "Home",
  "voiceIp": "0.0.0.0",
  "dhcpPrimaryDNS": "1.1.1.1",
  "dhcpSecondaryDNS": "1.0.0.1"
}
```
- **Write:** `POST /dhcpcfg.cmd`
  - **Params (when `enblDhcpSrv == "1"`):**
    - `dnsHostName`, `dnsDomainName` (`/^[a-zA-Z0-9_.-]*$/`, max 32 chars)
    - `enblDhcpSrv`: `"1"` | `"0"`
    - `dhcpServerIP`: LAN gateway IP (e.g. `192.168.1.1`)
    - `dhcpEthStart`, `dhcpEthEnd`: DHCP pool range (cannot include `dhcpServerIP`, `voiceIp`, or `169.254.x.x`)
    - `dhcpSubnetMask`: e.g. `255.255.255.0` (must begin with `255.255.255.`)
    - `dhcpLeasedTime`: seconds (`> 0`, e.g. `86400` = 1 day)
    - `dhcpAutoReserve`: `"0"` (Sticky) | `"1"` (Permanent)
    - `dnsType`: `"default"` (sends `dnsPrimary=192.168.1.1`, `dnsSecondary=205.171.3.25`) | `"custom"` (sends `dnsPrimary`, `dnsSecondary`)
  - **Extra Params when LAN IP or Subnet Mask Changes:**
    - `ethIpAddress_tmp`, `dhcpEthStart_tmp`, `dhcpEthEnd_tmp`, `ethSubnetMask_tmp` *(Warning: changing LAN IP disconnects current sessions until reconnect on new subnet!)*

### 4.2 LAN IPv6 Settings
- **Read:** `POST /lan_setting_ipv6.cmd` with `action=init`
- **Live Response:**
```json
{
  "options": {
    "lan_arr": [{ "l": "Primary Bridge", "v": "1" }]
  },
  "setting": {
    "lan_id": 1,
    "status": "enabled",
    "dhcpv6_server": "stateless",
    "name_server_mode": "auto"
  }
}
```
- **Write:** `POST /lan_setting_ipv6.cmd`
  - **Params:**
    - `action`: `apply`
    - `lan_id`: `"1"` (from `options.lan_arr[].v`)
    - `status`: `"enabled"` (cannot be disabled on Primary Bridge — `#ERROR_048`)
    - `dhcpv6_server`: `"stateful"` | `"stateless"` | `"disabled"`
    - *(Only when `dhcpv6_server == "stateful"`)* `min_iface_id`, `max_iface_id` (lower 64-bit interface IDs, e.g., `::3`..`::ffff`; IDs `1` and `2` reserved -> `#ERROR_135`)
    - `name_server_mode`: `"auto"` | `"static"`
    - *(Only when `name_server_mode == "static"`)* `primary_dns_field`, `secondary_dns_field` (IPv6 addresses)

### 4.3 DNS Host Mapping (Local Split-Horizon DNS)
- **Read:** `POST /dns_host_mapping.cmd` with `action=loadTableData`
  - **Response:** JSON array `[]` or `[{ "dns": "nas.home", "ip": "192.168.1.50" }]`
- **Add Mapping:** `POST /dns_host_mapping.cmd`
  - **Params:** `action=add&hostName=nas.home&ip=192.168.1.50` (IP cannot match router `ethIpAddress` or any `allVlanIp`)
- **Remove Mapping:** `POST /dns_host_mapping.cmd`
  - **Params:** `action=del&hostName=nas.home&ip=192.168.1.50`

### 4.4 Dynamic DNS (DynDNS)
- **Read:** `POST /cgi_parameter_value.cmd` with `action=get&ejGetOtherVal=sysInfo.ddnsInfo,sysInfo.wanInterface`
  - **Live Response:** `{"sysInfo.ddnsInfo": "0|||", "sysInfo.wanInterface": "veip0.1|48:77:46:xx:xx:xx|Connected|..."}`
  - **Parsing:** `sysInfo.ddnsInfo` = `enabled(0|1)|username|escapedPassword|hostname`. WAN interface name = `sysInfo.wanInterface.split("|")[0]` (e.g. `"veip0.1"`).
- **Enable / Add DDNS:** `POST /ddnsmngr.cmd`
  - **Params:** `action=add&service=dyndns&username=<user>&password=<pass>&hostname=<host>&iface=veip0.1`
- **Disable / Remove DDNS:** `POST /ddnsmngr.cmd`
  - **Params:** `action=remove&rmLst=<hostname>`

### 4.5 Static Routes
- **Read All Static Routes:** `POST /staticroutecfg.cmd` with `action=readall`
  - **Response:** `""` when empty, or JSON array `[{ "DestIpAddress": "...", "destSubnetMask": "...", "GatewayIpAddress": "...", "label": "Subscriber" | "Support" }]`
- **Add Static Route:**
  - Subscriber endpoint: `POST /rtroutecfg.cmd` (Support page uses `POST /staticroutecfg.cmd`)
  - **Params:**
    - `action`: `add`
    - `dstAddr`: `<networkIP>/<prefixLen>` (e.g. `10.20.0.0/24`)
    - `dstMask`: `<subnetMask>` (e.g. `255.255.255.0`)
    - `dstGtwy`: `<gatewayIP>` (e.g. `192.168.1.254`)
    - `metric`: `0`
    - `ipver`: `4`
    - `iscustom`: `1`
- **Remove Static Route:** `POST /rtroutecfg.cmd`
  - **Params:** `action=remove&rmLst=<DestIpAddress>|<destSubnetMask>,` *(note trailing comma!)*

### 4.6 QoS Management & Classification Rules
- **Read QoS Master State:** `POST /qosmgmt.cmd` with `action=readall` -> plain text `"1"` (Enabled) or `"0"` (Disabled)
- **Toggle QoS Master State:** `POST /qosmgmt.cmd` with `action=savapply&enblQos=1` (or `0`)
- **Read Classification Rules:** `POST /qoscls.cmd` with `action=readall`
  - **Response:** `""` when empty, or pipe-delimited rows of 10 comma-separated fields:
    `ruleName,direction,dscpCheck,queuekey,srcAddr,srcMask,srcPortStart:srcPortEnd,dstAddr,dstMask,dstPortStart:dstPortEnd`
- **Add Classification Rule:** `POST /qoscls.cmd`
  - **Params:** `action=add`, `ruleName`, `direction` (`LAN` = upstream, `WAN` = downstream), `dscpCheck`, `queuekey`, `srcAddr`, `srcMask`, `srcPort` (`start:end` or `""`), `dstAddr`, `dstMask`, `dstPort` (`start:end` or `""`)
- **Edit Classification Rule:** `POST /qoscls.cmd`
  - **Params:** `action=edit`, plus `old*` and `new*` versions of every field (`oldRuleName`/`newRuleName`, `oldDirection`/`newDirection`, `oldDscpCheck`/`newDscpCheck`, `oldQueuekey`/`newQueuekey`, `oldSrcAddr`/`newSrcAddr`, `oldSrcMask`/`newSrcMask`, `oldSrcPort`/`newSrcPort`, `oldDstAddr`/`newDstAddr`, `oldDstMask`/`newDstMask`, `oldDstPort`/`newDstPort`).
- **Remove Classification Rule:** `POST /qoscls.cmd` with `action=remove&ruleName=<ruleName>`

**QoS `queuekey` Priority Map:**
- Upstream (`direction=LAN`): `"5"` = High, `"6"` = Medium, `"7"` = Low, `"8"` = Best Effort
- Downstream (`direction=WAN`): `"9"` = High, `"10"` = Medium, `"11"` = Low, `"12"` = Best Effort

**QoS `dscpCheck` Value Map (TOS byte = DSCP × 4):**
`"-1"`: default, `"32"`: cs1, `"40"`: af11, `"48"`: af12, `"56"`: af13, `"64"`: cs2, `"72"`: af21, `"80"`: af22, `"88"`: af23 (Video preset), `"96"`: cs3, `"104"`: af31 (VoIP Signaling preset), `"112"`: af32, `"120"`: af33, `"128"`: cs4, `"136"`: af41, `"144"`: af42, `"152"`: af43, `"160"`: cs5, `"184"`: ef (VoIP preset), `"192"`: cs6, `"224"`: cs7.

### 4.7 IPTV DNS Suffixes
- **Read:** `POST /iptvdns.cmd` with `action=loadTableData` -> JSON array `[]` or `[{ "urlname": "*.iptv.example.com" }]`
- **Add:** `POST /iptvdns.cmd` with `action=add&urlname=*.iptv.example.com` (returns `"#0|..."` on success or `#ERROR_114..117`)
- **Remove:** `POST /iptvdns.cmd` with `action=del&urlname=*.iptv.example.com`

### 4.8 WAN Services, Quick WAN DNS & DSCP-to-Pbit (Support / Read-Only Recommended)
- **Quick WAN DNS Read:** `POST /quickstartDNSConfig.cmd` (empty) -> `{"row": [{"iid": 1, "vlanMuxId": 3059, "vlanMuxPr": -1, "label": "ipoe_veip0-3059", "enblNat": 1, "dflt": 1, "DnsType": "veip0.1", "dnsPrimary": "...", "dnsSecondary": "...", "dnsProxy": "DeviceDHCP|Home", "enblIgmp": 1, "connectionType": "DHCP"}]}`
- **Quick WAN DNS Write:** `POST /advanced_ip_wanipaddress.cgi` *(CAUTION: modifies live ISP WAN interface!)*
- **Support WAN VLAN Table Read:** `POST /service_wan_vlan_setting.cmd` with `action=loadTableData` -> JSON `{ "table": [...], "dscp2pbit_map": "<64-char string>", "options": { "l2bridge": [...] } }`
- **DSCP-to-Pbit Map Write:** `POST /dscpToPbitMap.cmd` with `action=set&dscp2pbit_map=<64-digit string>`
- **AE L2 Bridge Read:** `POST /ae_l2bridge.cmd` with `action=loadTableData` -> JSON array (`[]` on GPON 844G-1).

---

## 5. Security & NAT

### 5.1 Port Forwarding
- **Read All Rules:** `POST /portForwardingAssociations.cmd` with `action=readall`
  - **Response:** `""` when empty, or pipe-delimited rows of 7 comma-separated fields:
    `protocol,localIp,localPortStart,localPortEnd,remoteIp,remotePortStart,remotePortEnd`
    Example: `TCP,192.168.1.50,8080,8080,0.0.0.0,8080,8080|TCP/UDP,192.168.1.51,3074,3074,,3074,3074`
    (`remoteIp` of `""` or `"0.0.0.0"` = All Remote IPs).
- **Add Port Forward:** `POST /advancedPortForwarding.cmd`
  - **Params:**
    - `action`: `add`
    - `protocol`: `"TCP"` | `"UDP"` | `"TCP/UDP"`
    - `localIpAddress`: LAN IPv4
    - `localPortStart`, `localPortEnd`: `1..65535` (`localPortStart <= localPortEnd`)
    - `remoteIpAddress`: `""` (All IPs) or specific WAN IPv4
    - `remotePortStart`, `remotePortEnd`: `1..65535` (range span must equal local range span: `localEnd - localStart == remoteEnd - remoteStart`)
  - **System-Reserved TCP Ports (rejected by UI):** `8080`, `30005`, `30006`, `30007`.
- **Remove Port Forward:** `POST /advancedPortForwarding.cmd`
  - **Params:** `action=remove` plus exact matching `protocol`, `localIpAddress`, `localPortStart`, `localPortEnd`, `remoteIpAddress`, `remotePortStart`, `remotePortEnd`.

### 5.2 Application Forwarding
Mirrors Service Blocking with an additional `categoryName` field:
- **List Rules:** `POST /applicationForwardingRules.cmd` with `action=readall`
  - Format: `categoryName,ruleName,isCustom,Proto:Start:End;...|...` (`""` if no factory/custom rules present).
- **Read Single Rule:** `POST /applicationForwardingRule.cmd` with `action=readall&ruleName=<name>`
- **Add Rule:** `POST /applicationForwardingRule.cmd` with `action=add&categoryName=User Created&ruleName=<n>&protocol=TCP|UDP|TCP/UDP&portStart=<s>&portEnd=<e>&isCustom=1`
- **Edit Rule:** `POST /applicationForwardingRule.cmd` with `action=edit&categoryName=<c>&oldRuleName=<n>&newRuleName=<n>&oldPortStart=<s>&newPortStart=<s>&oldPortEnd=<e>&newPortEnd=<e>&oldProtocol=<p>&newProtocol=<p>`
- **Remove Rule:** `POST /applicationForwardingRule.cmd` with `action=remove&categoryName=<c>&ruleName=<n>&protocol=<p>&portStart=<s>&portEnd=<e>&isCustom=1`
- **List Associations:** `POST /applicationForwardingAssociations.cmd` with `action=readall` -> `ipAddress,ruleName|...`
- **Add Association:** `POST /applicationForwardingAssociation.cmd` with `action=add&ipAddress=<ip>&ruleName=<name>`
- **Remove Association:** `POST /applicationForwardingAssociation.cmd` with `action=remove&ipAddress=<ip>&ruleName=<name>`

### 5.3 DMZ Hosting
- **Read Current DMZ Host:** `POST /cgi_parameter_value.cmd` with `action=get&ejGetOtherVal=dmzHost`
  - **Live Response:** `{"dmzHost": "0|"}` (disabled) or `{"dmzHost": "1|192.168.1.50"}` (enabled)
- **Set DMZ Host:** `POST /scdmz.cmd` with `action=add&address=192.168.1.50`
  - Only 1 DMZ host allowed (`#ERROR_510` if one is already set — remove first).
  - Restricted IPs rejected by UI: `192.168.0.0`, `192.168.1.0`, `192.168.1.255`, `192.168.1.1`, `255.255.255.255`, `255.255.255.0`, `255.255.0.0`, `255.0.0.0`, `0.0.0.0`.
- **Disable / Remove DMZ Host:** `POST /scdmz.cmd` with `action=remove&address=192.168.1.50`

### 5.4 UPnP & Active UPnP Port Mappings
- **Read UPnP State & Active Mappings:** `POST /cgi_parameter_value.cmd`
  - **Params:** `action=get&ejGetOtherVal=sysInfo.wanInterface,wanInterfaces.ewan0,currUpnpRule&ejGetVal=enblUpnp,enblUpnpnat`
  - **Live Response:**
  ```json
  {
    "enblUpnp": "1",
    "enblUpnpnat": "1",
    "sysInfo.wanInterface": "veip0.1|48:77:46:xx:xx:xx|Connected|34015456|37922553|1500|1460|79|",
    "wanInterfaces.ewan0": "",
    "currUpnpRule": "192.168.1.249/34721/34721/41641/41641/UDP|192.168.1.22/31550/31550/41641/41641/UDP"
  }
  ```
  - **Parsing `currUpnpRule`:** Split by `|`, each rule split by `/`: `[0]=ip`, `[1]=extPortStart`, `[2]=extPortEnd`, `[3]=intPortStart`, `[4]=intPortEnd`, `[5]=protocol`.
- **Toggle UPnP / UPnP NAT-T:** `POST /advanced_security_upnp.cgi`
  - **Params:** `enblUpnp=0|1&enblUpnpnat=0|1` *(Note: `enblUpnpnat` requires `enblUpnp=1`; Bridge mode cannot use UPnP -> `#ERROR_540`)*
- **Remove Active UPnP Mapping:** `POST /scvrtsrv.cmd`
  - **Params:** `action=remove&rmLst=<ip>|<eportstart>|<eportend>|<protocol>|<iportstart>|<iportend>`
  - *(Note parameter order differs from `currUpnpRule`! `protocol` moves between `eportend` and `iportstart`.)*

### 5.5 Firewall Settings, Stealth Mode & 52-Service Filter Table
- **Read:** `POST /cgi_parameter_value.cmd`
  - **Params:** `action=get&ejGetOtherVal=firewallVal&ejGetVal=fwLevel,fwStealthMode`
  - **Live Response:**
  ```json
  {
    "fwLevel": "Basic",
    "fwStealthMode": "0",
    "firewallVal": "all_other_ports_in:0|yahoo_in:0|...|directx_out:0"
  }
  ```
  - `fwLevel` values: `"Basic"` (Security Off), `"Low"`, `"Medium"`, `"High"`.
  - `fwStealthMode`: `"0"` (Disabled) | `"1"` (Enabled — drops unsolicited WAN traffic including ICMP ping).
  - `firewallVal`: `|`-delimited pairs of `<serviceKey>_in:<0|1>` and `<serviceKey>_out:<0|1>` (`1` = Blocked/Rejected, `0` = Allowed).
- **Write (2-Step — REQUIRES `sessionKey`!):**
  1. Fetch fresh token: `POST /cgi_parameter_value.cmd` with `action=get&ejGetOtherVal=sessionKey` -> `{"sessionKey": "<token>"}`
  2. Apply settings: `POST /advancedsetup_firewallsettings.cmd`
     - `sessionKey`: `<token>`
     - `currentPage`: `advanced_security_firewallsettings.html`
     - `fwLevel`: `"Basic"` | `"Low"` | `"Medium"` | `"High"`
     - `fwStealthMode`: `"0"` | `"1"`
     - `firewallInfo`: `|`-delimited `<name>_in:<0|1>|<name>_out:<0|1>` for all 52 services below (for `"Basic"`, all values are `0`).

**Complete 52 Firewall Services Catalog (exact case-sensitive `name` keys & preset defaults):**

| Key (`name`) | Service | Type | Ports | Low (In/Out) | Med (In/Out) | High (In/Out) |
| --- | --- | --- | --- | --- | --- | --- |
| `directx` | DirectX | Multimedia Control | 2300 thru 2400, 47624, 2300 thru 2400 UDP, 6073 UDP | 0/0 | 1/0 | 1/0 |
| `stb1` | DirectTV STB 1 | Multimedia Service | 27161 thru 27163 | 0/0 | 0/0 | 0/0 |
| `stb2` | DirectTV STB 2 | Multimedia Service | 27164 thru 27166 | 0/0 | 0/0 | 0/0 |
| `stb3` | DirectTV STB 3 | Multimedia Service | 27167 thru 27169 | 0/0 | 0/0 | 0/0 |
| `dns` | DNS | Domain Name Service | 53 TCP/UDP | 0/0 | 0/0 | 1/0 |
| `ftp` | FTP | File Transfer | 20, 21 | 0/0 | 1/0 | 1/0 |
| `ftps` | FTPS | Secure File Transfer | 990 | 0/0 | 1/0 | 1/0 |
| `gmail` | Gmail | Mail Service | Incoming 995, Outgoing 465 | 0/0 | 1/0 | 1/0 |
| `h323` | H323 | Video | 1720 | 0/0 | 1/0 | 1/0 |
| `http` | HTTP | Web Service | 80 | 0/0 | 1/0 | 1/0 |
| `https` | HTTPS | Secure Web Service | 443 | 0/0 | 1/0 | 1/0 |
| `icmp1` | ICMP Echo Request | Web Service | IPv4:Type 8, IPv6:Type 128 | 0/0 | 0/0 | 0/0 |
| `icmp2` | ICMP Echo Reply | Web Service | IPv4:Type 0, IPv6:Type 129 | 0/0 | 0/0 | 0/0 |
| `icmp3` | ICMP TTL Expire | Web Service | IPv4:Type 11, IPv6:Type 3, 0 - time to live exceeded, 1 - fragment reassembly time exceeded | 0/0 | 0/0 | 0/0 |
| `icmp4` | ICMP Trace Route | Web Service | Trace route by Windows | 0/0 | 0/0 | 0/0 |
| `imap` | IMAP | Mail Service | 143 | 0/0 | 1/0 | 1/0 |
| `imaps` | IMAPS | Mail Service | 993 | 0/0 | 1/0 | 1/0 |
| `ipp` | IPP | Remote Printing | 631 | 0/0 | 1/0 | 1/0 |
| `ipsec` | IPSEC | VPN Service | 50, 51 thru 500 UDP | 0/0 | 1/0 | 1/0 |
| `irc` | IRC | Chat Service | 113, 194, 1024 thru 1034, 6661 thru 7000 | 0/0 | 1/0 | 1/0 |
| `l2tp` | L2TP | VPN Service | 1701 UDP | 0/0 | 1/0 | 1/0 |
| `msn_gaming` | MSN Gaming | Gaming Service | 28800 thru 29100 TCP/UDP | 0/0 | 1/0 | 1/0 |
| `mysql` | MySQL | Database Management | 3306 | 0/0 | 1/0 | 1/0 |
| `nntp` | NNTP | Newsgroup | 119 | 0/0 | 1/0 | 1/0 |
| `NTP` | NTP | Network Time | 123 | 0/0 | 1/0 | 1/0 |
| `oracle` | Oracle SQL | Database Management | 66, 1525 | 0/0 | 1/0 | 1/0 |
| `pcanywhere` | PC Anywhere | Remote Management | 66, 1525, 5631 TCP/UDP, 5532 TCP/UDP | 0/0 | 1/0 | 1/0 |
| `pptp` | PPTP | VPN Service | All GRE, 1723 | 0/0 | 1/0 | 1/0 |
| `pop3` | POP3 | Mail Service | 110 | 0/0 | 1/0 | 1/0 |
| `pop3s` | POP3S | Secure Mail Service | 995 | 0/0 | 1/0 | 1/0 |
| `ps23` | PS2 / PS3 | Game Console | 4658 TCP/UDP, 4659 TCP/UDP | 0/0 | 1/0 | 1/0 |
| `rip` | RIP | Web Service | 520 UDP | 0/0 | 1/0 | 1/0 |
| `realav` | REAL A/V | Audio/Video | 7070 | 0/0 | 1/0 | 1/0 |
| `realserver` | Real Server / Quick Time | Audio/Video | 7070, 6970 thru 7170 UDP | 0/0 | 1/0 | 1/0 |
| `rtp` | RTP | Remote Transfer Protocol | TCP 1634 thru 16482 | 0/0 | 1/0 | 1/0 |
| `sftp` | SFTP | Secure File Transfer | 22, 115 | 0/0 | 1/0 | 1/0 |
| `sip` | SIP | Session Control | 5060, 5063 TCP, UDP | 0/0 | 0/0 | 1/0 |
| `sling` | SlingBox | Media Service | 5001 | 0/0 | 1/0 | 1/0 |
| `smtp` | SMTP | Mail Service | 25 | 0/0 | 1/0 | 1/0 |
| `SQL` | SQL | Database Management | 1433 | 0/0 | 1/0 | 1/0 |
| `ssh` | SSH | Secure Remote Management | 22 | 0/0 | 1/0 | 1/0 |
| `t120` | T120 | Conferencing Service | 1503 | 0/0 | 1/0 | 1/0 |
| `telnet` | Telnet | Remote Management | 23 | 0/0 | 1/0 | 1/0 |
| `vnc` | VNC | Remote Management | 5500, 5800, 5801, 5900, 5901 | 0/0 | 1/0 | 1/0 |
| `wm` | Windows Messaging | Windows Messaging | TCP 1024 thru 1030 | 1/0 | 1/0 | 1/0 |
| `ws` | Windows Service | Windows Service | 135 thru 139, 445 and 1434 | 1/0 | 1/0 | 1/0 |
| `xbox` | XBox | Game Console | 53 TCP/UDP, 88 UDP, 3074 TCP/UDP | 0/0 | 1/0 | 1/0 |
| `xbox2` | XBox 360 #2 | Game Console | 15980 T | 0/0 | 1/0 | 1/0 |
| `xbox3` | XBox 360 #3 | Game Console | 24687 TCP/UDP | 0/0 | 1/0 | 1/0 |
| `xboxk` | XBox 360 Kinect | Game Console | 1863 TCP/UDP | 0/0 | 1/0 | 1/0 |
| `yahoo` | Yahoo Messenger with Client Directory | Chat Service | 500 thru 5010, 5050, 5100, 6600 thru 6699 | 0/0 | 1/0 | 1/0 |
| `all_other_ports` | All Other Ports | All Other Ports | Reject all ports except the ports noted in the applications above | 0/0 | 1/0 | 1/0 |

### 5.6 ARP Spoof Protection
- **Read:** `POST /arp_spoof.cmd` with `action=get_cfg`
  - **Live Response:** `{"enabled": 0}`
- **Write:** `POST /arp_spoof.cmd` with `action=apply&enabled=1` (or `0`)

### 5.7 Admin Credentials, Remote GUI & Subscriber Read-Only Mode
- **Read Admin & Remote GUI State:** `POST /cgi_parameter_value.cmd`
  - **Params:** `action=get&ejGetVal=adminCredentialsRequired,adminUserName,adminRemEnbl,remGuiPort,remGuiPort_upnp,sptUserName,sptRemEnbl,readOnlyFlag&ejGetOtherVal=hsiIps,connectionInfo` *(add `adminPassword`/`sptPassword` only when strictly required for edit forms)*
  - **Live Response (sanitized):**
  ```json
  {
    "adminRemEnbl": "0",
    "remGuiPort_upnp": "",
    "remGuiPort": "8080",
    "sptRemEnbl": "0",
    "readOnlyFlag": "0",
    "adminCredentialsRequired": "1",
    "adminUserName": "admin",
    "sptUserName": "support",
    "hsiIps": "10.x.x.x|"
  }
  ```
- **Update Admin Password / Credentials Requirement:** `POST /advanced_security_admin.cgi`
  - **Params:** `adminCredentialsRequired=0|1&adminUserName=<user>&adminPassword=<pass>` (cannot match `sptUserName`; changing current session credentials forces re-login).
- **Toggle Subscriber Remote GUI (WAN):** `POST /advanced_remote_management.cmd`
  - **Params:** `remoteManagement=0|1`
- **Configure Support Remote GUI & Port:** `POST /advanced_remote_gui.cgi`
  - **Params:** `sptRemEnbl=0|1&sptUserName=<user>&sptPassword=<pass>&remGuiPort=<port>` (default `8080`; port `8443` enables HTTPS remote URL).
- **Toggle Subscriber Read-Only GUI:** `POST /readOnly.cmd`
  - **Params:** `readOnlyMode=0|1` (`1` locks subscriber `admin` account to read-only Status view).

---

## 6. Power-User / Support Extras & Logs

### 6.1 LED Stealth Control (Hidden Power-User Feature!)
- **Read:** `POST /ledSuppress.cmd` with `action=loadData`
- **Live Response (844G-1):**
```json
{ "ledSuppressMode": 0 }
```
  - When custom suppression is active or on multi-LED models, response also includes per-LED boolean/int keys alongside `ledSuppressMode` (e.g., `"Power": 1`, `"Broadband": 1`, `"Service": 1`, `"2.4G": 1`, `"5G": 1`, `"Phone1": 1`, etc. — dynamically rendered from `Object.keys(response)` excluding `ledSuppressMode`).
- **Write:** `POST /ledSuppress.cmd`
  - **Params:**
    - `action`: `apply`
    - `ledSuppressMode`: `"0"` (None Suppressed — all LEDs normal), `"1"` (All Suppressed — full LED Stealth Mode!), or `"2"` (Custom Suppression)
    - *(When `ledSuppressMode == "2"`)* include each LED key from `loadData` with value `"1"` (Enabled/Lit) or `"0"` (Disabled/Dark).
  - **Response:** Updated JSON object (same schema as `loadData`).

### 6.2 Spanning Tree Protocol (STP) Control
- **Read:** `POST /StpControl.cmd` with `action=get`
- **Live Response:**
```json
{
  "enable": 1,
  "helloTime": 2,
  "maxAge": 20,
  "forwardDelay": 4
}
```
- **Write:** `POST /StpControl.cmd`
  - **Params:** `action=set&enable=0|1&helloTime=2&maxAge=20&forwardDelay=4` (controller sends the entire `data` object back with `action=set`!).

### 6.3 ALG Setup (Application-Level Gateway)
- **Read:** `POST /getALGStatus.cmd` (empty body)
- **Live Response:**
```json
{ "SIP": 1 }
```
- **Write:** `POST /setALGStatus.cmd`
  - **Params:** `SIP=0` (Disabled — often recommended for VoIP/SIP behind NAT) | `SIP=1` (Enabled).
  - *(Note: On 844G-1 firmware `12.2.12.0.184`, only `SIP` ALG is exposed in `getALGStatus.cmd` / `setALGStatus.cmd`.)*

### 6.4 IGMP / Multicast Setup, Live Stats & Event Log
1. **Read IGMP Config:** `POST /multicastget.cmd` (empty body)
   - **Live Response:**
   ```json
   {
     "igmpVer": 3,
     "igmpQI": 240,
     "igmpQRI": 100,
     "igmpLMQI": 10,
     "igmpRV": 1,
     "igmpMaxGroups": 128,
     "igmpMaxSources": 10,
     "igmpMaxMembers": 25,
     "igmpFastLeaveEnable": 0,
     "igmpLan2LanMulticastEnable": 0,
     "igmpJoinImmediateEnable": 0,
     "enblIgmpSnp": 1,
     "enblIgmpMode": 1
   }
   ```
   - `igmpVer`: `1` (IGMPv1) | `2` (IGMPv2) | `3` (IGMPv3); `igmpQI`: seconds; `igmpQRI` / `igmpLMQI`: 1/10 sec; `enblIgmpMode`: `0` = Standard, `1` = Blocking.
2. **Write IGMP Config:** `POST /multicastset.cmd`
   - **Params:** All fields from `multicastget.cmd` **EXCEPT delete `igmpJoinImmediateEnable`**, and **add `mldVer=2`**! (If `igmpVer == "1"`, force `igmpFastLeaveEnable = 0`.)
3. **Read Multicast Counters & Active Groups:** `POST /getmcstats.cmd` (empty body)
   - **Live Response (abbreviated):**
   ```json
   {
     "lan": {
       "ethernet": [
         { "PortName": "GE1", "V1RepIn": 0, "V2RepIn": 0, "V3RepIn": 0, "V2LeaveIn": 0 },
         { "PortName": "GE4", "V1RepIn": 0, "V2RepIn": 0, "V3RepIn": 186, "V2LeaveIn": 0 }
       ],
       "wifi": [
         { "SSID": "HomeWiFi-2.4G", "V1RepIn": 0, "V2RepIn": 0, "V3RepIn": 218, "V2LeaveIn": 0 },
         { "SSID": "HomeWiFi-5G", "V1RepIn": 0, "V2RepIn": 0, "V3RepIn": 0, "V2LeaveIn": 0 }
       ],
       "EthEntries": [],
       "WifiEntries": [],
       "GnQueryV1": 0, "GnQueryV2": 0, "GpQueryV2": 0, "GnQueryV3": 55, "GpQueryV3": 10
     },
     "wan": {
       "GnQueryInV1": 0, "GnQueryInV2": 0, "GpQueryInV2": 0, "GnQueryInV3": 0, "GpQueryInV3": 0,
       "V3ReportOut": 0, "V2ReportOut": 0, "V1ReportOut": 0, "V2LeaveOut": 0
     }
   }
   ```
   - Active `EthEntries` objects: `{ LanPort, GroupAddr, RepAddr, Timeout }`; `WifiEntries` objects: `{ SSID, GroupAddr, RepAddr, Timeout }`.
4. **Clear Multicast Counters:** `POST /clearmcstats.cmd` (empty body)
5. **Read IGMP Event Log:** `POST /getIgmpLog.cmd` (empty body)
   - **Live Response:** JSON array (up to 300 entries):
   ```json
   [
     {
       "time": "02:56:11",
       "dev": "192.168.1.244",
       "event": "Report",
       "grpIp": "224.0.0.251",
       "mode": "-",
       "numSrc": "0",
       "srcIp": "-",
       "ver": "v2",
       "tx": "Rx"
     }
   ]
   ```
6. **Clear IGMP Event Log:** `POST /clearIgmpLog.cmd` (empty body)
7. **Export IGMP Event Log:** `GET /backupIgmpLog.conf` (`Content-Type: config/conf`, plain-text formatted table)

### 6.5 Timezone & Router System Clock
- **Read Timezone:** `POST /timezone.cmd` with `action=get`
  - **Live Response:**
  ```json
  { "timezone": "Baghdad", "daylightSaving": "1", "writable": false }
  ```
  > Note: When `"writable": false` (ISP/OMCI-managed timezone), UI shows read-only label and hides the selector.
- **Set Timezone (when `writable == true`):** `POST /timezone.cmd`
  - **Params:** `action=set&timezone=<zoneName>&timezone_offset=<seconds>&daylightSaving=0|1`
  - Example values from `quickTimeZoneController` (100 total Windows-style zones):
    - `"Pacific Time (US, Canada)"` (`-28800`), `"Mountain Time (US, Canada)"` (`-25200`), `"Central Time (US, Canada)"` (`-21600`), `"Eastern Time (US, Canada)"` (`-18000`), `"Coordinated Universal Time"` (`0`), `"Dublin, Edinburgh, Lisbon, London"` (`0`), `"Amsterdam, Berlin, Bern, Rome, Stockholm, Vienna"` (`3600`), `"Baghdad"` (`10800`), `"Dubai"`/`"Abu Dhabi, Muscat"` (`14400`), `"Tokyo"`/`"Osaka, Sapporo, Tokyo"` (`32400`).
- **Read Current Router Date/Time:** `POST /dateTime.cmd` (empty body) -> plain text `"Tue Dec  8 02:57:33 2026"`

### 6.6 Network Diagnostics: Ping & Traceroute
#### Ping Test (`ping_test.cmd`)
- **Start Ping:** `POST /ping_test.cmd`
  - **Params (CRITICAL — verified in `utilitiesPingTestController`):**
    - `action`: `start_ping`
    - `version`: `"ipv4"` | `"ipv6"`
    - `ip_addr`: target hostname or IP *(NOT `host`!)*
    - `packet_size`: `"32"` (bytes, e.g., `32`..`1472`)
    - `source_ip`: `""` (default WAN) or specific source IP
  - **Response:** `""` on start, or `#ERROR_049` if ping already running.
- **Poll Ping Status (every 1s):** `POST /ping_test.cmd`
  - **Params:** `action=status&version=ipv6` *(note: router UI always passes `version=ipv6` when polling status, even for IPv4 pings!)*
  - **Live Response (JSON):**
  ```json
  {
    "result": [],
    "statistic": {
      "sent": 0,
      "receive": 0,
      "loss": "0%",
      "min": 0,
      "max": 0,
      "avg": 0
    },
    "status": 0,
    "ip_addr": "",
    "packet_size": "",
    "source_ip": ""
  }
  ```
  - `status`: `0` = Idle, `1` = Running (keep polling every 1s), `2` = Complete (check optional `msg` for error text; otherwise read `result` array & `statistic`).

#### Traceroute (`traceroute.cmd`)
- **Start Traceroute:** `POST /traceroute.cmd`
  - **Params:** `action=trace&ip_addr=<host>&mode=icmp|udp&reverse_dns=enabled|disabled&version=ipv4|ipv6`
  - **Response:** `""` on start, or `#ERROR_050` if already running.
- **Poll Traceroute Status (every 1s):** `POST /traceroute.cmd`
  - **Params:** `action=status&version=ipv6`
  - **Live Response (JSON):**
  ```json
  {
    "trace": [],
    "status": 0,
    "ip_addr": "",
    "mode": "",
    "reverse_dns": "",
    "version": ""
  }
  ```
  - `status`: `0` = Idle / Done, `1` = Tracing (poll every 1s). Optional `msg1` + `msg2` for error messages.
- **Cancel Traceroute:** `POST /traceroute.cmd` with `action=cancel&version=ipv6`

### 6.7 System Log, Firewall Log, Web Activity Log & Device Diagnostic Bundle

#### System Log
- **Read:** `POST /cgi_parameter_value.cmd` with `action=get&ejGetOtherVal=getSysLogs&ejGetVal=logFlag`
  - **Live Response:**
  ```json
  {
    "logFlag": "1",
    "getSysLogs": "03/10/26 01:48:15 PM SYSTEM EVENT SYSTEM REBOOT$01/04/26 01:21:18 AM SYSTEM EVENT SYSTEM REBOOT$"
  }
  ```
  - **Parsing:** Split `getSysLogs` on `$` (ignore empty trailing token). Each entry splits on `" "`: `date = s[0]`, `time = s[1] + " " + s[2]`, `system = s[3] + " " + s[4]`, `action = s[5..].joined(" ")`.
  - `logFlag`: `"0"` = Clear on Reboot, `"1"` = Save on Reboot.
- **Configure Reboot Behavior:** `POST /utilities_systemlog.cgi` with `logFlag=0|1`
- **Export System Log File:** `GET /syslog.conf` (`Content-Type: config/conf`, plain-text log)

#### Firewall Log
- **Read:** `POST /firewallLog.cmd` (empty body)
  - **Live Response (newline-separated, pipe-delimited `timestamp|details`):**
    `12/08/26 01:21:55 AM|SMAC = d4:6d:50:xx:xx:xx DMAC = 48:77:46:xx:xx:xx SRC = 185.x.x.x  DST = 10.x.x.x  PROTO = TCP  SPORT = 55492  DPORT = 52582\n`
- **Clear Firewall Log:** `POST /clearFirewallLog.cmd` (empty body)

#### Web Activity Log
- **Read:** `POST /cgi_parameter_value.cmd` with `action=get&ejGetOtherVal=getWebActivityLog,enblWebActivityLog`
  - **Live Response:** `{"getWebActivityLog": "", "enblWebActivityLog": "FALSE"}`
  - **Parsing:** When enabled (`"TRUE"`), split `getWebActivityLog` by `;`, then each row by `|`: `[0]=Date`, `[1]=Time`, `[2]=IP Address`, `[3]=Website`.
- **Toggle Web Activity Logging:** `POST /webactivitylog.cmd` with `enable=TRUE` or `enable=FALSE`

#### Device Diagnostic Logs Archive (Support)
1. **Trigger Log Bundle Packaging:** `POST /devicelogs.cmd` (empty body)
2. **Download Archive:** `GET /var/log/logproxy.tar.gz`

### 6.8 Config Backup Export & Restore
- **Export Backup Config (SAFE READ-ONLY):**
  - `GET /backupsettings.conf` (optional query `?version=a.b.c.d`, each group 1–2 digits)
  - **Live Verification:** HTTP `200 OK`, `Content-Type: config/conf`, `~120 KB`, begins with `<!--CalixVersion...` XML header + encrypted/compressed payload. Suitable directly as `Data` for iOS `ShareLink`!
- **Restore Config *(DESTRUCTIVE — REBOOTS ROUTER)*:**
  1. Fetch `sessionKey` via `POST /cgi_parameter_value.cmd` (`action=get&ejGetOtherVal=sessionKey`)
  2. `POST /html/utilities/utilities_configurationsave.cgi?sessionKey=<key>` (`multipart/form-data`, field `file_restore_field`, `.conf` file)
  3. Poll `POST /html/utilities/saupdate2.cmd` with `action=getLastError` after 3s (non-empty = `#ERROR_001..017`; empty = rebooting in progress).
- **Support Golden / SIP Config Provision:**
  - Version read: `POST /cgi_parameter_value.cmd` with `action=get&ejGetOtherVal=sessionKey,vendorCfgFileVer` (`"0.0.0.0|0.0.0.0"` = `goldenVer|sipVer`)
  - Export golden config (only if WAN never connected): `GET /html/support/goldencfg.conf?version=<a.b.c.d>`
  - Upload golden/SIP config: `POST /html/support/support_cfg_provision.cgi?sessionKey=<key>` (`file_restore_field`), check `/html/support/saupdate2.cmd` (`action=getLastError`).

### 6.9 TR-069 Status & Configuration (Read-Only Recommended)
- **Read:** `POST /tr069.cmd` with `action=readall&acsMgr=main` (or `acsMgr=supplemental`)
- **Live Response (23-field CSV, sensitive fields redacted):**
  `1,http://10.x.x.x:30005/,487746-ONT-CXNK00XXXXXX,<REDACTED>,2026-12-08T02:53:42+03:00,0,http://10.x.x.x:7547,000631-ONT-CXNK00XXXXXX,<REDACTED>,1,1643,veip0.1,0,,3478,,,40,40,0,,https://gcs.calix.com:8443,IPv4`
- **Exact CSV Index Map (`0..22`, verified in `tr069.html` + `tr069Controller`):**

| Index | Field | Index | Field |
| --- | --- | --- | --- |
| `0` | Bootstrapped (`0`/`"true"` -> No, `1` -> Yes) | `12` | STUN Admin Status (`0`=FALSE, `1`=TRUE) |
| `1` | Connection Request URL | `13` | STUN Server Address |
| `2` | Connection Request Username | `14` | STUN Server Port |
| `3` | Connection Request Password *(redact!)* | `15` | STUN Username |
| `4` | Last Periodic Inform (ISO-8601) | `16` | STUN Password *(redact!)* |
| `5` | Authentication Failures | `17` | STUN Min Keep-Alive Period (s) |
| `6` | ACS URL | `18` | STUN Max Keep-Alive Period (s) |
| `7` | ACS Username | `19` | NAT Detected (`0`=FALSE, `1`=TRUE) |
| `8` | ACS Password *(redact!)* | `20` | UDP Connection Request Address |
| `9` | Periodic Inform Enabled (`0`\|`1`) | `21` | Other (Supplemental/Main) ACS URL |
| `10` | Periodic Inform Interval (s, `1..86400`) | `22` | IP Version (`"IPv4"` \| `"IPv6"`) |
| `11` | Bound WAN Interface Name (e.g. `veip0.1`) | | |

- **Supported TR-069 WAN Interfaces:** `POST /cgi_parameter_value.cmd` with `action=get&ejGetOtherVal=tr069SupportIfNames` -> `{"tr069SupportIfNames": "|ipoe_veip0-3059,veip0.1,1,0"}` (pipe-delimited `label,value,ipv4_enabled,ipv6_enabled`).
- **Write *(CAUTION: ISP Management)*:** `POST /tr069.cmd` with `action=save`, `acsMgr`, `tr69cIpVersion`, `acsUrl`, `boundIfName`, `username`, `password`, `periodicInformEnabled`, `periodicInformInterval`.

### 6.10 Community Wi-Fi (JSON Request Body!)
> **CRITICAL:** Unlike all other endpoints, `community_wifi.cmd` uses **`Content-Type: application/json;`** (`connection.send_json()`)!

- **Read Config:** `POST /community_wifi.cmd` (`application/json`): `{"action": "get_cfg"}`
  - **Live Response:**
  ```json
  {
    "enabled": 0,
    "primary_tunnel_destination_ip": "",
    "circuit_id_type": "$AP_MAC_ADDRESS;$AP_SSID_NAME;$AP_SSID_TYPE",
    "remote_id_type": "$STA_MAC_ADDRESS;$UNIQUE_STRING",
    "unique_string": "",
    "available_ssids": []
  }
  ```
- **Read Tunnel Status:** `POST /community_wifi.cmd` (`application/json`): `{"action": "get_status"}`
  - **Live Response:**
  ```json
  {
    "primary_tunnel_state": "Disabled",
    "primary_tunnel_uptime": "0 Days, 0H:0M:0S",
    "rx_packets": 0,
    "tx_packets": 0,
    "num_of_users": 0
  }
  ```
- **Write Config:** `POST /community_wifi.cmd` (`application/json`):
  `{"action": "apply", "enabled": "0|1", "primary_tunnel_destination_ip": "...", "circuit_id_type": "...", "remote_id_type": "...", "unique_string": "...", "selected_ssid": [...]}`

### 6.11 Smart Activate (ISP Provisioning)
- **Read:** `POST /smartactive.cmd` with `action=init`
  - **Live Response (redacted):** JSON with `spid_enabled`, `spid`, `regId`, `connType` (`IPoE`|`PPPoE`|`STATIC`), `tag` (`un-tagged`|`tagged`), `vlanId`, `priority`, `acsurl`, `acsurl_dhcpcfg`, `acsUser`, `acsPass` (`<REDACTED>`), `acsIpVer`, `spl_acsurl`, `spl_acsurl_dhcpcfg`, `spl_acsUser`, `spl_acsPass` (`<REDACTED>`), `spl_acsIpVer`, `ipAddr`, `subnetMask`, `gwAddr`, `dns`.
- **Update Registration ID:** `POST /smartactive.cmd` with `action=update&regId=<alphanumeric>`
- **Apply Provisioning:** `POST /smartactive.cmd` with `action=apply` + full config fields.

### 6.12 Hidden Support Extras (LLDP, PoE, VoIP Diagnostics)
- **LLDP Config & Neighbors:**
  - `POST /lldp.cmd` (`action=getconfig`) -> `{"lldp_status": "disabled", "ownership": "OMCI"}`
  - `POST /lldp.cmd` (`action=getstatus`) -> `{"agent_status": [], "neighbor_status": []}`
  - Write ownership: `action=setconfig&ownership=NOT-OMCI|OMCI`; per-interface: `action=setinterface&ifname=...&agenttype=...&chassisType=...&portIdType=...&TTL=...&adminStatus=...&medEnabled=...`
- **Power over Ethernet (PoE — hardware dependent, `poe support: 0` on 844G-1):**
  - `POST /adv_setup_poe.cmd` (`action=load`) -> `{"pow_hig": "Disabled", "mgm_owner": 0, "max_power": 0, "if_table": [], "aggregate_power": 0, "available_power": 0}`
  - Quick PoE: `POST /quick_setup_poe.cmd` (`action=load` / `action=apply`)
- **VoIP Gateway & Diagnostics (2× POTS ports on 844G-1):**
  - Profiles: `POST /voip_gateway_settings.cmd` (`action=loadProfileTable&reqId=1`, `action=loadProfileDetail&pid=1&reqId=2`, `action=loadSipCfgVer`, `action=apply`, `action=restoreSipCfg`)
  - Line Features: `POST /line_features.cmd` (`action=getLineFeature&line=1`, `action=getProfileSettings&line=1&pid=1`, `action=apply`)
  - Diagnostics: `POST /voip_diagnostic.cmd` (`action=getLineList`, `action=statistic&line=1`, `action=restartVoIP&line=1`, `action=clearParameter&line=1`)
  - Management Protocol Switch *(REBOOTS & irreversible without reset!)*: `POST /mgmtprotocol.cmd` (`action=set`)

### 6.13 Destructive & System-Reboot Endpoints (DOCUMENT ONLY — EXPLICIT USER CONFIRMATION REQUIRED!)

> **SAFETY WARNING:** Never invoke these automatically, during health checks, or inside optimization flows. Always require explicit user confirmation.

| Operation | Method & Path | Parameters | Effect |
| --- | --- | --- | --- |
| **Reboot Gateway** | `POST /rebootinfo.cgi` | *(empty)* | Reboots router (~80s offline; poll `POST /index.html` to detect recovery) |
| **Factory Restore Defaults** | `POST /restoreinfo.cgi` | `noThankyou=1` | Wipes all user configuration and reboots (~80s) |
| **Support Build-Level Reset** | `POST /sabuildlevelreset.cmd` | *(empty)* | Full factory + service provisioning wipe and reboot (~45s+) |
| **Firmware Image Upload** | `POST /html/utilities/saupdate.cmd` or `/html/support/saupdate.cmd` | Multipart `file_restore_field` | Flashes firmware image & reboots (poll `saupdate2.cmd?action=getLastError`) |

---

## 7. Full `#ERROR_xxx` Code Map (All 176 Codes)

Extracted verbatim from `core.js` (`errorcode` factory). Whenever any endpoint returns a string matching `#ERROR_\d{3}`, decode it using this dictionary (note: `#ERROR_122` is ignored silently by the default UI handler because `wanlinkstatuscheck.cmd` uses it as an expected status sentinel).

| Code | Message |
| --- | --- |
| `#ERROR_001` | Check SIP configuration file type, please! |
| `#ERROR_002` | Is it a real SIP configuration file or something change? Check it, please! |
| `#ERROR_003` | The configuration file is not Calix format! |
| `#ERROR_004` | The configuration file is broken or modified! |
| `#ERROR_005` | The configuration file can't be used in this product. Check it, please! |
| `#ERROR_006` | The configuration file can't be used in this model. Check it, please! |
| `#ERROR_007` | Check configuration file type, please! |
| `#ERROR_008` | Invalid configuration file! Can't find the real XML configuration file offset! |
| `#ERROR_009` | CRC of configuration file is incorrect! |
| `#ERROR_010` | The backup configuration file version is not based on the current service provision version! |
| `#ERROR_011` | Fail to decrypt the configuration file! |
| `#ERROR_012` | No configuration file selected! |
| `#ERROR_013` | Invalid firmware image! |
| `#ERROR_014` | Invalid Golden configuration file! |
| `#ERROR_015` | Invalid backup configuration file! |
| `#ERROR_016` | Invalid SIP configuration file! |
| `#ERROR_017` | Unknown configuration file! Choose valid one, please! |
| `#ERROR_018` | Internal Error. |
| `#ERROR_019` | This page is not supported. |
| `#ERROR_020` | Invalid destination IP address! |
| `#ERROR_021` | Invalid destination subnet mask! |
| `#ERROR_022` | Invalid gateway IP address! |
| `#ERROR_023` | Fail to add the static route! |
| `#ERROR_024` | Invalid destination IPv6 address! |
| `#ERROR_025` | Invalid gateway IPv6 address! |
| `#ERROR_026` | Fail to remove the static Routes! |
| `#ERROR_027` | Fail to set TimeZone! |
| `#ERROR_028` | Alert: Reach the maximum of this service! |
| `#ERROR_029` | No routed WAN service at all! |
| `#ERROR_030` | Alert: Reach the maximum of WAN service! |
| `#ERROR_031` | Only one L2 bridged WAN interface is allowed! |
| `#ERROR_032` | Only one routed PPPoE WAN service is allowed! |
| `#ERROR_033` | Only one untagged WAN service is allowed! |
| `#ERROR_034` | This VLAN ID has been used! |
| `#ERROR_035` | Only one IGMP WAN service is allowed! |
| `#ERROR_036` | Can't set the same service name for different WAN Connections. |
| `#ERROR_037` | Only one IPv6 WAN is supported. Please remove other IPv6 WAN service first. |
| `#ERROR_038` | Only one IP tunnel can be created. Please remove other DS-Lite or 6RD WAN service first. |
| `#ERROR_039` | Fail to add WAN service! |
| `#ERROR_040` | Fail to add WAN Tunnel! |
| `#ERROR_041` | This WAN connection is associated with voice profile. Detach it from voice profile first, please. |
| `#ERROR_042` | Fail to modify WAN service. |
| `#ERROR_043` | The last WAN service cannot be removed! |
| `#ERROR_044` | Fail to get number of WAN connection! |
| `#ERROR_045` | Fail to delete WAN connection! |
| `#ERROR_046` | Fail to apply IPv6 LAN settings! |
| `#ERROR_047` | Invalid min/max interface ID. It should be the lower 64-bits of an IPv6 address. |
| `#ERROR_048` | IPv6 cannot be disabled on Primary Bridge! |
| `#ERROR_049` | Deny! Pinging in Progress. |
| `#ERROR_050` | Deny! Traceroute in Progress. |
| `#ERROR_051` | Cannot find PPP connection! |
| `#ERROR_052` | Unsupported operation! |
| `#ERROR_053` | QoS Classification configuration error! |
| `#ERROR_054` | Classification already exists. |
| `#ERROR_055` | Fail to enable QoS class! |
| `#ERROR_056` | Queue Management Configuration Error! |
| `#ERROR_057` | Fail to add static IP |
| `#ERROR_058` | Fail to remove static IP! |
| `#ERROR_059` | Fail to URL filter! |
| `#ERROR_060` | Invalid IP address! |
| `#ERROR_061` | There's already the same DNS host mapping. |
| `#ERROR_062` | Reach the maximum of DNS host mapping! |
| `#ERROR_063` | Fail to add the DNS host mapping! |
| `#ERROR_064` | Fail to remove the DNS host mapping! |
| `#ERROR_065` | Invalid Instance index. |
| `#ERROR_066` | Alert: Reached the maximum of supported MAC addresses! |
| `#ERROR_067` | Internal error. The buff is empty! |
| `#ERROR_068` | Duplicated MAC address! |
| `#ERROR_069` | Both radios are off. Enable them first, please! |
| `#ERROR_070` | Cannot find WLAN configuration instance. |
| `#ERROR_071` | WPS connection failed. |
| `#ERROR_072` | Fail to start WPS operation! |
| `#ERROR_073` | Fail to set Wi-Fi configuration! |
| `#ERROR_074` | You do not have permission to access this information! |
| `#ERROR_075` | Unsupported Wi-Fi frequency! |
| `#ERROR_076` | Internal error: JSON root is null. |
| `#ERROR_077` | Invalid user account! |
| `#ERROR_078` | Unknown command! |
| `#ERROR_079` | This model does not support auto-framing. |
| `#ERROR_080` | Wireless Radio is disabled now. |
| `#ERROR_081` | Video SSID is disabled. |
| `#ERROR_082` | Primary SSID is disabled. |
| `#ERROR_083` | Either DS-Lite or 6RD could be configured. |
| `#ERROR_084` | NAT should be disabled when DS-Lite is enabled. |
| `#ERROR_085` | 6RD WAN interface requires static IPv6 DNS Server Mode. |
| `#ERROR_086` | 6RD IPv4 net mask length must be >= 0 and <= 32. |
| `#ERROR_087` | The value of (6RD prefix length - IPv4 Mask Length) must be <= 32. |
| `#ERROR_088` | Invalid 6RD prefix! |
| `#ERROR_089` | 6RD prefix valid lifetime needs to be >= preferred lifetime. |
| `#ERROR_090` | No Layer 2 RG bridging with IPv6 WAN interface. |
| `#ERROR_091` | 6RD cannot be enabled in Dual Stack mode. |
| `#ERROR_092` | Prefix Delegation (IAPD) needs to be enabled or Global Routing Prefix (GRP) needs to be specified. |
| `#ERROR_093` | Only one kind of Prefix Delegation can be enabled at a time. |
| `#ERROR_094` | Static IPv6 WAN interface requires GUA, GRP and Static Name Server. |
| `#ERROR_095` | GRP valid lifetime needs to be >= preferred lifetime. |
| `#ERROR_096` | Different account cannot use the same username, please try a different username. |
| `#ERROR_097` | Fail to config DNS! |
| `#ERROR_098` | The selected web page is not implemented yet. |
| `#ERROR_099` | Please remove the bridged WAN interface first! |
| `#ERROR_100` | This interface is already used by other bridge. Disable the subnet setting, or remove it from the bridge. |
| `#ERROR_101` | There is already a subnet with the same settings! |
| `#ERROR_102` | Invalid start IP. |
| `#ERROR_103` | Invalid end IP. |
| `#ERROR_104` | Invalid subnet. |
| `#ERROR_105` | The gateway doesn't match the subnet or the DHCP IP pool. |
| `#ERROR_106` | Invalid IP pool range. |
| `#ERROR_107` | The gateway IP is not a valid private IP. |
| `#ERROR_108` | The subnet mask is not a valid for private IP. |
| `#ERROR_109` | Unknown error: no description for it! |
| `#ERROR_110` | Existing scheduling access rule! |
| `#ERROR_111` | Fail to add a rule! |
| `#ERROR_112` | Fail to remove the rule! |
| `#ERROR_113` | Get lock failed! |
| `#ERROR_114` | Invalid DNS suffix! |
| `#ERROR_115` | Existing DNS suffix! |
| `#ERROR_116` | Reach the maximum of DNS suffix! |
| `#ERROR_117` | Fail to add the DNS suffix! |
| `#ERROR_118` | Fail to remove DNS suffix! |
| `#ERROR_119` | Configure failed due to management ownership of PoE! |
| `#ERROR_120` | Fail to configure PoE! |
| `#ERROR_121` | Golden configuration file cannot be created when WAN link has connected once. Please pull out fiber or cable cord, and perform a build-level reset. Configure the WAN services and other required services after reboot. And generate the golden configuration file later. |
| `#ERROR_122` | Wan interface status is down. |
| `#ERROR_123` | An existing Layer 2 Service already has the IPTV SSID attached to it! |
| `#ERROR_124` | An existing Layer 2 Service already has the 2.4GHz Guest SSID attached to it! |
| `#ERROR_125` | An existing Layer 2 Service already has the 5GHz Guest SSID attached to it! |
| `#ERROR_126` | Only one APAS instance may use MAC Matching. Disable MAC Matching from the other APAS WAN first! |
| `#ERROR_127` | The main ACS URL is the same as the supplemental ACS URL. Make sure they have different host names. |
| `#ERROR_128` | Unsupported Parameter value. |
| `#ERROR_129` | Backhaul SSID is disabled. |
| `#ERROR_130` | This route entry conflicts with an existing one. |
| `#ERROR_131` | Either Gateway or Output WAN could be configured for a route! |
| `#ERROR_132` | Invalid Output WAN! |
| `#ERROR_133` | Either Gateway or Output Wan should be specified! |
| `#ERROR_134` | LLDP Request is denied. please change the LLDP management owner to 'NOT-OMCI' first. |
| `#ERROR_135` | Interface ID 1 and 2 are reserved for ONT use. |
| `#ERROR_136` | Existing subnet. |
| `#ERROR_137` | Backhaul SSID not supported. |
| `#ERROR_138` | Devices are blocked by mobile application, Please configure parental control via mobile application. |
| `#ERROR_500` | No Service Rule is selected. |
| `#ERROR_501` | Port End value must be greater than Port Start value. |
| `#ERROR_502` | Existing rule. |
| `#ERROR_503` | The DHCP Server is disabled. Please enable it first in DHCP setting page. |
| `#ERROR_504` | The Remote GUI Port conflicts with an existing port forwarding rule. |
| `#ERROR_505` | This route conflicts with an existing one. |
| `#ERROR_506` | Existing route. |
| `#ERROR_507` | Reserved username. Try another one, please. |
| `#ERROR_508` | Re-login is required after form applied. |
| `#ERROR_509` | No Application Rule is selected. |
| `#ERROR_510` | Only one device is allowed for DMZ. Remove the existing device to add another one, please. |
| `#ERROR_511` | Restore-Default will only reset all the SIP parameters in the SIP Config file to default. Are you sure to proceed? |
| `#ERROR_512` | Invalid Primary Proxy Server IP Address, or an invalid Fully-Qualified Domain Name(FQDN). |
| `#ERROR_513` | Secondary Proxy Server is not a valid IP Address, or an invalid Fully-Qualified Domain Name(FQDN). |
| `#ERROR_514` | Primary Proxy Server is a FQDN domain name. Please empty the Secondary Proxy Server. |
| `#ERROR_515` | Primary Proxy Server is an IP Address. Please make sure the Secondary Proxy Server is an IP Address as well. |
| `#ERROR_516` | Invalid server IP address. |
| `#ERROR_517` | Invalid Primary Controller IP Address, or an invalid Fully-Qualified Domain Name(FQDN). |
| `#ERROR_518` | Secondary Controller is not a valid IP Address, nor a valid Fully-Qualified Domain Name(FQDN). |
| `#ERROR_519` | Changing management protocol to TR69 will trigger a reboot. Are you sure to proceed? |
| `#ERROR_520` | You are not allowed to change Management Protocol from TR69 to OMCI. Please do a restore default to change Management Protocol to OMCI. |
| `#ERROR_521` | The ACS URL is the same with the other ACS URL. |
| `#ERROR_522` | The Version can only be a combination of numeric and dots on a.b.c.d format. Four groups of numbers, split by ".", each group can contain at most 2 numbers. (EXAMPLE : 8.0.10.20) |
| `#ERROR_533` | Are you sure to reboot your gateway device? Click ok to Reboot. |
| `#ERROR_534` | Restoring the gateway to default settings will remove all custom user configurations.  Click OK to restore factory default settings. |
| `#ERROR_535` | Trace route canceled. |
| `#ERROR_536` | Please note that only upgrade your gateway with software file provided officially by your service provider. |
| `#ERROR_537` | The Local Port Start value should be less than or equal to the Local Port End value. |
| `#ERROR_538` | The Remote Port Start value should be less than or equal to the Remote Port End value. |
| `#ERROR_539` | Existing entry in the table. |
| `#ERROR_540` | Bridge mode cannot use UPnP! |
| `#ERROR_541` | It is not allowed to disable WAP with IGMP, please set back to WAP mode first. |
| `#ERROR_542` | Connection failed. Please retry. |
| `#ERROR_543` | Wireless device attached. |
| `#ERROR_544` | Please select a file. |
| `#ERROR_545` | The Local Port Start value should be less than or equal to the Local Port End value. |
| `#ERROR_546` | The Remote port range and the local port range are not consistent. |
| `#ERROR_547` | The Remote Port Start value should be less than or equal to the Remote Port End value. |

---

## 8. Critical Implementation Notes & Gotchas for Swift Client (`@backend-eng`)

Live probing + `core.js` audit uncovered **8 critical quirks** compared to naive assumptions or the existing `CalixRouterClient.swift`:

1. **`ping_test.cmd` Parameter Names Were Wrong in Existing Client:**
   - Must send `action=start_ping`, `version=ipv4` (or `ipv6`), `ip_addr=<host>` (**NOT** `host`), `packet_size=32`, `source_ip=""`.
   - Status polling sends `action=status&version=ipv6` and returns **JSON** (`status: 0|1|2`, `result: [String]`, `statistic: { sent, receive, loss, min, max, avg }`), not plain text!
2. **`get_radio_associated_devices` Requires `frequency` Per Band:**
   - Calling `wlinfo.cmd?action=get_radio_associated_devices` without `frequency` silently returns ONLY 2.4 GHz clients and drops all 5 GHz clients!
   - Always call BOTH `frequency=2dot4g` AND `frequency=5g` and combine `table` arrays. Also decode the newly discovered live telemetry fields: `type`, `status`, `datarate` (Kbps ÷ 1000 = Mbps), `stachanutilization` (÷ 10 = %), `bss_transition` (0/1).
3. **`wmm.wl` Parameter Key:**
   - Router UI sends `instanceIndex=1` (NOT `wlInstanceIndex=0|1`), alongside `wlWme` and `wlWmeApsd`.
4. **`wireless_security.wl` Open Security Value Mismatch:**
   - Read (`get_security`) returns `authMode: "off"`, whereas Write (`wireless_security.wl`) expects `wlAuthMode=disabled&wlAuthType=open`!
5. **`advancedsetup_firewallsettings.cmd` Requires Fresh `sessionKey`:**
   - Fetch `POST /cgi_parameter_value.cmd` (`action=get&ejGetOtherVal=sessionKey`) immediately before posting `sessionKey`, `currentPage=advanced_security_firewallsettings.html`, `fwLevel`, `fwStealthMode`, and all 52 services in `firewallInfo`.
6. **`community_wifi.cmd` Uses JSON POST, Not Form-Encoded:**
   - Must send `Content-Type: application/json;` with JSON body `{"action":"get_cfg"}` / `{"action":"get_status"}` / `{"action":"apply",...}`.
7. **Config Backup Export is `GET /backupsettings.conf` (Not `utilities_configurationsave.cgi`):**
   - `GET /backupsettings.conf` returns ~120 KB `Data` directly (`Content-Type: config/conf`), ideal for iOS `ShareLink`. `utilities_configurationsave.cgi` is the destructive multipart **restore** upload endpoint.
8. **Type-Flexible JSON Fields & Whitespace Sentinels:**
   - `internet_status.cmd` mixes `String` and `Int` in `value` (`"MTU Size": 1500` vs `"WAN Protocol": "IP_Routed"`).
   - `wlinfo.cmd get_ssid_setup` uses a single space `" "` instead of `""` for unset subnet/blacklist strings.
   - `dhcp_reservation.cmd` spells `"dhcpEnbled"` without the `a`.
   - `staticroutecfg.cmd`, `qoscls.cmd`, `portForwardingAssociations.cmd`, `websiteBlockingAssociation.cmd` return empty string `""` (0 bytes) when empty, NOT `[]`.
   - `wireless_multiplessid.wl` `clientsIsolation` (`wlAPIsolation`) is inverted from its name: `1` = stations CAN communicate (isolation OFF), `0` = client isolation ON.
