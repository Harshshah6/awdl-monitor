import Foundation

public enum ChipsetVendor: String, Codable, CaseIterable, Sendable {
    case intel = "Intel"
    case broadcom = "Broadcom"
    case mediatek = "MediaTek"
    case realtek = "Realtek"
    case atheros = "Qualcomm Atheros"
    case apple = "Apple Silicon / Native"
    case unknown = "Unknown"
}

public enum DriverStackKind: String, Codable, CaseIterable, Sendable {
    case airportItlwm = "AirportItlwm (Native IO80211)"
    case itlwmEthernet = "itlwm (Ethernet Emulation + HeliPort)"
    case airportMtkWlan = "AirportMtkWlan / MTK itlwm"
    case broadcomNative = "AirPortBrcmNIC (Native)"
    case broadcomOCLP = "AirPortBrcmNIC + OCLP IOSkywalkFamily"
    case atherosLegacy = "AirPortAtheros40 / HS80211Family"
    case realtekUSB = "Realtek USB WLAN (RtWlanU / Chris1111)"
    case realtekRTW89 = "Realtek PCIe WLAN (AirPort_RTW89)"
    case realtekPCI = "Realtek PCIe WLAN"
    case appleNative = "Apple Native Wi-Fi"
    case unknown = "Unidentified Driver"
}

public enum CompatibilityVerdict: String, Codable, Sendable {
    case fullNative = "Native AWDL Supported"
    case patchedSupported = "Patched / Community AWDL Active"
    case partialOrExperimental = "Experimental / Partial AWDL"
    case unsupportedDriver = "AWDL Unavailable on Current Driver"
    case missingWiFi = "No Compatible Wi-Fi Detected"
}

public enum FindingSeverity: String, Codable, Sendable {
    case ok
    case warning
    case critical
}

public struct HardwareFinding: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let severity: FindingSeverity
    public let title: String
    public let detail: String
    public let fixHint: String?

    public init(id: String, severity: FindingSeverity, title: String, detail: String, fixHint: String? = nil) {
        self.id = id
        self.severity = severity
        self.title = title
        self.detail = detail
        self.fixHint = fixHint
    }
}

public struct LoadedKextInfo: Identifiable, Codable, Hashable, Sendable {
    public var id: String { bundleID }
    public let bundleID: String
    public let version: String
    public let index: Int

    public init(bundleID: String, version: String, index: Int) {
        self.bundleID = bundleID
        self.version = version
        self.index = index
    }
}

public struct DriverAWDLStats: Codable, Hashable, Sendable {
    public let channel: Int
    public let sentFrames: UInt64
    public let failedFrames: UInt64
    public let svcTx: UInt64
    public let svcRx: UInt64
    public let peerVersion: Int
    public let dataTx: UInt64
    public let dataRx: UInt64
    public let unicastCount: UInt64

    public init(
        channel: Int,
        sentFrames: UInt64,
        failedFrames: UInt64,
        svcTx: UInt64,
        svcRx: UInt64,
        peerVersion: Int,
        dataTx: UInt64,
        dataRx: UInt64,
        unicastCount: UInt64
    ) {
        self.channel = channel
        self.sentFrames = sentFrames
        self.failedFrames = failedFrames
        self.svcTx = svcTx
        self.svcRx = svcRx
        self.peerVersion = peerVersion
        self.dataTx = dataTx
        self.dataRx = dataRx
        self.unicastCount = unicastCount
    }
}

public struct HackintoshHardwareReport: Codable, Sendable {
    public var wifiVendor: ChipsetVendor
    public var wifiChipName: String
    public var wifiVendorID: String
    public var wifiDeviceID: String
    public var wifiSubsystemID: String
    public var wifiBusType: String
    public var pciPath: String?
    public var driverStack: DriverStackKind
    public var loadedKexts: [LoadedKextInfo]
    public var smbiosModel: String
    public var macOSVersion: String
    public var macOSBuild: String
    public var bootArgs: String
    public var driverAWDLStats: DriverAWDLStats?
    public var airDropDiscoverableMode: String
    public var compatibilityVerdict: CompatibilityVerdict
    public var findings: [HardwareFinding]

