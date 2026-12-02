import Combine
import Foundation

@MainActor
public final class AWDLMonitorCoordinator: ObservableObject {
    @Published public private(set) var awdlSnapshot = AWDLInterfaceSnapshot(interfaceName: "awdl0")
    @Published public private(set) var llwSnapshot = AWDLInterfaceSnapshot(interfaceName: "llw0")
    @Published public private(set) var wifiSnapshot = WiFiInterfaceSnapshot()
    @Published public private(set) var bluetoothSnapshot = BluetoothSnapshot()
    @Published public private(set) var hardwareReport = HackintoshHardwareReport()
    @Published public private(set) var daemons = DaemonHealthStatus()
    @Published public private(set) var ndpNeighbors: [NDPNeighbor] = []
    @Published public private(set) var activeSockets: [ActiveSocketEntry] = []
    @Published public private(set) var discoveredPeers: [DiscoveredPeer] = []
    @Published public private(set) var throughputHistory: [ThroughputSample] = []
    @Published public private(set) var logEntries: [DaemonLogEntry] = []
    @Published public private(set) var lastProbeReport: ProbeReport?

    @Published public var isMonitoring = false
    @Published public var isLogStreaming = true
    @Published public var isProbeRunning = false
    @Published public var isTestBeaconActive = false
    @Published public var lastPingOutput: String?
    @Published public var isPinging = false
    @Published public var isRunningRecovery = false
    @Published public var recoveryHistory: [RecoveryActionResult] = []
    @Published public var isRemoteServerEnabled = false
    @Published public private(set) var remoteServerRunning = false
    @Published public private(set) var remoteServerPort: UInt16 = 8789
    @Published public private(set) var remoteServerURLs: [String] = []
    @Published public private(set) var remoteServerError: String?

    private let telemetryReader = InterfaceTelemetryReader()
    private let hardwareDetector = HackintoshHardwareDetector()
    private let peerMonitor = P2PPeerMonitor()
    private let logStreamer = DaemonLogStreamer()
    private let recoveryManager = AWDLRecoveryManager()
    private var remoteServer: RemoteTelemetryServer?

    private var cachedProfilerInfo: SystemProfilerWirelessInfo?
    private var lastCounterSample: (timestamp: Date, rxBytes: UInt64, txBytes: UInt64, rxPackets: UInt64, txPackets: UInt64)?
    private var fastSampleTask: Task<Void, Never>?
    private var slowRefreshTask: Task<Void, Never>?
    private var profilerRefreshTask: Task<Void, Never>?

    private let maxSamples = 90 // 45 seconds @ 500ms
    private let maxLogEntries = 500

    public init() {}

    public func start() {
        guard !isMonitoring else { return }
        isMonitoring = true

        peerMonitor.startBrowsing { [weak self] peers in
            Task { @MainActor in
                self?.discoveredPeers = peers
            }
        }

        if isLogStreaming {
            startLogStream()
        }

        // Fast 500ms counter loop (in-process getifaddrs)
        fastSampleTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.sampleFastTelemetry()
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
        }

