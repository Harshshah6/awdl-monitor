import Foundation
import IOKit

public struct PCIDeviceMatch: Sendable {
    public let vendorID: UInt32
    public let deviceID: UInt32
    public let subsystemVendorID: UInt32
    public let subsystemID: UInt32
    public let classCode: UInt32
    public let pciPath: String
    public let ioClass: String
    public let driverHint: String?
    public let mtkAWDLStats: DriverAWDLStats?
}

public struct USBWiFiMatch: Sendable {
    public let vendorID: UInt32
    public let productID: UInt32
    public let productName: String
    public let vendorName: String
}

public enum ChipsetCatalog {
    public static func identifyPCI(vendor: UInt32, device: UInt32) -> (ChipsetVendor, String) {
        switch vendor {
        case 0x8086:
            let name: String = switch device {
            case 0x2723: "Intel Wi-Fi 6 AX200"
            case 0x2725: "Intel Wi-Fi 6E AX210"
            case 0x272B: "Intel Wi-Fi 7 BE200"
            case 0x02F0, 0x06F0, 0xA0F0, 0x43F0, 0x34F0, 0x3DF0: "Intel Wi-Fi 6 AX201"
            case 0x51F0, 0x51F1, 0x54F0, 0x7A70, 0x7AF0, 0x7E40, 0x7F70: "Intel Wi-Fi 6E AX211 / AX411"
            case 0x9DF0, 0xA370, 0x31DC: "Intel Wireless-AC 9560"
            case 0x2526: "Intel Wireless-AC 9260"
            case 0x24FD: "Intel Dual Band Wireless-AC 8265"
            case 0x24F3: "Intel Dual Band Wireless-AC 8260"
            case 0x095A, 0x095B: "Intel Dual Band Wireless-AC 7265"
            case 0x08B1, 0x08B2: "Intel Dual Band Wireless-AC 7260"
            case 0x24FB: "Intel Dual Band Wireless-AC 3168"
            case 0x3165, 0x3166: "Intel Dual Band Wireless-AC 3165"
            default: String(format: "Intel Wireless (0x%04X)", device)
            }
            return (.intel, name)

        case 0x14C3:
            let name: String = switch device {
            case 0x0616, 0x7922: "MediaTek MT7922 / AMD RZ616 (Wi-Fi 6E)"
            case 0x7961: "MediaTek MT7921 (Wi-Fi 6)"
            case 0x0608: "MediaTek MT7921K / AMD RZ608 (Wi-Fi 6E)"
            case 0x7925: "MediaTek MT7925 (Wi-Fi 7)"
            case 0x7927: "MediaTek MT7927 / RZ738 (Wi-Fi 7)"
            default: String(format: "MediaTek Wireless (0x%04X)", device)
            }
            return (.mediatek, name)

        case 0x14E4:
            let name: String = switch device {
            case 0x43A0: "Broadcom BCM4360 (802.11ac)"
            case 0x43BA: "Broadcom BCM43602 (802.11ac)"
            case 0x43B1: "Broadcom BCM4352 (802.11ac)"
            case 0x43A3: "Broadcom BCM4350 (802.11ac)"
            case 0x43EC: "Broadcom BCM4356 (802.11ac)"
            case 0x4464: "Broadcom BCM4364 (Apple T2)"
            case 0x4488: "Broadcom BCM4377 (Apple)"
            case 0x4433: "Broadcom BCM4387 (Apple)"
            case 0x4353: "Broadcom BCM43224 (802.11n)"
            case 0x4331: "Broadcom BCM4331 (802.11n)"
            case 0x4357: "Broadcom BCM43225 (802.11n)"
            case 0x4365: "Broadcom BCM43142 (Unsupported)"
            default: String(format: "Broadcom Wireless (0x%04X)", device)
            }
            return (.broadcom, name)

        case 0x10EC:
            let name: String = switch device {
            case 0xC821: "Realtek RTL8821CE (802.11ac)"
            case 0xC822: "Realtek RTL8822CE (802.11ac)"
            case 0xB822: "Realtek RTL8822BE (802.11ac)"
            case 0x8852: "Realtek RTL8852AE (Wi-Fi 6)"
            case 0xB852: "Realtek RTL8852BE (Wi-Fi 6)"
            case 0xB520: "Realtek RTL8852BTE / RTL8852BE (Wi-Fi 6)"
            case 0xC852: "Realtek RTL8852CE (Wi-Fi 6E)"
            case 0x8179: "Realtek RTL8188EE (802.11n)"
            case 0x818B: "Realtek RTL8192EE (802.11n)"
            default: String(format: "Realtek PCIe Wireless (0x%04X)", device)
            }
            return (.realtek, name)

        case 0x168C:
            let name: String = switch device {
            case 0x002A: "Qualcomm Atheros AR9280"
            case 0x002B: "Qualcomm Atheros AR9285"
            case 0x0030: "Qualcomm Atheros AR9380"
            case 0x0034: "Qualcomm Atheros AR9462"
            case 0x0032: "Qualcomm Atheros AR9485"
            case 0x0036: "Qualcomm Atheros AR9565"
            case 0x003E: "Qualcomm Atheros QCA6174"
            case 0x0042: "Qualcomm Atheros QCA9377"
            default: String(format: "Qualcomm Atheros (0x%04X)", device)
            }
            return (.atheros, name)

        case 0x106B:
            return (.apple, String(format: "Apple Wireless Controller (0x%04X)", device))

        default:
            return (.unknown, String(format: "PCI Wireless (0x%04X:0x%04X)", vendor, device))
        }
    }

