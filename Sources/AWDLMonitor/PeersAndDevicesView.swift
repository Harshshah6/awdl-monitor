import AWDLMonitorCore
import SwiftUI

struct PeersAndDevicesView: View {
    @ObservedObject var coordinator: AWDLMonitorCoordinator

    @State private var selectedPeerID: String?
    @State private var filter: PeerFilter = .all

    enum PeerFilter: String, CaseIterable {
        case all = "All"
        case awdlOnly = "awdl0 Only"
        case airDrop = "AirDrop"
        case continuity = "Continuity"
        case media = "AirPlay / Sidecar"
    }

    private var filteredPeers: [DiscoveredPeer] {
        coordinator.discoveredPeers.filter { peer in
            switch filter {
            case .all:
                return true
            case .awdlOnly:
                return peer.discoveredOverAWDL
            case .airDrop:
                return peer.serviceTypes.contains { $0.contains("airdrop") }
            case .continuity:
                return peer.serviceTypes.contains { $0.contains("companion") }
            case .media:
                return peer.serviceTypes.contains { $0.contains("airplay") || $0.contains("rdlink") || $0.contains("raop") }
            }
        }
    }

    private var selectedPeer: DiscoveredPeer? {
        if let id = selectedPeerID, let match = filteredPeers.first(where: { $0.id == id }) {
            return match
        }
        return filteredPeers.first
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                toolbarStrip

                HStack(alignment: .top, spacing: 14) {
                    peersListPanel
                        .frame(maxWidth: .infinity)
                    peerInspectorPanel
                        .frame(width: 360)
                }

                HStack(alignment: .top, spacing: 14) {
                    ndpPanel
                    socketsPanel
                }
            }
            .padding(16)
        }
    }

    private var toolbarStrip: some View {
        HStack(spacing: 10) {
            Picker("Filter", selection: $filter) {
                ForEach(PeerFilter.allCases, id: \.self) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .fixedSize()

            Spacer()

            Button {
                coordinator.toggleTestBeacon()
            } label: {
                Label(
                    coordinator.isTestBeaconActive ? "Stop Test Beacon" : "Broadcast Test Beacon",
                    systemImage: coordinator.isTestBeaconActive ? "dot.radiowaves.left.and.right" : "antenna.radiowaves.left.and.right"
                )
            }
            .buttonStyle(.bordered)
            .tint(coordinator.isTestBeaconActive ? InstrumentTheme.txColor : nil)
            .controlSize(.small)

            Button {
                coordinator.rescanPeers()
            } label: {
                Label("Rescan P2P", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
    }

    private var peersListPanel: some View {
        InstrumentPanel("Discovered P2P & Bonjour Devices", subtitle: "\(filteredPeers.count) visible via NWBrowser (includePeerToPeer = true)") {
            let awdlCount = filteredPeers.filter { $0.discoveredOverAWDL }.count
            StatusDotPill(label: "\(awdlCount) on awdl0", tone: awdlCount > 0 ? .ok : .neutral)
        } content: {
            if filteredPeers.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("No matching devices discovered.")
                        .font(.system(size: 12, weight: .medium))
                    Text("Open Finder → AirDrop or unlock a nearby iPhone/iPad/Mac with Wi-Fi + Bluetooth enabled to see live AirDrop and Continuity peers.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 18)
            } else {
                VStack(spacing: 0) {
                    ForEach(filteredPeers) { peer in
                        let isSelected = selectedPeer?.id == peer.id
                        Button {
                            selectedPeerID = peer.id
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: peerIcon(peer))
                                    .font(.system(size: 14))
                                    .foregroundStyle(peer.discoveredOverAWDL ? InstrumentTheme.ok : .secondary)
                                    .frame(width: 22)

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(peer.name)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(.primary)
                                        if peer.isLocalHost {
                                            Text("SELF")
                                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                                .padding(.horizontal, 4)
                                                .padding(.vertical, 1)
                                                .background(RoundedRectangle(cornerRadius: 3).fill(Color.primary.opacity(0.08)))
                                        }
                                    }
                                    Text(peer.serviceTypes.joined(separator: "  ·  "))
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                HStack(spacing: 5) {
                                    ForEach(peer.interfaces, id: \.self) { iface in
                                        Text(iface)
                                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(
                                                RoundedRectangle(cornerRadius: 4)
                                                    .fill((iface.hasPrefix("awdl") || iface.hasPrefix("llw")) ? InstrumentTheme.ok.opacity(0.16) : InstrumentTheme.surfaceSubtle)
                                            )
                                            .foregroundStyle((iface.hasPrefix("awdl") || iface.hasPrefix("llw")) ? InstrumentTheme.ok : .secondary)
                                    }
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(isSelected ? Color.accentColor.opacity(0.14) : Color.clear)
                            )
                        }
                        .buttonStyle(.plain)

                        if peer.id != filteredPeers.last?.id {
                            Divider().opacity(0.35)
                        }
                    }
                }
            }
        }
    }

    private var peerInspectorPanel: some View {
        InstrumentPanel("Peer Inspector", subtitle: selectedPeer?.name) {
            if let p = selectedPeer {
                StatusDotPill(
                    label: p.discoveredOverAWDL ? "AWDL P2P" : "LAN / mDNS",
                    tone: p.discoveredOverAWDL ? .ok : .neutral
                )
            }
        } content: {
            if let peer = selectedPeer {
                VStack(alignment: .leading, spacing: 8) {
                    KeyValueRow(key: "Device Name", value: peer.name, mono: false)
                    KeyValueRow(key: "Interfaces", value: peer.interfaces.isEmpty ? "--" : peer.interfaces.joined(separator: ", "))
                    KeyValueRow(key: "Services", value: peer.serviceTypes.joined(separator: ", "))
                    KeyValueRow(key: "First Seen", value: Self.timeFormatter.string(from: peer.firstSeen))
                    KeyValueRow(key: "Last Seen", value: Self.timeFormatter.string(from: peer.lastSeen))

                    if !peer.endpoints.isEmpty {
                        Divider().opacity(0.4)
                        Text("Endpoints")
                            .font(.system(size: 11, weight: .semibold))
                        ForEach(peer.endpoints, id: \.self) { ep in
                            Text(ep)
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                    }

                    if !peer.txtRecords.isEmpty {
                        Divider().opacity(0.4)
                        Text("Bonjour TXT Records")
                            .font(.system(size: 11, weight: .semibold))
                        ForEach(peer.txtRecords.keys.sorted(), id: \.self) { key in
                            KeyValueRow(key: key, value: peer.txtRecords[key] ?? "")
                        }
                    }
                }
            } else {
                Text("Select a discovered device to inspect its Bonjour endpoints, interface path, and TXT metadata.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 12)
            }
        }
    }

    private var ndpPanel: some View {
        InstrumentPanel("AWDL IPv6 Neighbor Table (ndp -an)", subtitle: "\(coordinator.ndpNeighbors.count) entries on awdl0/llw0") {
            if coordinator.isPinging {
                ProgressView().controlSize(.small)
            }
        } content: {
            if coordinator.ndpNeighbors.isEmpty {
                Text("No awdl0 NDP neighbors currently cached.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                VStack(spacing: 7) {
                    ForEach(coordinator.ndpNeighbors) { neighbor in
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(neighbor.ipv6Address)
                                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                                        .textSelection(.enabled)
                                    if neighbor.isSelf {
                                        Text("LOCAL")
                                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Text("MAC \(neighbor.macAddress) · \(neighbor.interfaceName) · \(neighbor.state.rawValue) · Exp \(neighbor.expire)")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if !neighbor.isSelf {
                                Button("Ping6") {
                                    Task { await coordinator.pingNeighbor(neighbor) }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                                .disabled(coordinator.isPinging)
                            }
                        }
                        if neighbor.id != coordinator.ndpNeighbors.last?.id {
                            Divider().opacity(0.35)
                        }
                    }

                    if let pingOut = coordinator.lastPingOutput {
                        Divider().opacity(0.4)
                        Text(pingOut)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                            .background(RoundedRectangle(cornerRadius: 6).fill(InstrumentTheme.surfaceSubtle))
                    }
                }
            }
        }
    }

    private var socketsPanel: some View {
        InstrumentPanel("Active awdl0 / AirDrop Sockets", subtitle: "\(coordinator.activeSockets.count) sockets") {
            EmptyView()
        } content: {
            if coordinator.activeSockets.isEmpty {
                Text("No active TCP/UDP sockets bound to %awdl0 or AirDrop port 8770 right now. Sockets appear transiently during active transfers.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(coordinator.activeSockets.prefix(15)) { sock in
                        HStack(spacing: 8) {
                            Text(sock.proto.uppercased())
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .frame(width: 40, alignment: .leading)
                            Text(sock.localAddress)
                                .font(.system(size: 10.5, design: .monospaced))
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Text("→")
                                .foregroundStyle(.tertiary)
                            Text(sock.foreignAddress)
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            Text(sock.state)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        if sock.id != coordinator.activeSockets.prefix(15).last?.id {
                            Divider().opacity(0.35)
                        }
                    }
                }
            }
        }
    }

    private func peerIcon(_ peer: DiscoveredPeer) -> String {
        if peer.serviceTypes.contains(where: { $0.contains("airdrop") }) {
            return "antenna.radiowaves.left.and.right"
        }
        if peer.serviceTypes.contains(where: { $0.contains("rdlink") }) {
            return "display"
        }
        if peer.serviceTypes.contains(where: { $0.contains("airplay") }) {
            return "airplayvideo"
        }
        return "laptopcomputer.and.iphone"
    }

    private static let timeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss"
        return df
    }()
}