        // Medium 2.5s ifconfig -v / NDP / netstat / daemon refresh
        slowRefreshTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refreshInterfaceDetails()
                try? await Task.sleep(nanoseconds: 2_500_000_000)
            }
        }

        // Slow 20s system_profiler + hardware kext refresh (with instant 0.15s BT warmup first)
        profilerRefreshTask = Task { [weak self] in
            await self?.warmupBluetoothQuickly()
            await self?.refreshHardwareAndProfiler()
            await self?.loadInitialLogHistory()
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 20_000_000_000)
                await self?.refreshHardwareAndProfiler()
            }
        }
    }

    public func stop() {
        isMonitoring = false
        fastSampleTask?.cancel()
        slowRefreshTask?.cancel()
        profilerRefreshTask?.cancel()
        fastSampleTask = nil
        slowRefreshTask = nil
        profilerRefreshTask = nil
        peerMonitor.stopBrowsing()
        peerMonitor.stopTestBeacon()
        isTestBeaconActive = false
        logStreamer.stop()
        setRemoteServerEnabled(false)
    }

    public func toggleLogStreaming() {
        isLogStreaming.toggle()
        if isLogStreaming {
            startLogStream()
        } else {
            logStreamer.stop()
        }
    }

    public func clearLogs() {
        logEntries.removeAll()
    }

    public func toggleTestBeacon() {
        if isTestBeaconActive {
            peerMonitor.stopTestBeacon()
            isTestBeaconActive = false
        } else {
            isTestBeaconActive = peerMonitor.startTestBeacon()
        }
    }

    public func rescanPeers() {
        peerMonitor.clearPeers { [weak self] peers in
            Task { @MainActor in
                self?.discoveredPeers = peers
            }
        }
        peerMonitor.startBrowsing { [weak self] peers in
            Task { @MainActor in
                self?.discoveredPeers = peers
            }
        }
    }

    public func runDiagnosticProbe() async {
        guard !isProbeRunning else { return }
        isProbeRunning = true
        defer { isProbeRunning = false }

        await refreshInterfaceDetails()
        await refreshHardwareAndProfiler()

        let report = await peerMonitor.runDiagnosticProbe(
            telemetryReader: telemetryReader,
            hardware: hardwareReport,
            wifi: wifiSnapshot,
            bluetooth: bluetoothSnapshot,
            daemons: daemons,
            ndpNeighbors: ndpNeighbors,
            discoveredPeers: discoveredPeers
        )
        lastProbeReport = report
    }

    public func pingNeighbor(_ neighbor: NDPNeighbor) async {
        isPinging = true
        defer { isPinging = false }
        lastPingOutput = await peerMonitor.ping6Neighbor(ipv6Address: neighbor.ipv6Address, interfaceName: neighbor.interfaceName)
    }

    public func runRecoveryAction(_ action: RecoveryActionKind) async {
        guard !isRunningRecovery else { return }
        isRunningRecovery = true
        defer { isRunningRecovery = false }

        let result = await recoveryManager.execute(action, wifiInterface: wifiSnapshot.interfaceName)
        recoveryHistory.insert(result, at: 0)
        if recoveryHistory.count > 25 {
            recoveryHistory.removeLast(recoveryHistory.count - 25)
        }

        try? await Task.sleep(nanoseconds: 700_000_000)
        await refreshInterfaceDetails()
        await refreshHardwareAndProfiler()
        rescanPeers()
    }

    public func setRemoteServerEnabled(_ enabled: Bool, port: UInt16 = 8789) {
        isRemoteServerEnabled = enabled
        if !enabled {
            remoteServer?.stop()
            remoteServer = nil
            remoteServerRunning = false
            remoteServerURLs = []
            remoteServerError = nil
            return
        }

        let server = RemoteTelemetryServer(
            snapshotProvider: { [weak self] in
                await MainActor.run { [weak self] in
                    guard let strongSelf = self else {
                        return RemoteEndpointPayload(
                            generatedAt: Date(),
                            hostName: Host.current().localizedName ?? "unknown",
                            hardware: HackintoshHardwareReport(),
                            awdl: AWDLInterfaceSnapshot(),
                            llw: AWDLInterfaceSnapshot(interfaceName: "llw0"),
                            wifi: WiFiInterfaceSnapshot(),
                            bluetooth: BluetoothSnapshot(),
                            daemons: DaemonHealthStatus(),
                            ndpNeighbors: [],
                            activeSockets: [],
                            discoveredPeers: [],
                            lastProbe: nil,
                            recentLogs: []
                        )
                    }
                    return RemoteEndpointPayload(
                        generatedAt: Date(),
                        hostName: Host.current().localizedName ?? ProcessInfo.processInfo.hostName,
                        hardware: strongSelf.hardwareReport,
                        awdl: strongSelf.awdlSnapshot,
                        llw: strongSelf.llwSnapshot,
                        wifi: strongSelf.wifiSnapshot,
                        bluetooth: strongSelf.bluetoothSnapshot,
                        daemons: strongSelf.daemons,
                        ndpNeighbors: strongSelf.ndpNeighbors,
                        activeSockets: strongSelf.activeSockets,
                        discoveredPeers: strongSelf.discoveredPeers,
                        lastProbe: strongSelf.lastProbeReport,
                        recentLogs: Array(strongSelf.logEntries.suffix(150))
                    )
                }
            },
            markdownProvider: { [weak self] in
                await MainActor.run { [weak self] in
                    self?.exportDiagnosticMarkdown() ?? ""
                }
            },
            probeRunner: { [weak self] in
                guard let self else { return nil }
                await self.runDiagnosticProbe()
                return await MainActor.run { [weak self] in self?.lastProbeReport }
            }
        )

        self.remoteServer = server
        server.start(port: port) { [weak self] running, actualPort, error in
            Task { @MainActor in
                guard let self else { return }
                self.remoteServerRunning = running
                self.remoteServerPort = actualPort
                self.remoteServerError = error
                if running {
                    let ips = RemoteTelemetryServer.localLANIPv4Addresses()
                    self.remoteServerURLs = ips.map { "http://\($0):\(actualPort)" }
                } else {
                    self.remoteServerURLs = []
                }
            }
        }
    }

    public func exportDiagnosticMarkdown() -> String {
        var lines: [String] = []
        let formatter = ISO8601DateFormatter()
        lines.append("# AWDL & AirDrop Diagnostic Report")
        lines.append("Generated: \(formatter.string(from: Date()))")
        lines.append("")
        lines.append("## Platform & Hardware")
        lines.append("- SMBIOS: `\(hardwareReport.smbiosModel)` | macOS `\(hardwareReport.macOSVersion)` (`\(hardwareReport.macOSBuild)`)")
        lines.append("- Wi-Fi Chip: \(hardwareReport.wifiChipName) (`\(hardwareReport.wifiVendorID):\(hardwareReport.wifiDeviceID)` via `\(hardwareReport.wifiBusType)`)")
        lines.append("- Driver Stack: \(hardwareReport.driverStack.rawValue)")
        lines.append("- Compatibility Verdict: **\(hardwareReport.compatibilityVerdict.rawValue)**")
        lines.append("- AirDrop DiscoverableMode: `\(hardwareReport.airDropDiscoverableMode)`")
        lines.append("")
        lines.append("## awdl0 Status")
        lines.append("- Exists: \(awdlSnapshot.exists) | Up: \(awdlSnapshot.isUp) | Active: \(awdlSnapshot.isActive) (\(awdlSnapshot.statusText))")
        lines.append("- MAC: `\(awdlSnapshot.macAddress)` | IPv6: `\(awdlSnapshot.ipv6LinkLocal)` | MTU: \(awdlSnapshot.mtu)")
        lines.append("- Link Quality: \(awdlSnapshot.linkQualityLabel) | Uplink: \(awdlSnapshot.uplinkEffectiveMbps.map { String(format: "%.1f", $0) } ?? "--") Mbps | Downlink: \(awdlSnapshot.downlinkEffectiveMbps.map { String(format: "%.1f", $0) } ?? "--") Mbps")
        lines.append("- Counters: TX \(awdlSnapshot.txPackets) pkts (\(awdlSnapshot.txBytes) B), RX \(awdlSnapshot.rxPackets) pkts (\(awdlSnapshot.rxBytes) B), Errors TX:\(awdlSnapshot.txErrors) RX:\(awdlSnapshot.rxErrors)")
        lines.append("")
        lines.append("## Wi-Fi & Bluetooth")
        lines.append("- Wi-Fi (`\(wifiSnapshot.interfaceName)`): \(wifiSnapshot.status) | PHY: \(wifiSnapshot.phyMode) | Ch: \(wifiSnapshot.channelNumber.map(String.init) ?? "--") (\(wifiSnapshot.channelBand) \(wifiSnapshot.channelWidth)) | CC: \(wifiSnapshot.countryCode) | RSSI: \(wifiSnapshot.rssi.map { "\($0) dBm" } ?? "--")")
        lines.append("- Bluetooth: \(bluetoothSnapshot.isPoweredOn ? "ON" : "OFF") | Chipset: \(bluetoothSnapshot.chipset) | BLE: \(bluetoothSnapshot.supportsBLE) | Services: \(bluetoothSnapshot.supportedServices.joined(separator: " "))")
        lines.append("")
        if let probe = lastProbeReport {
            lines.append("## Last Active AWDL Probe (\(probe.durationMs) ms)")
            for stage in probe.stages {
                lines.append("- [\(stage.status.rawValue)] \(stage.order). \(stage.name): \(stage.summary)")
            }
            lines.append("")
        }
        lines.append("## NDP Neighbors on awdl0/llw0 (\(ndpNeighbors.count))")
        for n in ndpNeighbors {
            lines.append("- `\(n.ipv6Address)` | `\(n.macAddress)` | \(n.interfaceName) | \(n.state.rawValue) \(n.isSelf ? "(self)" : "")")
        }
        lines.append("")
        lines.append("## Discovered P2P / AirDrop Peers (\(discoveredPeers.count))")
        for p in discoveredPeers {
            lines.append("- **\(p.name)** | AWDL: \(p.discoveredOverAWDL) | Services: \(p.serviceTypes.joined(separator: ", ")) | Ifaces: \(p.interfaces.joined(separator: ", "))")
        }
        lines.append("")
        lines.append("## Loaded Wireless/BT Kexts (\(hardwareReport.loadedKexts.count))")
        for k in hardwareReport.loadedKexts {
            lines.append("- `\(k.bundleID)` (\(k.version))")
        }
        return lines.joined(separator: "\n")
    }

    public func exportDiagnosticJSON() -> String {
        struct Bundle: Codable {
            let generatedAt: Date
            let hardware: HackintoshHardwareReport
            let awdl: AWDLInterfaceSnapshot
            let llw: AWDLInterfaceSnapshot
            let wifi: WiFiInterfaceSnapshot
            let bluetooth: BluetoothSnapshot
            let daemons: DaemonHealthStatus
            let ndpNeighbors: [NDPNeighbor]
            let discoveredPeers: [DiscoveredPeer]
            let lastProbe: ProbeReport?
        }
        let payload = Bundle(
            generatedAt: Date(),
            hardware: hardwareReport,
            awdl: awdlSnapshot,
            llw: llwSnapshot,
            wifi: wifiSnapshot,
            bluetooth: bluetoothSnapshot,
            daemons: daemons,
            ndpNeighbors: ndpNeighbors,
            discoveredPeers: discoveredPeers,
            lastProbe: lastProbeReport
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(payload),
              let str = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return str
    }

    private func startLogStream() {
        logStreamer.start { [weak self] newEntries in
            Task { @MainActor in
                guard let self, self.isLogStreaming else { return }
                self.logEntries.append(contentsOf: newEntries)
                if self.logEntries.count > self.maxLogEntries {
                    self.logEntries.removeFirst(self.logEntries.count - self.maxLogEntries)
                }
            }
        }
    }

    private func loadInitialLogHistory() async {
        let initial = await logStreamer.fetchRecentHistory(minutes: 2)
        if !initial.isEmpty && logEntries.isEmpty {
            logEntries = Array(initial.suffix(maxLogEntries))
        }
    }

    private func sampleFastTelemetry() {
        let counters = telemetryReader.readAllInterfaceCounters()
        let now = Date()

        let awdlCounter = counters["awdl0"]
        let rxB = awdlCounter?.rxBytes ?? 0
        let txB = awdlCounter?.txBytes ?? 0
        let rxP = awdlCounter?.rxPackets ?? 0
        let txP = awdlCounter?.txPackets ?? 0

        if let prev = lastCounterSample {
            let dt = max(0.05, now.timeIntervalSince(prev.timestamp))
            let dRxB = rxB >= prev.rxBytes ? rxB - prev.rxBytes : 0
            let dTxB = txB >= prev.txBytes ? txB - prev.txBytes : 0
            let dRxP = rxP >= prev.rxPackets ? rxP - prev.rxPackets : 0
            let dTxP = txP >= prev.txPackets ? txP - prev.txPackets : 0

            let sample = ThroughputSample(
                timestamp: now,
                rxBytesPerSec: Double(dRxB) / dt,
                txBytesPerSec: Double(dTxB) / dt,
                rxPacketsPerSec: Double(dRxP) / dt,
                txPacketsPerSec: Double(dTxP) / dt,
                rxDeltaBytes: dRxB,
                txDeltaBytes: dTxB,
                rxDeltaPackets: dRxP,
                txDeltaPackets: dTxP
            )
            throughputHistory.append(sample)
            if throughputHistory.count > maxSamples {
                throughputHistory.removeFirst(throughputHistory.count - maxSamples)
            }
        }
        lastCounterSample = (now, rxB, txB, rxP, txP)

        if let c = awdlCounter {
            awdlSnapshot.exists = true
            awdlSnapshot.rxBytes = c.rxBytes
            awdlSnapshot.txBytes = c.txBytes
            awdlSnapshot.rxPackets = c.rxPackets
            awdlSnapshot.txPackets = c.txPackets
            awdlSnapshot.rxErrors = c.rxErrors
            awdlSnapshot.txErrors = c.txErrors
            awdlSnapshot.collisions = c.collisions
        }
    }

    private func refreshInterfaceDetails() async {
        let counters = telemetryReader.readAllInterfaceCounters()
        wifiSnapshot = telemetryReader.readWiFiSnapshot(counters: counters, cachedProfilerInfo: cachedProfilerInfo)
        let reader = telemetryReader
        let awdlTask = Task.detached { await reader.fetchAWDLSnapshot(interfaceName: "awdl0", counters: counters) }
        let llwTask = Task.detached { await reader.fetchAWDLSnapshot(interfaceName: "llw0", counters: counters) }
        let daemonTask = Task.detached { await reader.fetchDaemonHealth() }
        let socketsTask = Task.detached { await reader.fetchAWDLSockets() }

        let awdl = await awdlTask.value
        let llw = await llwTask.value
        let daemonStatus = await daemonTask.value
        let sockets = await socketsTask.value
        var localMACs: Set<String> = []
        if awdl.macAddress != "--" { localMACs.insert(awdl.macAddress) }
        if llw.macAddress != "--" { localMACs.insert(llw.macAddress) }
        if wifiSnapshot.macAddress != "--" { localMACs.insert(wifiSnapshot.macAddress) }

        let neighbors = await telemetryReader.fetchNDPNeighbors(interfaces: ["awdl0", "llw0"], localMACs: localMACs)

        awdlSnapshot = awdl
        llwSnapshot = llw
        daemons = daemonStatus
        activeSockets = sockets
        ndpNeighbors = neighbors
    }

    private func warmupBluetoothQuickly() async {
        if let btInfo = await telemetryReader.fetchBluetoothProfilerOnly() {
            var info = cachedProfilerInfo ?? SystemProfilerWirelessInfo()
            info.bluetooth = btInfo
            cachedProfilerInfo = info
            bluetoothSnapshot = telemetryReader.readBluetoothSnapshot(cachedProfilerInfo: info)
        }
    }

    private func refreshHardwareAndProfiler() async {
        let prof = await telemetryReader.fetchSystemProfilerInfo()
        cachedProfilerInfo = prof
        let counters = telemetryReader.readAllInterfaceCounters()
        let wifi = telemetryReader.readWiFiSnapshot(counters: counters, cachedProfilerInfo: prof)
        let bt = telemetryReader.readBluetoothSnapshot(cachedProfilerInfo: prof)
        wifiSnapshot = wifi
        bluetoothSnapshot = bt

        let hw = await hardwareDetector.detect(
            wifiSnapshot: wifi,
            awdlSnapshot: awdlSnapshot,
            bluetoothSnapshot: bt
        )
        hardwareReport = hw
    }
}