    public static func isKnownUSBWiFi(vendor: UInt32, product: UInt32, name: String) -> (ChipsetVendor, String)? {
        let lower = name.lowercased()
        let knownRealtekUSBVendors: Set<UInt32> = [0x0BDA, 0x2357, 0x0846, 0x0B05, 0x7392, 0x2001, 0x0DF6, 0x050D]
        if vendor == 0x0BDA {
            let chip: String = switch product {
            case 0x8812, 0x881A: "Realtek RTL8812AU USB (AC1200)"
            case 0x8813: "Realtek RTL8814AU USB (AC1900)"
            case 0xB812, 0xB82C: "Realtek RTL8812BU / RTL8822BU USB"
            case 0xC811, 0xC820: "Realtek RTL8811CU / RTL8821CU USB"
            case 0xF179, 0x8179, 0x0179: "Realtek RTL8188EUS / FTGU USB"
            case 0x818B, 0x8192: "Realtek RTL8192EU USB"
            default:
                if lower.contains("802.11") || lower.contains("wlan") || lower.contains("wifi") || lower.contains("wi-fi") {
                    String(format: "Realtek USB WLAN (0x%04X)", product)
                } else {
                    ""
                }
            }
            if !chip.isEmpty { return (.realtek, chip) }
        }
        if knownRealtekUSBVendors.contains(vendor),
           lower.contains("802.11") || lower.contains("wlan") || lower.contains("wifi") || lower.contains("wi-fi") || lower.contains("wireless") {
            return (.realtek, name.isEmpty ? String(format: "USB Wi-Fi Adapter (0x%04X:0x%04X)", vendor, product) : name)
        }
        if vendor == 0x0E8D && (lower.contains("wlan") || lower.contains("wifi") || lower.contains("792") || lower.contains("796")) {
            return (.mediatek, name.isEmpty ? String(format: "MediaTek USB WLAN (0x%04X)", product) : name)
        }
        return nil
    }
}

public final class HackintoshHardwareDetector {
    public init() {}

