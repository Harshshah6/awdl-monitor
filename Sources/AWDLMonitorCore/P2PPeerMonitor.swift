import Foundation
import Network

public final class P2PPeerMonitor {
    public static let monitoredServices: [String] = [
        "_airdrop._tcp",
        "_companion-link._tcp",
        "_rdlink._tcp",
        "_airplay._tcp",
        "_raop._tcp"
    ]

    private var browsers: [String: NWBrowser] = [:]
    private var testBeaconListener: NWListener?
    private let queue = DispatchQueue(label: "com.awdlmonitor.p2p", qos: .userInitiated)
    private var peersByKey: [String: DiscoveredPeer] = [:]
    private let localHostName: String

    public init() {
        let host = Host.current().localizedName ?? ProcessInfo.processInfo.hostName
        self.localHostName = host
    }

    deinit {
        stopBrowsing()
        stopTestBeacon()
    }

    public func startBrowsing(onUpdate: @escaping @Sendable ([DiscoveredPeer]) -> Void) {
        stopBrowsing()
        queue.async { [weak self] in
            guard let self else { return }
            for serviceType in Self.monitoredServices {
                let params = NWParameters()
                params.includePeerToPeer = true
                let browser = NWBrowser(for: .bonjour(type: serviceType, domain: "local."), using: params)

                browser.browseResultsChangedHandler = { [weak self] results, _ in
                    self?.handleResults(results, serviceType: serviceType, onUpdate: onUpdate)
                }

                browser.stateUpdateHandler = { state in
                    if case .failed = state {
                        browser.cancel()
                    }
                }

                browser.start(queue: self.queue)
                self.browsers[serviceType] = browser
            }
        }
    }

    public func stopBrowsing() {
        queue.async { [weak self] in
            guard let self else { return }
            for browser in self.browsers.values {
                browser.cancel()
            }
            self.browsers.removeAll()
        }
    }

    public func clearPeers(onUpdate: @escaping @Sendable ([DiscoveredPeer]) -> Void) {
        queue.async { [weak self] in
            self?.peersByKey.removeAll()
            onUpdate([])
        }
    }

    public func startTestBeacon(name: String? = nil) -> Bool {
        stopTestBeacon()
        let beaconName = name ?? "AWDLProbe-\(localHostName)"
        let params = NWParameters.tcp
        params.includePeerToPeer = true
        guard let listener = try? NWListener(using: params) else {
            return false
        }
        listener.service = NWListener.Service(name: beaconName, type: "_awdlmon._tcp", domain: "local.")
        listener.newConnectionHandler = { conn in
            conn.cancel()
        }
        listener.start(queue: queue)
        testBeaconListener = listener
        return true
    }

    public func stopTestBeacon() {
        queue.async { [weak self] in
            self?.testBeaconListener?.cancel()
            self?.testBeaconListener = nil
        }
    }

