# AWDL Monitor

A native macOS instrument for monitoring **AWDL (`awdl0` / `llw0`)**, **AirDrop**, **Continuity / Handoff**, and **Hackintosh wireless driver compatibility** across **Intel, Broadcom, MediaTek, Realtek, Qualcomm Atheros, and Apple** hardware — without requiring root privileges.

![AWDL Monitor Overview](docs/screenshots/overview.png)

## Why AWDL Monitor?

On Hackintosh systems, Finder's AirDrop window often fails silently: a device may appear briefly over Bluetooth LE and then vanish, or transfers hang at *"Waiting..."* because `awdl0` is missing, `wifip2pd` isn't attached, a boot-arg disabled P2P, or driver-level AWDL frame sync (`TX`/`RX`) is one-way.

**AWDL Monitor** exposes the full stack from PCI/USB hardware and kexts up through `awdl0`, `wifip2pd`, Skywalk, `sharingd`, Bonjour P2P (`NWBrowser` with `includePeerToPeer = true`), and IPv6 NDP neighbors.

---

## Screenshots

### Hardware & Hackintosh Compatibility Matrix
Auto-detects PCI/USB chipsets, loaded kexts, Bluetooth BLE/AACP/LEA readiness, `kern.bootargs` flags (such as `-mtkawdl` or `-broadtekp2poff`), and driver-level AWDL sync counters.

![Hardware Matrix](docs/screenshots/hardware.png)

### Devices & P2P Peers (Send / Receive Inspector)
Browses `_airdrop._tcp`, `_companion-link._tcp`, `_rdlink._tcp`, `_airplay._tcp`, and `_raop._tcp` over P2P, highlights peers discovered over `awdl0`, inspects Bonjour TXT records, lets you broadcast a transient `_awdlmon._tcp` test beacon, and runs `ping6 -I awdl0` against cached NDP neighbors.

![Devices & Peers](docs/screenshots/peers.png)

### Recovery & Fixes + Gated LAN Telemetry Endpoint
Restart AirDrop/Continuity daemons (`sharingd`, `rapportd`), set `DiscoverableMode` to `Everyone`, cycle Wi-Fi power, bounce `awdl0` / `wifip2pd` / `bluetoothd` / `mDNSResponder`, or toggle on a read-only LAN HTTP diagnostic endpoint (`:8789`) to inspect a second Hackintosh over the network.

![Recovery & Fixes](docs/screenshots/recovery.png)

### Live Daemon Stream
Streams `/usr/bin/log stream` for `sharingd`, `wifip2pd`, `rapportd`, `airportd`, and `bluetoothd` with TX/RX direction tagging, category filters, and error highlighting — zero `sudo` required.

![Live Stream](docs/screenshots/logs.png)

---

## Supported Chipsets & Driver Stacks

| Vendor | Examples | Detected Driver Stacks | Notes |
| :--- | :--- | :--- | :--- |
| **Broadcom** | BCM94360CD/CS2/NG, BCM4352, BCM4350 | Native `AirPortBrcmNIC`, OCLP `IOSkywalkFamily` + `IO80211FamilyLegacy`, `AirportBrcmFixup` | Full `awdl0`/`llw0` & bidirectional AirDrop |
| **Intel** | AX200, AX201, AX210, AX211, BE200, AC 9260/9560/8265 | `AirportItlwm` vs `itlwm` (Ethernet emulation + HeliPort) | Flags plain `itlwm` (no `awdl0`) vs `AirportItlwm` |
| **MediaTek** | MT7922 (RZ616), MT7921/K, MT7925 | `AirportMtkWlan` / `SimpleMtkWlan` (`-mtkawdl`), `AirportMtkBtFw` | Parses `MtkDebugLog` `awdl chan / sent / svc TX/RX / ver / ucast` |
| **Realtek** | RTL8852BTE (`0xB520`), RTL8852AE/BE/CE, USB dongles | `AirPort_RTW89` (`com.rtw89.driver`), `RtWlanU` | Detects `-broadtekp2poff` disabling `wifip2pd` & USB no-AWDL |
| **Qualcomm Atheros** | AR9280, AR9380, AR9462, AR9565 | `AirPortAtheros40` / `HS80211Family` | Flags legacy 802.11n limitations |
| **Apple** | Apple Silicon / T2 Wi-Fi | Native Apple Wireless | Full `awdl0` + `llw0` |

---

## Key Features

- **500 ms `awdl0` Oscilloscope**: Real-time TX & RX throughput (Bytes/s and Packets/s) read directly via BSD `getifaddrs` (`if_data`), plus packet/error/collision counters and Skywalk agent inspection (`NetIf`, `FlowSwitch`, `com.apple.wifip2pd`).
- **8-Stage Active AWDL Pipeline Probe**: End-to-end check across Hardware/Kext → Wi-Fi Radio & Country Code → Bluetooth/BLE → `awdl0` → `wifip2pd` → `sharingd`/`rapportd` → live P2P mDNS loopback (`_awdlmon._tcp`) + TX/RX delta → NDP/Peers.
- **Universal macOS Compatibility**: Built as a **Universal (`x86_64` + `arm64`)** bundle targeting **macOS 12.0 Monterey through macOS 26**.
- **Menu Bar Companion**: Native `NSStatusBar` popover showing live `awdl0` state, TX/RX rate, peer count, and one-click probe.
- **Export & Remote Inspection**: Export full Markdown/JSON diagnostics or enable the gated LAN HTTP endpoint (`/report`, `/markdown`, `/logs`, `/probe`, `/health`) on port `8789`.

---

## Build & Run

### Requirements
- macOS 12.0+ (runtime)
- Xcode 15+ / Swift 6 toolchain (for building from source)

### Run Tests
```bash
swift test
```

### Build Universal `.app`, `.zip`, and `.dmg`
```bash
./scripts/build_app.sh
```
Outputs to `dist/`:
- `dist/AWDL Monitor.app`
- `dist/AWDL-Monitor.dmg`
- `dist/AWDL-Monitor-macOS.zip`

For a single-architecture local build:
```bash
./scripts/build_app.sh --native-only
```

### Installing on Another Mac / Hackintosh
Transfer `dist/AWDL-Monitor.dmg` (or `dist/AWDL-Monitor-macOS.zip`) rather than the raw `.app` folder to preserve executable permissions. Because builds are ad-hoc signed, on first launch **Right-click → Open** (or run `xattr -cr "/Applications/AWDL Monitor.app"`).

---

## License

[MIT](LICENSE)