    public init(
        wifiVendor: ChipsetVendor = .unknown,
        wifiChipName: String = "Detecting...",
        wifiVendorID: String = "--",
        wifiDeviceID: String = "--",
        wifiSubsystemID: String = "--",
        wifiBusType: String = "--",
        pciPath: String? = nil,
        driverStack: DriverStackKind = .unknown,
        loadedKexts: [LoadedKextInfo] = [],
        smbiosModel: String = "--",
        macOSVersion: String = "--",
        macOSBuild: String = "--",
        bootArgs: String = "",
        driverAWDLStats: DriverAWDLStats? = nil,
        airDropDiscoverableMode: String = "Unknown",
        compatibilityVerdict: CompatibilityVerdict = .missingWiFi,
        findings: [HardwareFinding] = []
    ) {
        self.wifiVendor = wifiVendor
        self.wifiChipName = wifiChipName
        self.wifiVendorID = wifiVendorID
        self.wifiDeviceID = wifiDeviceID
        self.wifiSubsystemID = wifiSubsystemID
        self.wifiBusType = wifiBusType
        self.pciPath = pciPath
        self.driverStack = driverStack
        self.loadedKexts = loadedKexts
        self.smbiosModel = smbiosModel
        self.macOSVersion = macOSVersion
        self.macOSBuild = macOSBuild
        self.bootArgs = bootArgs
        self.driverAWDLStats = driverAWDLStats
        self.airDropDiscoverableMode = airDropDiscoverableMode
        self.compatibilityVerdict = compatibilityVerdict
        self.findings = findings
    }
}

public struct InterfaceAgentInfo: Identifiable, Codable, Hashable, Sendable {
    public var id: String { "\(domain):\(type)" }
    public let domain: String
    public let type: String
    public let description: String
    public let flags: String

    public init(domain: String, type: String, description: String, flags: String) {
        self.domain = domain
        self.type = type
        self.description = description
        self.flags = flags
    }
}

public struct AWDLInterfaceSnapshot: Codable, Sendable {
    public var interfaceName: String
    public var exists: Bool
    public var isUp: Bool
    public var isRunning: Bool
    public var isActive: Bool
    public var statusText: String
    public var flags: [String]
    public var eflags: [String]
    public var mtu: Int
    public var interfaceIndex: Int
    public var macAddress: String
    public var ipv6LinkLocal: String
    public var linkQualityScore: Int?
    public var linkQualityLabel: String
    public var stateAvailability: String
    public var uplinkEffectiveMbps: Double?
    public var uplinkMaxMbps: Double?
    public var downlinkEffectiveMbps: Double?
    public var downlinkMaxMbps: Double?
    public var scheduler: String
    public var lowPowerMode: Bool?
    public var agents: [InterfaceAgentInfo]
    public var rxBytes: UInt64
    public var txBytes: UInt64
    public var rxPackets: UInt64
    public var txPackets: UInt64
    public var rxErrors: UInt64
    public var txErrors: UInt64
    public var collisions: UInt64
    public var timestamp: Date

    public init(
        interfaceName: String = "awdl0",
        exists: Bool = false,
        isUp: Bool = false,
        isRunning: Bool = false,
        isActive: Bool = false,
        statusText: String = "absent",
        flags: [String] = [],
        eflags: [String] = [],
        mtu: Int = 0,
        interfaceIndex: Int = 0,
        macAddress: String = "--",
        ipv6LinkLocal: String = "--",
        linkQualityScore: Int? = nil,
        linkQualityLabel: String = "--",
        stateAvailability: String = "--",
        uplinkEffectiveMbps: Double? = nil,
        uplinkMaxMbps: Double? = nil,
        downlinkEffectiveMbps: Double? = nil,
        downlinkMaxMbps: Double? = nil,
        scheduler: String = "--",
        lowPowerMode: Bool? = nil,
        agents: [InterfaceAgentInfo] = [],
        rxBytes: UInt64 = 0,
        txBytes: UInt64 = 0,
        rxPackets: UInt64 = 0,
        txPackets: UInt64 = 0,
        rxErrors: UInt64 = 0,
        txErrors: UInt64 = 0,
        collisions: UInt64 = 0,
        timestamp: Date = Date()
    ) {
        self.interfaceName = interfaceName
        self.exists = exists
        self.isUp = isUp
        self.isRunning = isRunning
        self.isActive = isActive
        self.statusText = statusText
        self.flags = flags
        self.eflags = eflags
        self.mtu = mtu
        self.interfaceIndex = interfaceIndex
        self.macAddress = macAddress
        self.ipv6LinkLocal = ipv6LinkLocal
        self.linkQualityScore = linkQualityScore
        self.linkQualityLabel = linkQualityLabel
        self.stateAvailability = stateAvailability
        self.uplinkEffectiveMbps = uplinkEffectiveMbps
        self.uplinkMaxMbps = uplinkMaxMbps
        self.downlinkEffectiveMbps = downlinkEffectiveMbps
        self.downlinkMaxMbps = downlinkMaxMbps
        self.scheduler = scheduler
        self.lowPowerMode = lowPowerMode
        self.agents = agents
        self.rxBytes = rxBytes
        self.txBytes = txBytes
        self.rxPackets = rxPackets
        self.txPackets = txPackets
        self.rxErrors = rxErrors
        self.txErrors = txErrors
        self.collisions = collisions
        self.timestamp = timestamp
    }