    public func detect(
        wifiSnapshot: WiFiInterfaceSnapshot,
        awdlSnapshot: AWDLInterfaceSnapshot,
        bluetoothSnapshot: BluetoothSnapshot
    ) async -> HackintoshHardwareReport {
        let kextsTask = Task.detached { await self.fetchLoadedKexts() }
        let smbiosTask = Task.detached { await self.fetchSMBIOSAndOS() }
        let airDropModeTask = Task.detached { await self.fetchAirDropDiscoverableMode() }

        let pciMatches = scanPCIWirelessDevices()
        let usbMatches = scanUSBWirelessDevices()
        let kexts = await kextsTask.value
        let (smbios, osVersion, osBuild, bootArgs) = await smbiosTask.value
        let airDropMode = await airDropModeTask.value

        var report = HackintoshHardwareReport()
        report.loadedKexts = kexts
        report.smbiosModel = smbios
        report.macOSVersion = osVersion
        report.macOSBuild = osBuild
        report.bootArgs = bootArgs
        report.airDropDiscoverableMode = airDropMode

        if let primaryPCI = pciMatches.first {
            let (vendor, chipName) = ChipsetCatalog.identifyPCI(vendor: primaryPCI.vendorID, device: primaryPCI.deviceID)
            report.wifiVendor = vendor
            report.wifiChipName = chipName
            report.wifiVendorID = String(format: "0x%04X", primaryPCI.vendorID)
            report.wifiDeviceID = String(format: "0x%04X", primaryPCI.deviceID)
            report.wifiSubsystemID = String(format: "0x%04X", primaryPCI.subsystemID)
            report.wifiBusType = "PCIe"
            report.pciPath = primaryPCI.pciPath
            report.driverAWDLStats = primaryPCI.mtkAWDLStats
        } else if let primaryUSB = usbMatches.first,
                  let (vendor, chipName) = ChipsetCatalog.isKnownUSBWiFi(
                      vendor: primaryUSB.vendorID,
                      product: primaryUSB.productID,
                      name: primaryUSB.productName
                  ) {
            report.wifiVendor = vendor
            report.wifiChipName = chipName
            report.wifiVendorID = String(format: "0x%04X", primaryUSB.vendorID)
            report.wifiDeviceID = String(format: "0x%04X", primaryUSB.productID)
            report.wifiSubsystemID = "--"
            report.wifiBusType = "USB"
        } else if isAppleSilicon() {
            report.wifiVendor = .apple
            report.wifiChipName = "Apple Integrated Wireless"
            report.wifiBusType = "SoC"
        }

        report.driverStack = classifyDriverStack(
            vendor: report.wifiVendor,
            busType: report.wifiBusType,
            kexts: kexts,
            wifiSnapshot: wifiSnapshot,
            pciMatches: pciMatches
        )

        let (verdict, findings) = evaluateCompatibility(
            report: report,
            wifi: wifiSnapshot,
            awdl: awdlSnapshot,
            bluetooth: bluetoothSnapshot
        )
        report.compatibilityVerdict = verdict
        report.findings = findings

        return report
    }

    public func classifyDriverStack(
        vendor: ChipsetVendor,
        busType: String,
        kexts: [LoadedKextInfo],
        wifiSnapshot: WiFiInterfaceSnapshot,
        pciMatches: [PCIDeviceMatch]
    ) -> DriverStackKind {
        let ids = kexts.map { $0.bundleID.lowercased() }
        let fwLower = wifiSnapshot.firmwareVersion.lowercased()
        let driverHint = pciMatches.compactMap { $0.driverHint?.lowercased() }.joined(separator: " ")

        if ids.contains(where: { $0.contains("airportmtk") || $0.contains("simplemtk") }) ||
            driverHint.contains("mtk") || fwLower.contains("mt79") {
            return .airportMtkWlan
        }
        if ids.contains(where: { $0.contains("airportitlwm") }) ||
            driverHint.contains("airportitlwm") ||
            (fwLower.contains("itlwm") && wifiSnapshot.interfaceName.hasPrefix("en") && !wifiSnapshot.cardType.isEmpty && wifiSnapshot.cardType != "--") {
            return .airportItlwm
        }
        if ids.contains(where: { $0 == "com.zxystd.itlwm" || $0.hasSuffix(".itlwm") }) ||
            driverHint.contains("itlwm") {
            return .itlwmEthernet
        }
        if ids.contains(where: { $0.contains("brcmnic") || $0.contains("brcm4360") || $0.contains("airportbrcm") }) {
            let hasOCLP = ids.contains(where: { $0.contains("ioskywalkfamily") || $0.contains("io80211familylegacy") })
            return hasOCLP ? .broadcomOCLP : .broadcomNative
        }
        if ids.contains(where: { $0.contains("airportatheros") || $0.contains("hs80211") }) {
            return .atherosLegacy
        }
        if ids.contains(where: { $0.contains("rtwlanu") || ($0.contains("realtek") && $0.contains("wlan")) }) ||
            (vendor == .realtek && busType == "USB") {
            return .realtekUSB
        }
        if ids.contains(where: { $0.contains("rtw89") }) ||
            wifiSnapshot.firmwareVersion.lowercased().contains("rtw89") ||
            driverHint.contains("rtw89") {
            return .realtekRTW89
        }
        if vendor == .realtek && busType == "PCIe" {
            return .realtekPCI
        }
        if vendor == .apple || isAppleSilicon() {
            return .appleNative
        }
        if vendor == .mediatek && fwLower.contains("itlwm") {
            return .airportMtkWlan
        }
        return .unknown
    }

