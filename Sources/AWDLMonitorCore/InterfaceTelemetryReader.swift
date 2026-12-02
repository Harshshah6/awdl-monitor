import CoreWLAN
import Darwin
import Foundation
import IOBluetooth

public struct InterfaceCounters: Sendable {
    public let name: String
    public let index: Int
    public let rxBytes: UInt64
    public let txBytes: UInt64
    public let rxPackets: UInt64
    public let txPackets: UInt64
    public let rxErrors: UInt64
    public let txErrors: UInt64
    public let collisions: UInt64
    public let mtu: Int
    public let flags: UInt32
    public let macAddress: String
    public let ipv6LinkLocal: String
}

public final class InterfaceTelemetryReader {
    public init() {}

    /// Fast in-process BSD `getifaddrs` reader for live TX/RX byte and packet counters.
    public func readAllInterfaceCounters() -> [String: InterfaceCounters] {
        var ifaddrsPtr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddrsPtr) == 0, let first = ifaddrsPtr else {
            return [:]
        }
        defer { freeifaddrs(first) }

        var macByName: [String: String] = [:]
        var ipv6ByName: [String: String] = [:]
        var statsByName: [String: (index: Int, rxB: UInt64, txB: UInt64, rxP: UInt64, txP: UInt64, rxE: UInt64, txE: UInt64, coll: UInt64, mtu: Int, flags: UInt32)] = [:]

        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let current = cursor {
            let addr = current.pointee
            let name = String(cString: addr.ifa_name)
            let flags = addr.ifa_flags

            if let sa = addr.ifa_addr {
                let family = Int32(sa.pointee.sa_family)
                if family == AF_LINK {
                    sa.withMemoryRebound(to: sockaddr_dl.self, capacity: 1) { sdl in
                        let idx = Int(sdl.pointee.sdl_index)
                        let nlen = Int(sdl.pointee.sdl_nlen)
                        let alen = Int(sdl.pointee.sdl_alen)
                        if alen == 6 {
                            let dataPtr = UnsafeRawPointer(sdl).advanced(by: MemoryLayout<sockaddr_dl>.offset(of: \sockaddr_dl.sdl_data) ?? 8)
                            let macBytes = UnsafeBufferPointer(start: dataPtr.advanced(by: nlen).assumingMemoryBound(to: UInt8.self), count: 6)
                            let mac = macBytes.map { String(format: "%02x", $0) }.joined(separator: ":")
                            macByName[name] = mac
                        }
                        if let rawData = addr.ifa_data {
                            let ifd = rawData.assumingMemoryBound(to: if_data.self).pointee
                            statsByName[name] = (
                                index: idx,
                                rxB: UInt64(ifd.ifi_ibytes),
                                txB: UInt64(ifd.ifi_obytes),
                                rxP: UInt64(ifd.ifi_ipackets),
                                txP: UInt64(ifd.ifi_opackets),
                                rxE: UInt64(ifd.ifi_ierrors),
                                txE: UInt64(ifd.ifi_oerrors),
                                coll: UInt64(ifd.ifi_collisions),
                                mtu: Int(ifd.ifi_mtu),
                                flags: flags
                            )
                        }
                    }
                } else if family == AF_INET6 {
                    var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    let len = socklen_t(sa.pointee.sa_len)
                    if getnameinfo(sa, len, &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                        let ip = String(cString: host)
                        if ip.hasPrefix("fe80:") && ipv6ByName[name] == nil {
                            ipv6ByName[name] = ip
                        }
                    }
                }
            }
            cursor = addr.ifa_next
        }