    public var hasWifip2pdAgent: Bool {
        agents.contains { $0.domain.localizedCaseInsensitiveContains("wifip2p") || $0.type == "AWDL" }
    }
}

public struct ThroughputSample: Identifiable, Codable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let rxBytesPerSec: Double
    public let txBytesPerSec: Double
    public let rxPacketsPerSec: Double
    public let txPacketsPerSec: Double
    public let rxDeltaBytes: UInt64
    public let txDeltaBytes: UInt64
    public let rxDeltaPackets: UInt64
    public let txDeltaPackets: UInt64

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        rxBytesPerSec: Double,
        txBytesPerSec: Double,
        rxPacketsPerSec: Double,
        txPacketsPerSec: Double,
        rxDeltaBytes: UInt64,
        txDeltaBytes: UInt64,
        rxDeltaPackets: UInt64,
        txDeltaPackets: UInt64
    ) {
        self.id = id
        self.timestamp = timestamp
        self.rxBytesPerSec = rxBytesPerSec
        self.txBytesPerSec = txBytesPerSec
        self.rxPacketsPerSec = rxPacketsPerSec
        self.txPacketsPerSec = txPacketsPerSec
        self.rxDeltaBytes = rxDeltaBytes
        self.txDeltaBytes = txDeltaBytes
        self.rxDeltaPackets = rxDeltaPackets
        self.txDeltaPackets = txDeltaPackets
    }
}

public struct WiFiInterfaceSnapshot: Codable, Sendable {
    public var interfaceName: String
    public var poweredOn: Bool
    public var status: String
    public var ssid: String
    public var bssid: String
    public var channelNumber: Int?
    public var channelBand: String
    public var channelWidth: String
    public var phyMode: String
    public var rssi: Int?
    public var noise: Int?
    public var transmitRateMbps: Double?
    public var countryCode: String
    public var macAddress: String
    public var firmwareVersion: String
    public var cardType: String
    public var supportsAirDrop: Bool
    public var supportsAutoUnlock: Bool
    public var supportsWakeOnWireless: Bool
    public var supportedChannelsCount: Int
    public var rxBytes: UInt64
    public var txBytes: UInt64

    public init(
        interfaceName: String = "--",
        poweredOn: Bool = false,
        status: String = "Disconnected",
        ssid: String = "--",
        bssid: String = "--",
        channelNumber: Int? = nil,
        channelBand: String = "--",
        channelWidth: String = "--",
        phyMode: String = "--",
        rssi: Int? = nil,
        noise: Int? = nil,
        transmitRateMbps: Double? = nil,
        countryCode: String = "--",
        macAddress: String = "--",
        firmwareVersion: String = "--",
        cardType: String = "--",
        supportsAirDrop: Bool = false,
        supportsAutoUnlock: Bool = false,
        supportsWakeOnWireless: Bool = false,
        supportedChannelsCount: Int = 0,
        rxBytes: UInt64 = 0,
        txBytes: UInt64 = 0
    ) {
        self.interfaceName = interfaceName
        self.poweredOn = poweredOn
        self.status = status
        self.ssid = ssid
        self.bssid = bssid
        self.channelNumber = channelNumber
        self.channelBand = channelBand
        self.channelWidth = channelWidth
        self.phyMode = phyMode
        self.rssi = rssi
        self.noise = noise
        self.transmitRateMbps = transmitRateMbps
        self.countryCode = countryCode
        self.macAddress = macAddress
        self.firmwareVersion = firmwareVersion
        self.cardType = cardType
        self.supportsAirDrop = supportsAirDrop
        self.supportsAutoUnlock = supportsAutoUnlock
        self.supportsWakeOnWireless = supportsWakeOnWireless
        self.supportedChannelsCount = supportedChannelsCount
        self.rxBytes = rxBytes
        self.txBytes = txBytes
    }