    private func handleResults(
        _ results: Set<NWBrowser.Result>,
        serviceType: String,
        onUpdate: @escaping @Sendable ([DiscoveredPeer]) -> Void
    ) {
        let now = Date()

        // Remove stale entries for this serviceType that disappeared, or merge fresh ones
        var seenIDsForService = Set<String>()

        for result in results {
            guard case let .service(name, type, domain, interface) = result.endpoint else { continue }
            let peerID = name.lowercased()
            seenIDsForService.insert(peerID)

            var peer = peersByKey[peerID] ?? DiscoveredPeer(
                id: peerID,
                name: name,
                firstSeen: now,
                lastSeen: now,
                isLocalHost: name.caseInsensitiveCompare(localHostName) == .orderedSame
            )

            peer.name = name
            peer.lastSeen = now
            if !peer.serviceTypes.contains(type) {
                peer.serviceTypes.append(type)
            }

            var ifNames = Set(peer.interfaces)
            for iface in result.interfaces {
                ifNames.insert(iface.name)
                if iface.name.hasPrefix("awdl") || iface.name.hasPrefix("llw") {
                    peer.discoveredOverAWDL = true
                }
            }
            if let iface = interface {
                ifNames.insert(iface.name)
                if iface.name.hasPrefix("awdl") || iface.name.hasPrefix("llw") {
                    peer.discoveredOverAWDL = true
                }
            }
            peer.interfaces = Array(ifNames).sorted()

            let endpointDesc = "\(name).\(type)\(domain)"
            if !peer.endpoints.contains(endpointDesc) {
                peer.endpoints.append(endpointDesc)
            }

            if case let .bonjour(txt) = result.metadata {
                for key in txt.dictionary.keys {
                    if let val = txt.dictionary[key] {
                        peer.txtRecords[key] = val
                    }
                }
            }

            peersByKey[peerID] = peer
        }

        // Remove this serviceType from peers no longer present in this browse snapshot
        for (key, var peer) in peersByKey {
            if peer.serviceTypes.contains(serviceType) && !seenIDsForService.contains(key) {
                peer.serviceTypes.removeAll { $0 == serviceType }
                if peer.serviceTypes.isEmpty {
                    peersByKey.removeValue(forKey: key)
                } else {
                    peersByKey[key] = peer
                }
            }
        }

        let sorted = peersByKey.values.sorted { lhs, rhs in
            if lhs.discoveredOverAWDL != rhs.discoveredOverAWDL {
                return lhs.discoveredOverAWDL && !rhs.discoveredOverAWDL
            }
            if lhs.isLocalHost != rhs.isLocalHost {
                return !lhs.isLocalHost && rhs.isLocalHost
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
        onUpdate(sorted)
    }

    /// Runs an active 8-stage AWDL & AirDrop verification probe, including real P2P mDNS loopback/tx verification.
    public func runDiagnosticProbe(
        telemetryReader: InterfaceTelemetryReader,
        hardware: HackintoshHardwareReport,
        wifi: WiFiInterfaceSnapshot,
        bluetooth: BluetoothSnapshot,
        daemons: DaemonHealthStatus,
        ndpNeighbors: [NDPNeighbor],
        discoveredPeers: [DiscoveredPeer]
    ) async -> ProbeReport {
        let start = Date()
        let beforeCounters = telemetryReader.readAllInterfaceCounters()["awdl0"]
        let awdl = await telemetryReader.fetchAWDLSnapshot(interfaceName: "awdl0")

        // Stage 7: Active P2P Bonjour advertisement + browse over includePeerToPeer
        let p2pMatched = await runActiveP2PBrowseTest(timeoutSeconds: 2.2)

        let afterCounters = telemetryReader.readAllInterfaceCounters()["awdl0"]
        let txPktDelta = (afterCounters?.txPackets ?? 0) >= (beforeCounters?.txPackets ?? 0)
            ? (afterCounters?.txPackets ?? 0) - (beforeCounters?.txPackets ?? 0) : 0
        let rxPktDelta = (afterCounters?.rxPackets ?? 0) >= (beforeCounters?.rxPackets ?? 0)
            ? (afterCounters?.rxPackets ?? 0) - (beforeCounters?.rxPackets ?? 0) : 0
        let txByteDelta = (afterCounters?.txBytes ?? 0) >= (beforeCounters?.txBytes ?? 0)
            ? (afterCounters?.txBytes ?? 0) - (beforeCounters?.txBytes ?? 0) : 0
        let rxByteDelta = (afterCounters?.rxBytes ?? 0) >= (beforeCounters?.rxBytes ?? 0)
            ? (afterCounters?.rxBytes ?? 0) - (beforeCounters?.rxBytes ?? 0) : 0

        var stages: [DiagnosticStageResult] = []

        // 1. Hardware & Kext
        let drvStatus: ProbeStageStatus = switch hardware.compatibilityVerdict {
        case .fullNative, .patchedSupported: .pass
        case .partialOrExperimental: .warn
        case .unsupportedDriver, .missingWiFi: .fail
        }
        stages.append(DiagnosticStageResult(
            id: "hw",
            order: 1,
            name: "Chipset & Wireless Kext",
            status: drvStatus,
            summary: "\(hardware.wifiVendor.rawValue) · \(hardware.driverStack.rawValue)",
            detail: "\(hardware.wifiChipName) (\(hardware.wifiVendorID):\(hardware.wifiDeviceID)) on \(hardware.wifiBusType)"
        ))

        // 2. Infrastructure Wi-Fi
        let wifiStatus: ProbeStageStatus = (wifi.poweredOn && wifi.countryCode != "--") ? .pass : (wifi.poweredOn ? .warn : .fail)
        stages.append(DiagnosticStageResult(
            id: "wifi",
            order: 2,
            name: "Wi-Fi Radio & Country Code",
            status: wifiStatus,
            summary: wifi.poweredOn ? "\(wifi.interfaceName) · \(wifi.phyMode) · Ch \(wifi.channelNumber.map(String.init) ?? "--") · CC \(wifi.countryCode)" : "Wi-Fi Powered Off",
            detail: wifi.poweredOn ? "RSSI \(wifi.rssi.map { "\($0) dBm" } ?? "--"), TX \(wifi.transmitRateMbps.map { String(format: "%.0f Mbps", $0) } ?? "--")" : "Enable Wi-Fi to allow AWDL channel scheduling."
        ))

        // 3. Bluetooth & BLE
        let btStatus: ProbeStageStatus = (bluetooth.isPoweredOn && bluetooth.supportsBLE) ? .pass : (bluetooth.isPoweredOn ? .warn : .fail)
        stages.append(DiagnosticStageResult(
            id: "bt",
            order: 3,
            name: "Bluetooth & BLE Discovery",
            status: btStatus,
            summary: bluetooth.isPoweredOn ? "\(bluetooth.chipset) · BLE \(bluetooth.supportsBLE ? "Ready" : "Missing")" : "Bluetooth Off / Unavailable",
            detail: "Services: \(bluetooth.supportedServices.isEmpty ? "None" : bluetooth.supportedServices.joined(separator: ", "))"
        ))

        // 4. awdl0 Interface
        let awdlStatus: ProbeStageStatus = (awdl.exists && awdl.isUp && awdl.isActive) ? .pass : (awdl.exists ? .warn : .fail)
        stages.append(DiagnosticStageResult(
            id: "awdl0",
            order: 4,
            name: "awdl0 Virtual Interface",
            status: awdlStatus,
            summary: awdl.exists ? "\(awdl.statusText.uppercased()) · MTU \(awdl.mtu) · \(awdl.macAddress)" : "awdl0 Not Present",
            detail: awdl.exists ? "Flags: \(awdl.flags.joined(separator: ", ")) | IPv6: \(awdl.ipv6LinkLocal)" : "Driver did not register IO80211P2PInterface."
        ))

        // 5. wifip2pd & Skywalk
        let p2pdStatus: ProbeStageStatus = (daemons.wifip2pdRunning && awdl.hasWifip2pdAgent) ? .pass : (daemons.wifip2pdRunning ? .warn : .fail)
        let qualityText = awdl.linkQualityScore.map { "\($0)/100" } ?? "--"
        stages.append(DiagnosticStageResult(
            id: "wifip2pd",
            order: 5,
            name: "wifip2pd & Skywalk Agents",
            status: p2pdStatus,
            summary: awdl.hasWifip2pdAgent ? "Agent Attached · Quality \(qualityText)" : "wifip2pd Agent Missing",
            detail: "Agents: \(awdl.agents.map { "\($0.domain):\($0.type)" }.joined(separator: ", "))"
        ))

        // 6. AirDrop / Continuity Daemons
        let offMode = hardware.airDropDiscoverableMode.localizedCaseInsensitiveContains("Off")
        let daemonStatus: ProbeStageStatus = (daemons.sharingdRunning && daemons.rapportdRunning && !offMode) ? .pass : ((daemons.sharingdRunning) ? .warn : .fail)
        stages.append(DiagnosticStageResult(
            id: "daemons",
            order: 6,
            name: "sharingd & AirDrop State",
            status: daemonStatus,
            summary: "sharingd \(daemons.sharingdRunning ? "Running" : "Stopped") · Mode: \(hardware.airDropDiscoverableMode)",
            detail: "rapportd: \(daemons.rapportdRunning ? "Up" : "Down"), airportd: \(daemons.airportdRunning ? "Up" : "Down"), bluetoothd: \(daemons.bluetoothdRunning ? "Up" : "Down")"
        ))

        // 7. Active P2P mDNS Probe
        let p2pStatus: ProbeStageStatus
        if p2pMatched && awdl.exists && awdl.isActive {
            p2pStatus = .pass
        } else if p2pMatched || txPktDelta > 0 {
            p2pStatus = .warn
        } else {
            p2pStatus = .fail
        }
        stages.append(DiagnosticStageResult(
            id: "p2p-probe",
            order: 7,
            name: "P2P mDNS Self-Test & TX/RX",
            status: p2pStatus,
            summary: p2pMatched ? "P2P Service Loopback OK · ΔTX \(txPktDelta)p / ΔRX \(rxPktDelta)p" : "P2P Loopback Timed Out",
            detail: "Advertised & browsed transient _awdlmon._tcp with includePeerToPeer=true. awdl0 ΔTX \(txByteDelta) B, ΔRX \(rxByteDelta) B."
        ))

        // 8. Remote Peers & NDP
        let remoteNDP = ndpNeighbors.filter { !$0.isSelf }
        let remotePeers = discoveredPeers.filter { !$0.isLocalHost }
        let awdlPeers = remotePeers.filter { $0.discoveredOverAWDL }
        let peerStatus: ProbeStageStatus = (!remoteNDP.isEmpty || !awdlPeers.isEmpty) ? .pass : (!remotePeers.isEmpty ? .warn : .warn)
        stages.append(DiagnosticStageResult(
            id: "peers",
            order: 8,
            name: "Peer Discovery & NDP Neighbors",
            status: peerStatus,
            summary: "\(remoteNDP.count) AWDL NDP neighbor(s) · \(remotePeers.count) peer(s) (\(awdlPeers.count) on awdl0)",
            detail: remoteNDP.isEmpty
                ? "No remote AWDL link-local neighbors cached yet. Open AirDrop on a nearby Apple device to observe handshake."
                : "Neighbors: " + remoteNDP.map { "\($0.ipv6Address) (\($0.macAddress), \($0.state.rawValue))" }.joined(separator: "; ")
        ))

        let durationMs = Int(Date().timeIntervalSince(start) * 1000)
        let criticalFailures = stages.prefix(7).filter { $0.status == .fail }
        return ProbeReport(
            timestamp: Date(),
            durationMs: durationMs,
            overallHealthy: criticalFailures.isEmpty,
            p2pBeaconDiscovered: p2pMatched,
            txPacketDelta: txPktDelta,
            rxPacketDelta: rxPktDelta,
            txByteDelta: txByteDelta,
            rxByteDelta: rxByteDelta,
            stages: stages
        )
    }

    private func runActiveP2PBrowseTest(timeoutSeconds: TimeInterval) async -> Bool {
        let token = "AWDLProbe-\(Int.random(in: 1000...9999))"
        let params = NWParameters.tcp
        params.includePeerToPeer = true

        guard let listener = try? NWListener(using: params) else {
            return false
        }
        listener.service = NWListener.Service(name: token, type: "_awdlmon._tcp", domain: "local.")
        listener.newConnectionHandler = { $0.cancel() }

        let browseParams = NWParameters()
        browseParams.includePeerToPeer = true
        let browser = NWBrowser(for: .bonjour(type: "_awdlmon._tcp", domain: "local."), using: browseParams)

        final class ProbeState: @unchecked Sendable {
            let lock = NSLock()
            var finished = false
        }
        let state = ProbeState()

        return await withCheckedContinuation { continuation in
            let probeQueue = DispatchQueue(label: "com.awdlmonitor.probe")

            @Sendable func complete(_ matched: Bool) {
                state.lock.lock()
                defer { state.lock.unlock() }
                guard !state.finished else { return }
                state.finished = true
                browser.cancel()
                listener.cancel()
                continuation.resume(returning: matched)
            }

            browser.browseResultsChangedHandler = { results, _ in
                for r in results {
                    if case let .service(name, _, _, _) = r.endpoint, name == token {
                        complete(true)
                        return
                    }
                }
            }

            listener.start(queue: probeQueue)
            browser.start(queue: probeQueue)

            probeQueue.asyncAfter(deadline: .now() + timeoutSeconds) {
                complete(false)
            }
        }
    }

    public func ping6Neighbor(ipv6Address: String, interfaceName: String = "awdl0") async -> String {
        let cleanIP = ipv6Address.split(separator: "%").first.map(String.init) ?? ipv6Address
        let res = await ShellRunner.run("/sbin/ping6", arguments: ["-c", "3", "-i", "0.5", "-I", interfaceName, cleanIP], timeout: 5.0)
        let combined = (res.stdout + "\n" + res.stderr).trimmingCharacters(in: .whitespacesAndNewlines)
        return combined.isEmpty ? "No response from \(cleanIP) on \(interfaceName)" : combined
    }
}