    private func evaluateCompatibility(
        report: HackintoshHardwareReport,
        wifi: WiFiInterfaceSnapshot,
        awdl: AWDLInterfaceSnapshot,
        bluetooth: BluetoothSnapshot
    ) -> (CompatibilityVerdict, [HardwareFinding]) {
        var findings: [HardwareFinding] = []

        if report.wifiVendor == .unknown && !wifi.poweredOn && !awdl.exists {
            findings.append(HardwareFinding(
                id: "no-wifi",
                severity: .critical,
                title: "No Supported Wi-Fi Adapter Detected",
                detail: "Neither a recognized PCIe/USB wireless controller nor an active CoreWLAN interface was found.",
                fixHint: "Verify ACPI/PCIe mapping, kext injection in OpenCore config.plist, or USB port mapping."
            ))
            return (.missingWiFi, findings)
        }

        // Driver stack & AWDL assessment
        switch report.driverStack {
        case .itlwmEthernet:
            findings.append(HardwareFinding(
                id: "itlwm-eth",
                severity: .critical,
                title: "itlwm Ethernet Emulation Active (No AWDL)",
                detail: "Standard itlwm presents Wi-Fi as a wired Ethernet interface for HeliPort and does not create awdl0.",
                fixHint: "Switch to AirportItlwm (or OCLP + AirportItlwm on Sonoma/Sequoia/Tahoe) if you need awdl0/AirDrop."
            ))
        case .realtekUSB:
            findings.append(HardwareFinding(
                id: "realtek-usb",
                severity: .critical,
                title: "Realtek USB WLAN Driver Does Not Expose AWDL",
                detail: "RtWlanU / USB Wi-Fi drivers emulate standard 802.3/WLAN without Apple IO80211P2PInterface.",
                fixHint: "AWDL/AirDrop requires a PCIe card with IO80211 P2P support (Broadcom, supported Intel AirportItlwm, or patched MediaTek)."
            ))
        case .realtekRTW89:
            let p2pOff = report.bootArgs.lowercased().contains("-broadtekp2poff")
            findings.append(HardwareFinding(
                id: "realtek-rtw89",
                severity: p2pOff ? .critical : (awdl.hasWifip2pdAgent ? .ok : .warning),
                title: p2pOff ? "AirPort_RTW89 P2P Disabled by -broadtekp2poff" : "Realtek AirPort_RTW89 Stack",
                detail: p2pOff
                    ? "Boot-arg -broadtekp2poff disables AWDL/P2P in AirPort_RTW89, so wifip2pd cannot attach to awdl0."
                    : (awdl.hasWifip2pdAgent ? "AirPort_RTW89 has awdl0 with wifip2pd attached." : "AirPort_RTW89 loaded, but wifip2pd AWDL agent is not attached to awdl0."),
                fixHint: p2pOff ? "Remove -broadtekp2poff from OpenCore NVRAM boot-args (keep a backup EFI) if your RTW89 build supports P2P." : "Check -broadtekbeta / RTW89 P2P support and verify both TX and RX packets on awdl0."
            ))
        case .realtekPCI:
            findings.append(HardwareFinding(
                id: "realtek-pci",
                severity: .warning,
                title: "Realtek PCIe Wi-Fi Has Limited macOS Support",
                detail: "Most Realtek PCIe cards lack native IO80211 P2P / AWDL frame scheduling unless running a custom Airport port.",
                fixHint: "Check whether awdl0 is created and verify P2P mDNS probe results in Overview."
            ))
        case .atherosLegacy:
            findings.append(HardwareFinding(
                id: "atheros-legacy",
                severity: .warning,
                title: "Legacy Atheros 802.11n Driver",
                detail: "AirPortAtheros40 supports basic infrastructure Wi-Fi via legacy patches but generally lacks modern AWDL/AirDrop.",
                fixHint: "Upgrade to a Broadcom BCM94360/BCM4352 or supported Intel/MediaTek card for AWDL."
            ))
        case .broadcomOCLP:
            findings.append(HardwareFinding(
                id: "brcm-oclp",
                severity: .ok,
                title: "Broadcom + OpenCore Legacy Patcher Stack",
                detail: "AirPortBrcmNIC with IOSkywalkFamily/IO80211FamilyLegacy detected.",
                fixHint: nil
            ))
        case .broadcomNative, .appleNative:
            findings.append(HardwareFinding(
                id: "native-brcm",
                severity: .ok,
                title: "Native Apple/Broadcom IO80211 Stack",
                detail: "Full native AWDL, Sidecar, and AirDrop hardware pipeline expected.",
                fixHint: nil
            ))
        case .airportItlwm:
            findings.append(HardwareFinding(
                id: "airport-itlwm",
                severity: awdl.exists ? .ok : .warning,
                title: "AirportItlwm IO80211 Stack",
                detail: awdl.exists
                    ? "AirportItlwm has initialized awdl0. Note: some Intel firmware/macOS combos have unidirectional or flaky AirDrop."
                    : "AirportItlwm loaded, but awdl0 is not present on this macOS/kext version.",
                fixHint: awdl.exists ? "Use the Active AWDL Probe + real iPhone/Mac test to verify both TX and RX." : "Check OCLP / AirportItlwm build compatibility for macOS \(report.macOSVersion)."
            ))
        case .airportMtkWlan:
            findings.append(HardwareFinding(
                id: "airport-mtk",
                severity: awdl.exists ? .ok : .warning,
                title: "MediaTek AirportMtkWlan / MTK Stack",
                detail: awdl.exists
                    ? "MediaTek firmware (\(wifi.firmwareVersion)) exposes awdl0. Verify P2P channel-hopping and peer TX/RX under load."
                    : "MediaTek driver detected, but awdl0 is absent.",
                fixHint: "Ensure AirportMtkBtFw/Patcher and a valid country code (e.g. US) are active for full AirDrop discovery."
            ))
        case .unknown:
            findings.append(HardwareFinding(
                id: "unknown-drv",
                severity: awdl.exists ? .warning : .critical,
                title: "Unclassified Wireless Driver",
                detail: "Could not match a known Hackintosh kext bundle ID in loaded kexts.",
                fixHint: "Inspect Loaded Kexts table below to confirm which driver owns \(wifi.interfaceName)."
            ))
        }

        // AWDL Interface Check
        if !awdl.exists {
            findings.append(HardwareFinding(
                id: "awdl-missing",
                severity: .critical,
                title: "awdl0 Interface Missing",
                detail: "macOS requires the awdl0 virtual P2P interface for AirDrop, Sidecar, AirPlay P2P, and Universal Control.",
                fixHint: "Ensure Wi-Fi is powered ON, not using plain itlwm/USB Ethernet emulation, and wifip2pd is running."
            ))
        } else if !awdl.isUp || !awdl.isActive {
            findings.append(HardwareFinding(
                id: "awdl-down",
                severity: .warning,
                title: "awdl0 Present But Inactive (\(awdl.statusText))",
                detail: "Interface awdl0 exists (MTU \(awdl.mtu)) but is not currently marked UP & active.",
                fixHint: "Toggle Wi-Fi off/on or trigger AirDrop in Finder to wake wifip2pd."
            ))
        } else {
            findings.append(HardwareFinding(
                id: "awdl-up",
                severity: .ok,
                title: "awdl0 Up & Active (Quality \(awdl.linkQualityScore.map(String.init) ?? "--"))",
                detail: "awdl0 is UP/RUNNING with MAC \(awdl.macAddress) and IPv6 \(awdl.ipv6LinkLocal).",
                fixHint: nil
            ))
            if let drvStats = report.driverAWDLStats, drvStats.svcRx == 0 && drvStats.peerVersion == 0 {
                findings.append(HardwareFinding(
                    id: "driver-awdl-nosync",
                    severity: .warning,
                    title: "Driver AWDL Peer Sync Inactive (ver=0 · Svc TX/RX: \(drvStats.svcTx)/\(drvStats.svcRx))",
                    detail: "Driver is sending AWDL frames on Ch \(drvStats.channel) (sent \(drvStats.sentFrames), data TX/RX \(drvStats.dataTx)/\(drvStats.dataRx), ucast \(drvStats.unicastCount)) without receiving peer AWDL sync frames. This causes AirDrop icons to appear via BLE while file transfers fail.",
                    fixHint: "Ensure both devices are on the same 5 GHz channel (or 2.4 GHz), verify Country Code matches, and avoid 160 MHz width if AWDL channel-hopping drops frames. Note: -mtkawdl is experimental for bidirectional AirDrop."
                ))
            } else if awdl.txPackets > 50 && awdl.rxPackets == 0 {
                findings.append(HardwareFinding(
                    id: "awdl-rx-zero",
                    severity: .warning,
                    title: "awdl0 TX Active (\(awdl.txPackets) pkts) With 0 RX Packets",
                    detail: "Outbound AWDL frames are leaving awdl0, but zero incoming packets have been received yet.",
                    fixHint: "Confirm the other device has Finder AirDrop open and set to 'Everyone for 10 Minutes' (it auto-reverts after 10 min). If it still shows 0 RX, use 'Cycle Wi-Fi Radio Power' in Recovery & Fixes rather than only bouncing awdl0."
                ))
            }
        }

        // Bluetooth & BLE Check (Crucial for AirDrop discovery handshake!)
        if !bluetooth.available || !bluetooth.isPoweredOn {
            findings.append(HardwareFinding(
                id: "bt-off",
                severity: .critical,
                title: "Bluetooth Unavailable or Powered Off",
                detail: "AirDrop uses Bluetooth Low Energy (BLE) beacons to discover nearby devices before elevating to awdl0.",
                fixHint: "Enable Bluetooth and verify USB port mapping + BlueToolFixup / IntelBluetoothFirmware / BrcmPatchRAM3 / AirportMtkBtFw."
            ))
        } else if !bluetooth.supportsBLE {
            findings.append(HardwareFinding(
                id: "bt-noble",
                severity: .warning,
                title: "Bluetooth Powered On Without BLE/LE Advertisement Flag",
                detail: "Controller \(bluetooth.chipset) is on, but LE/AACP capability was not reported.",
                fixHint: "Verify BlueToolFixup and chipset-specific BT firmware injector are loaded."
            ))
        } else {
            findings.append(HardwareFinding(
                id: "bt-ok",
                severity: .ok,
                title: "Bluetooth BLE Ready (\(bluetooth.chipset))",
                detail: "Transport: \(bluetooth.transport), Services: \(bluetooth.supportedServices.joined(separator: " ")).",
                fixHint: nil
            ))
        }

        // AirDrop Discoverable Mode
        if report.airDropDiscoverableMode.localizedCaseInsensitiveContains("Off") {
            findings.append(HardwareFinding(
                id: "airdrop-off",
                severity: .warning,
                title: "AirDrop Receiving Set to Off",
                detail: "com.apple.sharingd DiscoverableMode is currently Off, so incoming AirDrop requests will be ignored.",
                fixHint: "Open Finder → AirDrop and set 'Allow me to be discovered by' to Everyone or Contacts Only."
            ))
        }

        // Country code / channel check
        if wifi.countryCode == "--" || wifi.countryCode.isEmpty || wifi.countryCode == "X0" {
            findings.append(HardwareFinding(
                id: "country-code",
                severity: .warning,
                title: "Wireless Country Code Unset (\(wifi.countryCode))",
                detail: "An unset or generic country code can block 5 GHz / social channel 149 or 6/44 AWDL scheduling.",
                fixHint: "Set brcmfx-country=US (Broadcom) or configure country code in AirportItlwm/config.plist."
            ))
        }

        // Verdict
        let verdict: CompatibilityVerdict
        switch report.driverStack {
        case .broadcomNative, .appleNative:
            verdict = awdl.exists ? .fullNative : .partialOrExperimental
        case .broadcomOCLP:
            verdict = awdl.exists ? .patchedSupported : .partialOrExperimental
        case .airportItlwm, .airportMtkWlan:
            verdict = awdl.exists ? .patchedSupported : .partialOrExperimental
        case .realtekRTW89:
            let p2pOff = report.bootArgs.lowercased().contains("-broadtekp2poff")
            verdict = p2pOff ? .unsupportedDriver : (awdl.exists && awdl.hasWifip2pdAgent ? .patchedSupported : .partialOrExperimental)
        case .itlwmEthernet, .realtekUSB, .atherosLegacy:
            verdict = awdl.exists ? .partialOrExperimental : .unsupportedDriver
        case .realtekPCI, .unknown:
            verdict = awdl.exists ? .partialOrExperimental : .unsupportedDriver
        }

        return (verdict, findings)
    }

