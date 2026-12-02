import Foundation

public struct ChipsetMatrixRow: Identifiable, Sendable {
    public let id: String
    public let vendor: ChipsetVendor
    public let chipsets: String
    public let recommendedKexts: String
    public let awdlSupport: String
    public let airDropTxRx: String
    public let notes: String

    public init(
        id: String,
        vendor: ChipsetVendor,
        chipsets: String,
        recommendedKexts: String,
        awdlSupport: String,
        airDropTxRx: String,
        notes: String
    ) {
        self.id = id
        self.vendor = vendor
        self.chipsets = chipsets
        self.recommendedKexts = recommendedKexts
        self.awdlSupport = awdlSupport
        self.airDropTxRx = airDropTxRx
        self.notes = notes
    }
}

public enum ChipsetReferenceGuide {
    public static let matrix: [ChipsetMatrixRow] = [
        ChipsetMatrixRow(
            id: "broadcom-native",
            vendor: .broadcom,
            chipsets: "BCM94360CD, BCM94360CS2, BCM943602CS, Fenvi T919",
            recommendedKexts: "Native (Ventura-) or OCLP IOSkywalkFamily + IO80211FamilyLegacy (Sonoma/Sequoia/Tahoe)",
            awdlSupport: "Full (awdl0 + llw0)",
            airDropTxRx: "Bidirectional TX & RX",
            notes: "Gold-standard Hackintosh Wi-Fi/BT; requires OCLP root patches on macOS 14+."
        ),
        ChipsetMatrixRow(
            id: "broadcom-nonapple",
            vendor: .broadcom,
            chipsets: "BCM4352 (DW1560), BCM4350 (DW1820A), BCM4360NG",
            recommendedKexts: "AirportBrcmFixup + BrcmPatchRAM3 + BlueToolFixup (+ OCLP on 14+)",
            awdlSupport: "Full (awdl0)",
            airDropTxRx: "Bidirectional TX & RX",
            notes: "Set brcmfx-country=US (or region) so 5 GHz social channels match nearby devices."
        ),
        ChipsetMatrixRow(
            id: "intel-airport",
            vendor: .intel,
            chipsets: "AX200, AX201, AX210, AX211, AC 9260, AC 9560, AC 8265",
            recommendedKexts: "AirportItlwm + IntelBluetoothFirmware + IntelBTPatcher + BlueToolFixup",
            awdlSupport: "Experimental / Partial",
            airDropTxRx: "Varies by macOS/build",
            notes: "AirportItlwm exposes awdl0; AirDrop TX/RX depends on firmware & macOS version. Plain itlwm has NO awdl0."
        ),
        ChipsetMatrixRow(
            id: "intel-itlwm",
            vendor: .intel,
            chipsets: "Intel Wi-Fi via itlwm + HeliPort (incl. BE200/AX)",
            recommendedKexts: "itlwm.kext + HeliPort.app",
            awdlSupport: "None (Ethernet Emulation)",
            airDropTxRx: "Unsupported",
            notes: "itlwm emulates an enX Ethernet interface, so wifip2pd cannot attach awdl0."
        ),
        ChipsetMatrixRow(
            id: "mediatek",
            vendor: .mediatek,
            chipsets: "MT7922 (RZ616), MT7921, MT7921K (RZ608), MT7925",
            recommendedKexts: "AirportMtkWlan / MTK itlwm + AirportMtkBtFw + AirportMtkBtPatcher",
            awdlSupport: "Community / Patched (awdl0)",
            airDropTxRx: "Monitor TX/RX via Probe",
            notes: "Custom MTK drivers can bring up awdl0 + BLE; monitor channel dwell & NDP peers for stability."
        ),
        ChipsetMatrixRow(
            id: "realtek-rtw89",
            vendor: .realtek,
            chipsets: "RTL8852AE, RTL8852BE, RTL8852BTE (0xB520), RTL8852CE",
            recommendedKexts: "AirPort_RTW89 (rtw89) + RealtekBluetoothFirmware + BlueToolFixup (+ OCLP IOSkywalk)",
            awdlSupport: "Experimental (depends on -broadtekp2poff)",
            airDropTxRx: "Monitor wifip2pd & RX pkts",
            notes: "Removing -broadtekp2poff is required for wifip2pd to attach awdl0 if supported by your RTW89 build."
        ),
        ChipsetMatrixRow(
            id: "realtek-usb",
            vendor: .realtek,
            chipsets: "RTL8812AU, RTL8814AU, RTL8811CU, RTL8188EU, RTL8821CE",
            recommendedKexts: "RtWlanU / Chris1111 Wireless USB Adapter",
            awdlSupport: "None",
            airDropTxRx: "Unsupported",
            notes: "USB WLAN drivers lack IO80211P2PInterface; Wi-Fi internet works, but awdl0/AirDrop do not."
        ),
        ChipsetMatrixRow(
            id: "atheros",
            vendor: .atheros,
            chipsets: "AR9280, AR9380, AR9462, AR9565",
            recommendedKexts: "AirPortAtheros40 / HS80211Family (Legacy OCLP)",
            awdlSupport: "None (802.11n Legacy)",
            airDropTxRx: "Unsupported",
            notes: "Legacy 802.11n chipsets predate Apple AWDL."
        )
    ]
}