        var result: [String: InterfaceCounters] = [:]
        for (name, st) in statsByName {
            result[name] = InterfaceCounters(
                name: name,
                index: st.index,
                rxBytes: st.rxB,
                txBytes: st.txB,
                rxPackets: st.rxP,
                txPackets: st.txP,
                rxErrors: st.rxE,
                txErrors: st.txE,
                collisions: st.coll,
                mtu: st.mtu,
                flags: st.flags,
                macAddress: macByName[name] ?? "--",
                ipv6LinkLocal: ipv6ByName[name] ?? "--"
            )
        }
        return result
    }

    public func fetchAWDLSnapshot(interfaceName: String = "awdl0", counters: [String: InterfaceCounters]? = nil) async -> AWDLInterfaceSnapshot {
        let allCounters = counters ?? readAllInterfaceCounters()
        let ifconfigRes = await ShellRunner.run("/sbin/ifconfig", arguments: ["-v", interfaceName], timeout: 2.5)
        var snapshot = Self.parseIfconfigVerbose(ifconfigRes.stdout, interfaceName: interfaceName)

        if let c = allCounters[interfaceName] {
            snapshot.exists = true
            snapshot.rxBytes = c.rxBytes
            snapshot.txBytes = c.txBytes
            snapshot.rxPackets = c.rxPackets
            snapshot.txPackets = c.txPackets
            snapshot.rxErrors = c.rxErrors
            snapshot.txErrors = c.txErrors
            snapshot.collisions = c.collisions
            if snapshot.mtu == 0 { snapshot.mtu = c.mtu }
            if snapshot.interfaceIndex == 0 { snapshot.interfaceIndex = c.index }
            if snapshot.macAddress == "--" { snapshot.macAddress = c.macAddress }
            if snapshot.ipv6LinkLocal == "--" { snapshot.ipv6LinkLocal = c.ipv6LinkLocal }
            snapshot.isUp = (Int32(c.flags) & IFF_UP) != 0
            snapshot.isRunning = (Int32(c.flags) & IFF_RUNNING) != 0
        }
        snapshot.timestamp = Date()
        return snapshot
    }

    public static func parseIfconfigVerbose(_ output: String, interfaceName: String = "awdl0") -> AWDLInterfaceSnapshot {
        var snap = AWDLInterfaceSnapshot(interfaceName: interfaceName)
        guard !output.isEmpty, !output.contains("does not exist") else {
            return snap
        }
        snap.exists = true

        let lines = output.components(separatedBy: .newlines)
        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespaces)

            if line.hasPrefix("\(interfaceName): flags=") {
                if let flagsBlock = extractBetween(line, start: "<", end: ">") {
                    snap.flags = flagsBlock.split(separator: ",").map(String.init)
                    snap.isUp = snap.flags.contains("UP")
                    snap.isRunning = snap.flags.contains("RUNNING")
                }
                if let mtuStr = extractAfter(line, token: "mtu ")?.split(separator: " ").first,
                   let mtu = Int(mtuStr) {
                    snap.mtu = mtu
                }
                if let idxStr = extractAfter(line, token: "index ")?.split(separator: " ").first,
                   let idx = Int(idxStr) {
                    snap.interfaceIndex = idx
                }
            } else if line.hasPrefix("eflags=") {
                if let block = extractBetween(line, start: "<", end: ">") {
                    snap.eflags = block.split(separator: ",").map(String.init)
                }
            } else if line.hasPrefix("ether ") {
                snap.macAddress = line.replacingOccurrences(of: "ether ", with: "").trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("inet6 ") {
                let parts = line.split(separator: " ")
                if parts.count >= 2 {
                    snap.ipv6LinkLocal = String(parts[1])
                }
            } else if line.hasPrefix("status: ") {
                let status = line.replacingOccurrences(of: "status: ", with: "").trimmingCharacters(in: .whitespaces)
                snap.statusText = status
                snap.isActive = (status.lowercased() == "active")
            } else if line.hasPrefix("agent ") {
                if let agent = parseAgentLine(line) {
                    snap.agents.append(agent)
                }
            } else if line.hasPrefix("link quality: ") {
                let val = line.replacingOccurrences(of: "link quality: ", with: "")
                let num = val.split(separator: " ").first.flatMap { Int($0) }
                snap.linkQualityScore = num
                snap.linkQualityLabel = val
            } else if line.hasPrefix("state availability: ") {
                snap.stateAvailability = line.replacingOccurrences(of: "state availability: ", with: "")
            } else if line.hasPrefix("uplink rate: ") {
                let (eff, max) = parseRates(line.replacingOccurrences(of: "uplink rate: ", with: ""))
                snap.uplinkEffectiveMbps = eff
                snap.uplinkMaxMbps = max
            } else if line.hasPrefix("downlink rate: ") {
                let (eff, max) = parseRates(line.replacingOccurrences(of: "downlink rate: ", with: ""))
                snap.downlinkEffectiveMbps = eff
                snap.downlinkMaxMbps = max
            } else if line.hasPrefix("scheduler: ") {
                snap.scheduler = line.replacingOccurrences(of: "scheduler: ", with: "").trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("low power mode: ") {
                let val = line.replacingOccurrences(of: "low power mode: ", with: "").lowercased()
                snap.lowPowerMode = (val == "enabled" || val == "yes" || val == "true")
            }
        }
        return snap
    }

    private static func parseAgentLine(_ line: String) -> InterfaceAgentInfo? {
        // agent domain:com.apple.wifip2pd type:AWDL flags:0x203 desc:"com.apple.wifip2pd AWDL"
        let domain = extractAfter(line, token: "domain:")?.split(separator: " ").first.map(String.init) ?? ""
        let type = extractAfter(line, token: "type:")?.split(separator: " ").first.map(String.init) ?? ""
        let flags = extractAfter(line, token: "flags:")?.split(separator: " ").first.map(String.init) ?? ""
        let desc = extractBetween(line, start: "desc:\"", end: "\"") ?? ""
        guard !domain.isEmpty || !type.isEmpty else { return nil }
        return InterfaceAgentInfo(domain: domain, type: type, description: desc, flags: flags)
    }

    private static func parseRates(_ raw: String) -> (Double?, Double?) {
        // "150.00 Mbps [eff] / 300.00 Mbps [max]"
        let parts = raw.components(separatedBy: "/")
        let first = parts.first.flatMap { Double($0.trimmingCharacters(in: .whitespaces).split(separator: " ").first ?? "") }
        let second = parts.count > 1 ? Double(parts[1].trimmingCharacters(in: .whitespaces).split(separator: " ").first ?? "") : nil
        return (first, second)
    }

    private static func extractBetween(_ text: String, start: String, end: String) -> String? {
        guard let sRange = text.range(of: start) else { return nil }
        let rest = text[sRange.upperBound...]
        guard let eRange = rest.range(of: end) else { return nil }
        return String(rest[..<eRange.lowerBound])
    }

    private static func extractAfter(_ text: String, token: String) -> String? {
        guard let range = text.range(of: token) else { return nil }
        return String(text[range.upperBound...])
    }

    /// Reads CoreWLAN + BSD counters for primary Wi-Fi interface.
    public func readWiFiSnapshot(
        counters: [String: InterfaceCounters]? = nil,
        cachedProfilerInfo: SystemProfilerWirelessInfo? = nil
    ) -> WiFiInterfaceSnapshot {
        let allCounters = counters ?? readAllInterfaceCounters()
        let client = CWWiFiClient.shared()
        let interfaces = client.interfaces() ?? []
        let primary = interfaces.first(where: { !($0.interfaceName?.hasPrefix("awdl") ?? false) && !($0.interfaceName?.hasPrefix("llw") ?? false) }) ?? client.interface()

        var snap = WiFiInterfaceSnapshot()
        if let iface = primary {
            let name = iface.interfaceName ?? cachedProfilerInfo?.wifiInterfaceName ?? "--"
            snap.interfaceName = name
            snap.poweredOn = iface.powerOn()
            snap.ssid = iface.ssid() ?? (iface.serviceActive() ? "Connected (Hidden/Redacted)" : "--")
            snap.bssid = iface.bssid() ?? "--"
            snap.rssi = iface.rssiValue() == 0 ? nil : iface.rssiValue()
            snap.noise = iface.noiseMeasurement() == 0 ? nil : iface.noiseMeasurement()
            snap.transmitRateMbps = iface.transmitRate() > 0 ? iface.transmitRate() : nil
            snap.countryCode = iface.countryCode() ?? "--"
            snap.macAddress = iface.hardwareAddress() ?? allCounters[name]?.macAddress ?? "--"
            snap.phyMode = Self.formatPHYMode(iface.activePHYMode())
            if let ch = iface.wlanChannel() {
                snap.channelNumber = ch.channelNumber
                snap.channelBand = Self.formatBand(ch.channelBand)
                snap.channelWidth = Self.formatWidth(ch.channelWidth)
            }
            snap.supportedChannelsCount = iface.supportedWLANChannels()?.count ?? 0
            snap.status = iface.serviceActive() ? "Connected" : (iface.powerOn() ? "On (Disconnected)" : "Off")
            if let c = allCounters[name] {
                snap.rxBytes = c.rxBytes
                snap.txBytes = c.txBytes
            }
        }

        if let prof = cachedProfilerInfo {
            if snap.interfaceName == "--", let name = prof.wifiInterfaceName {
                snap.interfaceName = name
            }
            if !prof.firmwareVersion.isEmpty { snap.firmwareVersion = prof.firmwareVersion }
            if !prof.cardType.isEmpty { snap.cardType = prof.cardType }
            if snap.countryCode == "--" && !prof.countryCode.isEmpty { snap.countryCode = prof.countryCode }
            if snap.macAddress == "--" && !prof.macAddress.isEmpty { snap.macAddress = prof.macAddress }
            if snap.supportedChannelsCount == 0 && prof.supportedChannelsCount > 0 {
                snap.supportedChannelsCount = prof.supportedChannelsCount
            }
            snap.supportsAirDrop = prof.supportsAirDrop
            snap.supportsAutoUnlock = prof.supportsAutoUnlock
            snap.supportsWakeOnWireless = prof.supportsWakeOnWireless
            if snap.phyMode == "--" && !prof.phyMode.isEmpty { snap.phyMode = prof.phyMode }
            if snap.transmitRateMbps == nil, let rate = prof.transmitRateMbps { snap.transmitRateMbps = rate }
            if snap.rssi == nil, let rssi = prof.rssi { snap.rssi = rssi }
            if snap.noise == nil, let noise = prof.noise { snap.noise = noise }
            if snap.channelNumber == nil, let ch = prof.channelNumber {
                snap.channelNumber = ch
                snap.channelBand = prof.channelBand
                snap.channelWidth = prof.channelWidth
            }
            if snap.status == "Disconnected" && !prof.status.isEmpty {
                let lower = prof.status.lowercased()
                if lower.contains("connected") && !lower.contains("disconnected") {
                    snap.status = "Connected"
                    snap.poweredOn = true
                } else {
                    snap.status = prof.status
                }
            }
        }
        return snap
    }

    public func readBluetoothSnapshot(cachedProfilerInfo: SystemProfilerWirelessInfo? = nil) -> BluetoothSnapshot {
        var snap = BluetoothSnapshot()
        if let controller = IOBluetoothHostController.default() {
            snap.available = true
            snap.isPoweredOn = controller.powerState == kBluetoothHCIPowerStateON
            snap.address = controller.addressAsString() ?? "--"
            snap.discoverable = false
        }
        if let bt = cachedProfilerInfo?.bluetooth {
            snap.available = true
            if snap.address == "--" && !bt.address.isEmpty { snap.address = bt.address }
            if !bt.state.isEmpty {
                snap.isPoweredOn = bt.state.lowercased().contains("on")
            }
            snap.discoverable = bt.discoverable.lowercased().contains("on")
            snap.chipset = bt.chipset
            snap.transport = bt.transport
            snap.vendorID = bt.vendorID
            snap.productID = bt.productID
            snap.firmwareVersion = bt.firmwareVersion
            snap.supportedServices = bt.supportedServices
            let joined = bt.supportedServices.joined(separator: " ").uppercased()
            snap.supportsBLE = joined.contains("LE") || joined.contains("GATT") || joined.contains("LEA") || joined.contains("AACP")
            snap.supportsAACP = joined.contains("AACP")
            snap.supportsLEA = joined.contains("LEA")
            snap.connectedDeviceNames = bt.connectedDeviceNames
        }
        return snap
    }

    public func fetchSystemProfilerInfo() async -> SystemProfilerWirelessInfo {
        let btTask = Task.detached {
            await ShellRunner.run(
                "/usr/sbin/system_profiler",
                arguments: ["SPBluetoothDataType", "-json"],
                timeout: 5.0
            )
        }
        let apTask = Task.detached {
            await ShellRunner.run(
                "/usr/sbin/system_profiler",
                arguments: ["SPAirPortDataType", "-json"],
                timeout: 18.0
            )
        }
        let btOut = await btTask.value
        let apOut = await apTask.value
        var info = Self.parseSystemProfilerJSON(apOut.stdout)
        let btParsed = Self.parseSystemProfilerJSON(btOut.stdout)
        if btParsed.bluetooth != nil {
            info.bluetooth = btParsed.bluetooth
        }
        return info
    }

    public func fetchBluetoothProfilerOnly() async -> SystemProfilerBluetoothInfo? {
        let res = await ShellRunner.run(
            "/usr/sbin/system_profiler",
            arguments: ["SPBluetoothDataType", "-json"],
            timeout: 5.0
        )
        return Self.parseSystemProfilerJSON(res.stdout).bluetooth
    }

    public func fetchNDPNeighbors(interfaces: [String] = ["awdl0", "llw0"], localMACs: Set<String> = []) async -> [NDPNeighbor] {
        let res = await ShellRunner.run("/usr/sbin/ndp", arguments: ["-an"], timeout: 2.5)
        return Self.parseNDPOutput(res.stdout, interfaces: Set(interfaces), localMACs: localMACs)
    }

    public static func parseNDPOutput(_ output: String, interfaces: Set<String> = ["awdl0", "llw0"], localMACs: Set<String> = []) -> [NDPNeighbor] {
        var list: [NDPNeighbor] = []
        let normalizedLocal = Set(localMACs.map { $0.lowercased() })
        for rawLine in output.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("Neighbor") else { continue }
            let parts = line.split(whereSeparator: { $0.isWhitespace }).map(String.init)
            guard parts.count >= 5 else { continue }
            let ip = parts[0]
            let mac = parts[1]
            let iface = parts[2]
            guard interfaces.contains(iface) else { continue }
            guard mac != "(incomplete)" else { continue }

            let expire = parts[3]
            let stateChar = parts[4]
            let flags = parts.count > 5 ? parts[5...].joined(separator: " ") : ""

            let state: NDPReachabilityState = switch stateChar {
            case "R": .reachable
            case "S": .stale
            case "D": .delay
            case "P": .probe
            case "I": .incomplete
            default: .unknown
            }
            let isSelf = normalizedLocal.contains(mac.lowercased())
            list.append(NDPNeighbor(
                ipv6Address: ip,
                macAddress: mac,
                interfaceName: iface,
                expire: expire,
                state: state,
                flags: flags,
                isSelf: isSelf
            ))
        }
        return list
    }

    public func fetchAWDLSockets() async -> [ActiveSocketEntry] {
        let res = await ShellRunner.run("/usr/sbin/netstat", arguments: ["-an"], timeout: 2.5)
        return Self.parseNetstatAWDL(res.stdout)
    }

    public static func parseNetstatAWDL(_ output: String) -> [ActiveSocketEntry] {
        var entries: [ActiveSocketEntry] = []
        for line in output.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.contains("%awdl0") || trimmed.contains("%llw0") || trimmed.contains(".8770") else { continue }
            let parts = trimmed.split(whereSeparator: { $0.isWhitespace }).map(String.init)
            guard parts.count >= 5 else { continue }
            let proto = parts[0]
            let rq = Int(parts[1]) ?? 0
            let sq = Int(parts[2]) ?? 0
            let local = parts[3]
            let foreign = parts[4]
            let state = parts.count > 5 ? parts[5] : "--"
            entries.append(ActiveSocketEntry(
                proto: proto,
                recvQ: rq,
                sendQ: sq,
                localAddress: local,
                foreignAddress: foreign,
                state: state
            ))
        }
        return entries
    }

    public func fetchDaemonHealth() async -> DaemonHealthStatus {
        let res = await ShellRunner.run("/usr/bin/pgrep", arguments: ["-x", "sharingd|wifip2pd|airportd|rapportd|bluetoothd"], timeout: 2.0)
        // pgrep -x doesn't take alternation without -f; use ps -Ao comm
        _ = res
        let ps = await ShellRunner.run("/bin/ps", arguments: ["-Ao", "comm"], timeout: 2.0)
        let out = ps.stdout
        return DaemonHealthStatus(
            sharingdRunning: out.contains("sharingd"),
            wifip2pdRunning: out.contains("wifip2pd"),
            airportdRunning: out.contains("airportd"),
            rapportdRunning: out.contains("rapportd"),
            bluetoothdRunning: out.contains("bluetoothd")
        )
    }

    private static func formatPHYMode(_ mode: CWPHYMode) -> String {
        switch mode {
        case .mode11a: return "802.11a"
        case .mode11b: return "802.11b"
        case .mode11g: return "802.11g"
        case .mode11n: return "802.11n"
        case .mode11ac: return "802.11ac"
        case .mode11ax: return "802.11ax"
        default:
            if mode.rawValue >= 7 { return "802.11be" }
            return "--"
        }
    }

    private static func formatBand(_ band: CWChannelBand) -> String {
        switch band {
        case .band2GHz: return "2.4 GHz"
        case .band5GHz: return "5 GHz"
        case .band6GHz: return "6 GHz"
        default: return "--"
        }
    }

    private static func formatWidth(_ width: CWChannelWidth) -> String {
        switch width {
        case .width20MHz: return "20 MHz"
        case .width40MHz: return "40 MHz"
        case .width80MHz: return "80 MHz"
        case .width160MHz: return "160 MHz"
        default: return "--"
        }
    }

    public static func parseSystemProfilerJSON(_ jsonString: String) -> SystemProfilerWirelessInfo {
        var info = SystemProfilerWirelessInfo()
        guard let data = jsonString.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return info
        }

        if let airportArr = root["SPAirPortDataType"] as? [[String: Any]],
           let airport = airportArr.first,
           let ifaces = airport["spairport_airport_interfaces"] as? [[String: Any]] {
            for iface in ifaces {
                let name = iface["_name"] as? String ?? ""
                if name.hasPrefix("awdl") || name.hasPrefix("llw") { continue }
                info.wifiInterfaceName = name
                info.cardType = iface["spairport_wireless_card_type"] as? String ?? ""
                info.firmwareVersion = iface["spairport_wireless_firmware_version"] as? String ?? ""
                info.macAddress = iface["spairport_wireless_mac_address"] as? String ?? ""
                info.countryCode = iface["spairport_wireless_country_code"] as? String ?? ""
                info.status = iface["spairport_status_information"] as? String ?? ""
                info.supportsAirDrop = (iface["spairport_caps_airdrop"] as? String)?.lowercased().contains("supported") ?? false
                info.supportsAutoUnlock = (iface["spairport_caps_autounlock"] as? String)?.lowercased().contains("supported") ?? false
                info.supportsWakeOnWireless = (iface["spairport_caps_wow"] as? String)?.lowercased().contains("supported") ?? false
                if let channels = iface["spairport_supported_channels"] as? [Any] {
                    info.supportedChannelsCount = channels.count
                }
                if let current = iface["spairport_current_network_information"] as? [String: Any] {
                    info.phyMode = current["spairport_network_phymode"] as? String ?? ""
                    if let rate = current["spairport_network_rate"] as? Double {
                        info.transmitRateMbps = rate
                    } else if let rateInt = current["spairport_network_rate"] as? Int {
                        info.transmitRateMbps = Double(rateInt)
                    }
                    if let chRaw = current["spairport_network_channel"] as? String {
                        let digits = chRaw.split(separator: " ").first.flatMap { Int($0) }
                        info.channelNumber = digits
                        if chRaw.contains("5GHz") { info.channelBand = "5 GHz" }
                        else if chRaw.contains("2GHz") { info.channelBand = "2.4 GHz" }
                        else if chRaw.contains("6GHz") { info.channelBand = "6 GHz" }
                        if chRaw.contains("160MHz") { info.channelWidth = "160 MHz" }
                        else if chRaw.contains("80MHz") { info.channelWidth = "80 MHz" }
                        else if chRaw.contains("40MHz") { info.channelWidth = "40 MHz" }
                        else if chRaw.contains("20MHz") { info.channelWidth = "20 MHz" }
                    }
                    if let sigStr = current["spairport_signal_noise"] as? String {
                        // e.g. "-48 dBm / -95 dBm"
                        let parts = sigStr.components(separatedBy: "/")
                        if let r = parts.first?.trimmingCharacters(in: .whitespaces).split(separator: " ").first.flatMap({ Int($0) }) {
                            info.rssi = r
                        }
                        if parts.count > 1,
                           let n = parts[1].trimmingCharacters(in: .whitespaces).split(separator: " ").first.flatMap({ Int($0) }) {
                            info.noise = n
                        }
                    }
                }
                break
            }
        }

        if let btArr = root["SPBluetoothDataType"] as? [[String: Any]],
           let btRoot = btArr.first,
           let ctrl = btRoot["controller_properties"] as? [String: Any] {
            var btInfo = SystemProfilerBluetoothInfo()
            btInfo.address = ctrl["controller_address"] as? String ?? ""
            btInfo.state = ctrl["controller_state"] as? String ?? ""
            btInfo.chipset = ctrl["controller_chipset"] as? String ?? ""
            btInfo.discoverable = ctrl["controller_discoverable"] as? String ?? ""
            btInfo.firmwareVersion = ctrl["controller_firmwareVersion"] as? String ?? ""
            btInfo.transport = ctrl["controller_transport"] as? String ?? ""
            btInfo.vendorID = ctrl["controller_vendorID"] as? String ?? ""
            btInfo.productID = ctrl["controller_productID"] as? String ?? ""
            if let svcs = ctrl["controller_supportedServices"] as? String {
                // e.g. "0x392039 < HFP AVRCP A2DP HID Braille LEA AACP GATT SerialPort >"
                if let start = svcs.range(of: "<"), let end = svcs.range(of: ">") {
                    let inner = svcs[start.upperBound..<end.lowerBound]
                    btInfo.supportedServices = inner.split(whereSeparator: { $0.isWhitespace }).map(String.init)
                }
            }
            if let connected = btRoot["device_connected"] as? [[String: [String: Any]]] {
                btInfo.connectedDeviceNames = connected.flatMap { $0.keys }
            }
            info.bluetooth = btInfo
        }

        return info
    }
}

public struct SystemProfilerBluetoothInfo: Sendable {
    public var address: String = ""
    public var state: String = ""
    public var chipset: String = ""
    public var discoverable: String = ""
    public var firmwareVersion: String = ""
    public var transport: String = ""
    public var vendorID: String = ""
    public var productID: String = ""
    public var supportedServices: [String] = []
    public var connectedDeviceNames: [String] = []
}

public struct SystemProfilerWirelessInfo: Sendable {
    public var wifiInterfaceName: String?
    public var cardType: String = ""
    public var firmwareVersion: String = ""
    public var macAddress: String = ""
    public var countryCode: String = ""
    public var status: String = ""
    public var phyMode: String = ""
    public var channelNumber: Int?
    public var channelBand: String = "--"
    public var channelWidth: String = "--"
    public var rssi: Int?
    public var noise: Int?
    public var transmitRateMbps: Double?
    public var supportedChannelsCount: Int = 0
    public var supportsAirDrop: Bool = false
    public var supportsAutoUnlock: Bool = false
    public var supportsWakeOnWireless: Bool = false
    public var bluetooth: SystemProfilerBluetoothInfo?
}