    private func scanPCIWirelessDevices() -> [PCIDeviceMatch] {
        var matches: [PCIDeviceMatch] = []
        guard let matching = IOServiceMatching("IOPCIDevice") else { return matches }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return matches
        }
        defer { IOObjectRelease(iterator) }

        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            var propsRef: Unmanaged<CFMutableDictionary>?
            guard IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                  let dict = propsRef?.takeRetainedValue() as? [String: Any] else {
                continue
            }

            let classCode = readUInt32(dict["class-code"]) ?? 0
            // 0x028000 = Network controller (Wi-Fi / Wireless)
            let isWirelessClass = (classCode & 0xFFFF00) == 0x028000
            let vendor = readUInt32(dict["vendor-id"]) ?? 0
            let device = readUInt32(dict["device-id"]) ?? 0
            let subVendor = readUInt32(dict["subsystem-vendor-id"]) ?? 0
            let subID = readUInt32(dict["subsystem-id"]) ?? 0
            let ioClass = dict["IOClass"] as? String ?? ""
            let acpiPath = dict["acpi-path"] as? String ?? (dict["pcidebug"] as? String ?? "")

            let knownWiFiVendors: Set<UInt32> = [0x14C3, 0x14E4, 0x8086, 0x168C, 0x106B]
            let isRealtekWiFi = vendor == 0x10EC && isWirelessClass