    public var snr: Int? {
        guard let rssi, let noise else { return nil }
        return rssi - noise
    }
}

public struct BluetoothSnapshot: Codable, Sendable {
    public var available: Bool
    public var isPoweredOn: Bool
    public var discoverable: Bool
    public var address: String
    public var chipset: String
    public var transport: String
    public var vendorID: String
    public var productID: String
    public var firmwareVersion: String
    public var supportedServices: [String]
    public var supportsBLE: Bool
    public var supportsAACP: Bool
    public var supportsLEA: Bool
    public var connectedDeviceNames: [String]

    public init(
        available: Bool = false,
        isPoweredOn: Bool = false,
        discoverable: Bool = false,
        address: String = "--",
        chipset: String = "--",
        transport: String = "--",
        vendorID: String = "--",
        productID: String = "--",
        firmwareVersion: String = "--",
        supportedServices: [String] = [],
        supportsBLE: Bool = false,
        supportsAACP: Bool = false,
        supportsLEA: Bool = false,
        connectedDeviceNames: [String] = []
    ) {
        self.available = available
        self.isPoweredOn = isPoweredOn
        self.discoverable = discoverable
        self.address = address
        self.chipset = chipset
        self.transport = transport
        self.vendorID = vendorID
        self.productID = productID
        self.firmwareVersion = firmwareVersion
        self.supportedServices = supportedServices
        self.supportsBLE = supportsBLE
        self.supportsAACP = supportsAACP
        self.supportsLEA = supportsLEA
        self.connectedDeviceNames = connectedDeviceNames
    }
}

public enum NDPReachabilityState: String, Codable, Sendable {
    case reachable = "Reachable"
    case stale = "Stale"
    case delay = "Delay"
    case probe = "Probe"
    case incomplete = "Incomplete"
    case unknown = "Unknown"
}

public struct NDPNeighbor: Identifiable, Codable, Hashable, Sendable {
    public var id: String { "\(interfaceName)|\(ipv6Address)" }
    public let ipv6Address: String
    public let macAddress: String
    public let interfaceName: String
    public let expire: String
    public let state: NDPReachabilityState
    public let flags: String
    public let isSelf: Bool

    public init(
        ipv6Address: String,
        macAddress: String,
        interfaceName: String,
        expire: String,
        state: NDPReachabilityState,
        flags: String,
        isSelf: Bool
    ) {
        self.ipv6Address = ipv6Address
        self.macAddress = macAddress
        self.interfaceName = interfaceName
        self.expire = expire
        self.state = state
        self.flags = flags
        self.isSelf = isSelf
    }
}

public struct ActiveSocketEntry: Identifiable, Codable, Hashable, Sendable {
    public var id: String { "\(proto)|\(localAddress)|\(foreignAddress)|\(state)" }
    public let proto: String
    public let recvQ: Int
    public let sendQ: Int
    public let localAddress: String
    public let foreignAddress: String
    public let state: String

    public init(proto: String, recvQ: Int, sendQ: Int, localAddress: String, foreignAddress: String, state: String) {
        self.proto = proto
        self.recvQ = recvQ
        self.sendQ = sendQ
        self.localAddress = localAddress
        self.foreignAddress = foreignAddress
        self.state = state
    }
}

