# CalixControl (iOS)

Native SwiftUI iPhone app for managing your **Calix 844G-1 Residential Gateway** directly over Wi-Fi (no Mac server required).

## Features
- **Overview**: WAN/IPv4 link health, active SSIDs, channel/mode/security badges, and gateway info (model, firmware, 1000 Mbps link rates, WAN IP, ISP DNS).
- **Wi-Fi Manager (2.4 GHz & 5 GHz)**:
  - Radio setup: enable/disable, wireless mode (`gn`, `n`, `bgn`, `ac`), channel width (`20`/`40`/`80 MHz`), channel selection, TX power (`10%–100%`), MU-MIMO, DFS, Airtime Fairness, Frame Burst, and Multicast Forwarding.
  - Security: switch between WPA2-PSK (AES), WPA/WPA2 Mixed, or Open, and view/update Wi-Fi passwords.
  - WMM & WMM-APSD toggles.
- **Devices**: Searchable list of online/offline Ethernet and Wi-Fi clients with IP, MAC, SSID, RSSI (dBm), and TX/RX data rates, plus Static DHCP Leases.
- **Network**: LAN DHCP pool, lease time, one-tap DNS presets (**Cloudflare `1.1.1.1`**, **Google `8.8.8.8`**, **Quad9 `9.9.9.9`**) or ISP default, plus IPv6 & QoS status.
- **Tools**: Router-side ping diagnostic, double-confirmed gateway reboot, and iOS Keychain credential storage.

## Install on Your iPhone
1. Open `CalixControl.xcodeproj` in Xcode.
2. Select the **CalixControl** target → **Signing & Capabilities** → choose your Apple ID under **Team**.
3. Connect your iPhone (or select your iPhone over Wi-Fi), make sure you're on your home Wi-Fi (`iQ Zardasht 5G`), and press **Run (`⌘R`)**.
4. When prompted on iPhone, tap **Allow** for **Local Network** access so the app can talk to `192.168.1.1`.
# CalixControl