            if isWirelessClass && (knownWiFiVendors.contains(vendor) || isRealtekWiFi || ioClass.localizedCaseInsensitiveContains("80211")) {
                var hint: String?
                var mtkStats: DriverAWDLStats?
                if let mtkLog = dict["MtkDebugLog"] as? String {
                    hint = "AirportMtkWlan"
                    mtkStats = Self.parseMtkAWDLStats(mtkLog)
                }
                if let nameData = dict["IOName"] as? String, nameData.contains("pci") {
                    // Check children for driver class name
                    hint = hint ?? findChildDriverHint(service: service)
                }
                matches.append(PCIDeviceMatch(
                    vendorID: vendor,
                    deviceID: device,
                    subsystemVendorID: subVendor,
                    subsystemID: subID,
                    classCode: classCode,
                    pciPath: acpiPath,
                    ioClass: ioClass,
                    driverHint: hint,
                    mtkAWDLStats: mtkStats
                ))
            }
        }
        return matches
    }

    private func findChildDriverHint(service: io_registry_entry_t) -> String? {
        var childIter: io_iterator_t = 0
        guard IORegistryEntryGetChildIterator(service, kIOServicePlane, &childIter) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(childIter) }
        while case let child = IOIteratorNext(childIter), child != 0 {
            defer { IOObjectRelease(child) }
            var classNameBuf = [CChar](repeating: 0, count: 128)
            IOObjectGetClass(child, &classNameBuf)
            let cls = String(cString: classNameBuf)
            if !cls.isEmpty && cls != "IOPCIDevice" {
                return cls
            }
        }
        return nil
    }

    private func scanUSBWirelessDevices() -> [USBWiFiMatch] {
        var matches: [USBWiFiMatch] = []
        guard let matching = IOServiceMatching("IOUSBHostDevice") else { return matches }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return matches
        }
        defer { IOObjectRelease(iterator) }

        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            var propsRef: Unmanaged<CFMutableDictionary>?
            guard IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                  let dict = propsRef?.takeRetainedValue() as? [String: Any] else {
                continue
            }
            let vendor = readUInt32(dict["idVendor"]) ?? 0
            let product = readUInt32(dict["idProduct"]) ?? 0
            let prodName = (dict["USB Product Name"] as? String) ?? (dict["kUSBProductString"] as? String) ?? ""
            let vendName = (dict["USB Vendor Name"] as? String) ?? (dict["kUSBVendorString"] as? String) ?? ""

            if ChipsetCatalog.isKnownUSBWiFi(vendor: vendor, product: product, name: prodName) != nil {
                matches.append(USBWiFiMatch(
                    vendorID: vendor,
                    productID: product,
                    productName: prodName,
                    vendorName: vendName
                ))
            }
        }
        return matches
    }

    private func readUInt32(_ value: Any?) -> UInt32? {
        if let num = value as? NSNumber {
            return num.uint32Value
        }
        if let data = value as? Data, data.count >= 4 {
            return data.withUnsafeBytes { $0.load(as: UInt32.self) }
        }
        if let data = value as? Data, data.count == 2 {
            return UInt32(data.withUnsafeBytes { $0.load(as: UInt16.self) })
        }
        return nil
    }

    private func fetchLoadedKexts() async -> [LoadedKextInfo] {
        var result = await ShellRunner.run("/usr/bin/kmutil", arguments: ["showloaded", "--list-only"], timeout: 4.0)
        if result.exitCode != 0 || result.stdout.isEmpty {
            result = await ShellRunner.run("/usr/sbin/kextstat", arguments: ["-l"], timeout: 4.0)
        }
        let keywords = [
            "itlwm", "airport", "brcm", "80211", "skywalk", "realtek", "rtw",
            "mediatek", "mtk", "atheros", "bluetooth", "bluetool", "lilu", "amfi"
        ]
        var list: [LoadedKextInfo] = []
        for line in result.stdout.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let lower = trimmed.lowercased()
            guard keywords.contains(where: { lower.contains($0) }) else { continue }
            if let parsed = Self.parseKextLine(trimmed) {
                list.append(parsed)
            }
        }
        return list.sorted { $0.bundleID < $1.bundleID }
    }

    public static func parseKextLine(_ line: String) -> LoadedKextInfo? {
        // Format: "   94    1 0xffffff8002188000 0x2cd011   0x2cd011   com.apple.iokit.IO80211Family (1200.13.1) ..."
        let pattern = #"^\s*(\d+)\s+\d+\s+0x[0-9a-fA-F]+\s+0x[0-9a-fA-F]+\s+0x[0-9a-fA-F]+\s+([^\s]+)\s+\(([^)]+)\)"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
              match.numberOfRanges >= 4,
              let idxRange = Range(match.range(at: 1), in: line),
              let idRange = Range(match.range(at: 2), in: line),
              let verRange = Range(match.range(at: 3), in: line) else {
            return nil
        }
        return LoadedKextInfo(
            bundleID: String(line[idRange]),
            version: String(line[verRange]),
            index: Int(line[idxRange]) ?? 0
        )
    }

    public static func parseMtkAWDLStats(_ logText: String) -> DriverAWDLStats? {
        // [5353.048] SimpleMtkWlan-mwx: mwx0: awdl chan=44 dev=1 sent=60173 fail=0 svc=19662/0 ver=0 data=396/2 ucast=0 last=0 rate=0
        let pattern = #"awdl\s+chan=(\d+)\s+dev=\d+\s+sent=(\d+)\s+fail=(\d+)\s+svc=(\d+)/(\d+)\s+ver=(\d+)\s+data=(\d+)/(\d+)\s+ucast=(\d+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let matches = regex.matches(in: logText, range: NSRange(logText.startIndex..., in: logText))
        guard let last = matches.last, last.numberOfRanges >= 10 else { return nil }

        func intVal(_ idx: Int) -> UInt64 {
            guard let r = Range(last.range(at: idx), in: logText) else { return 0 }
            return UInt64(logText[r]) ?? 0
        }

        return DriverAWDLStats(
            channel: Int(intVal(1)),
            sentFrames: intVal(2),
            failedFrames: intVal(3),
            svcTx: intVal(4),
            svcRx: intVal(5),
            peerVersion: Int(intVal(6)),
            dataTx: intVal(7),
            dataRx: intVal(8),
            unicastCount: intVal(9)
        )
    }

    private func fetchSMBIOSAndOS() async -> (String, String, String, String) {
        let hwModel = await ShellRunner.run("/usr/sbin/sysctl", arguments: ["-n", "hw.model"], timeout: 2.0)
        let bootArgs = await ShellRunner.run("/usr/sbin/sysctl", arguments: ["-n", "kern.bootargs"], timeout: 2.0)
        let osVer = await ShellRunner.run("/usr/bin/sw_vers", arguments: ["-productVersion"], timeout: 2.0)
        let osBuild = await ShellRunner.run("/usr/bin/sw_vers", arguments: ["-buildVersion"], timeout: 2.0)
        return (
            hwModel.stdout.trimmingCharacters(in: .whitespacesAndNewlines),
            osVer.stdout.trimmingCharacters(in: .whitespacesAndNewlines),
            osBuild.stdout.trimmingCharacters(in: .whitespacesAndNewlines),
            bootArgs.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    private func fetchAirDropDiscoverableMode() async -> String {
        let res = await ShellRunner.run("/usr/bin/defaults", arguments: ["read", "com.apple.sharingd", "DiscoverableMode"], timeout: 2.0)
        let mode = res.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        return mode.isEmpty ? "Contacts Only / Default" : mode
    }

    private func isAppleSilicon() -> Bool {
        #if arch(arm64)
        return true
        #else
        return false
        #endif
    }
}