public struct DiscoveredPeer: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public var name: String
    public var serviceTypes: [String]
    public var interfaces: [String]
    public var discoveredOverAWDL: Bool
    public var endpoints: [String]
    public var txtRecords: [String: String]
    public var firstSeen: Date
    public var lastSeen: Date
    public var isLocalHost: Bool

    public init(
        id: String,
        name: String,
        serviceTypes: [String] = [],
        interfaces: [String] = [],
        discoveredOverAWDL: Bool = false,
        endpoints: [String] = [],
        txtRecords: [String: String] = [:],
        firstSeen: Date = Date(),
        lastSeen: Date = Date(),
        isLocalHost: Bool = false
    ) {
        self.id = id
        self.name = name
        self.serviceTypes = serviceTypes
        self.interfaces = interfaces
        self.discoveredOverAWDL = discoveredOverAWDL
        self.endpoints = endpoints
        self.txtRecords = txtRecords
        self.firstSeen = firstSeen
        self.lastSeen = lastSeen
        self.isLocalHost = isLocalHost
    }
}

public enum LogCategory: String, Codable, CaseIterable, Sendable {
    case airDrop = "AirDrop"
    case awdl = "AWDL"
    case handoff = "Handoff"
    case rapport = "Rapport"
    case wifi = "Wi-Fi"
    case bluetooth = "Bluetooth"
}

public enum LogDirection: String, Codable, Sendable {
    case tx = "TX"
    case rx = "RX"
    case system = "SYS"
}

public enum LogSeverity: String, Codable, Sendable {
    case info = "INFO"
    case debug = "DEBUG"
    case error = "ERROR"
    case fault = "FAULT"
    case activity = "ACT"
}

public struct DaemonLogEntry: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let rawTimestamp: String
    public let process: String
    public let category: LogCategory
    public let direction: LogDirection
    public let severity: LogSeverity
    public let message: String

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        rawTimestamp: String,
        process: String,
        category: LogCategory,
        direction: LogDirection,
        severity: LogSeverity,
        message: String
    ) {
        self.id = id
        self.timestamp = timestamp
        self.rawTimestamp = rawTimestamp
        self.process = process
        self.category = category
        self.direction = direction
        self.severity = severity
        self.message = message
    }
}

public enum ProbeStageStatus: String, Codable, Sendable {
    case pass = "PASS"
    case warn = "WARN"
    case fail = "FAIL"
    case running = "RUNNING"
}

public struct DiagnosticStageResult: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let order: Int
    public let name: String
    public let status: ProbeStageStatus
    public let summary: String
    public let detail: String

    public init(id: String, order: Int, name: String, status: ProbeStageStatus, summary: String, detail: String) {
        self.id = id
        self.order = order
        self.name = name
        self.status = status
        self.summary = summary
        self.detail = detail
    }
}

public struct ProbeReport: Codable, Sendable {
    public let timestamp: Date
    public let durationMs: Int
    public let overallHealthy: Bool
    public let p2pBeaconDiscovered: Bool
    public let txPacketDelta: UInt64
    public let rxPacketDelta: UInt64
    public let txByteDelta: UInt64
    public let rxByteDelta: UInt64
    public let stages: [DiagnosticStageResult]

    public init(
        timestamp: Date = Date(),
        durationMs: Int = 0,
        overallHealthy: Bool = false,
        p2pBeaconDiscovered: Bool = false,
        txPacketDelta: UInt64 = 0,
        rxPacketDelta: UInt64 = 0,
        txByteDelta: UInt64 = 0,
        rxByteDelta: UInt64 = 0,
        stages: [DiagnosticStageResult] = []
    ) {
        self.timestamp = timestamp
        self.durationMs = durationMs
        self.overallHealthy = overallHealthy
        self.p2pBeaconDiscovered = p2pBeaconDiscovered
        self.txPacketDelta = txPacketDelta
        self.rxPacketDelta = rxPacketDelta
        self.txByteDelta = txByteDelta
        self.rxByteDelta = rxByteDelta
        self.stages = stages
    }
}

public struct DaemonHealthStatus: Codable, Sendable {
    public var sharingdRunning: Bool
    public var wifip2pdRunning: Bool
    public var airportdRunning: Bool
    public var rapportdRunning: Bool
    public var bluetoothdRunning: Bool

    public init(
        sharingdRunning: Bool = false,
        wifip2pdRunning: Bool = false,
        airportdRunning: Bool = false,
        rapportdRunning: Bool = false,
        bluetoothdRunning: Bool = false
    ) {
        self.sharingdRunning = sharingdRunning
        self.wifip2pdRunning = wifip2pdRunning
        self.airportdRunning = airportdRunning
        self.rapportdRunning = rapportdRunning
        self.bluetoothdRunning = bluetoothdRunning
    }
}
