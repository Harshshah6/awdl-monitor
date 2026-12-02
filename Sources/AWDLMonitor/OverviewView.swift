import AWDLMonitorCore
import SwiftUI

struct OverviewView: View {
    @ObservedObject var coordinator: AWDLMonitorCoordinator
    let onNavigate: (NavigationSection) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                signalStrip

                HStack(alignment: .top, spacing: 14) {
                    VStack(alignment: .leading, spacing: 14) {
                        throughputPanel
                        awdlDetailsPanel
                    }
                    .frame(maxWidth: .infinity)

                    probePanel
                        .frame(minWidth: 340, idealWidth: 390, maxWidth: 420)
                }

                HStack(alignment: .top, spacing: 14) {
                    recentPeersPanel
                    recentLogsPanel
                }
            }
            .padding(16)
        }
    }

    private var signalStrip: some View {
        HStack(spacing: 10) {
            stripTile(
                title: "AWDL INTERFACE",
                primary: coordinator.awdlSnapshot.exists ? (coordinator.awdlSnapshot.isActive ? "awdl0 · ACTIVE" : "awdl0 · \(coordinator.awdlSnapshot.statusText.uppercased())") : "awdl0 ABSENT",
                secondary: coordinator.awdlSnapshot.exists ? "MAC \(coordinator.awdlSnapshot.macAddress) · MTU \(coordinator.awdlSnapshot.mtu)" : "No P2P interface registered",
                tone: coordinator.awdlSnapshot.isActive && coordinator.awdlSnapshot.isUp ? .ok : (coordinator.awdlSnapshot.exists ? .warn : .fail)
            )

            stripTile(
                title: "WI-FI RADIO",
                primary: coordinator.wifiSnapshot.poweredOn ? "\(coordinator.wifiSnapshot.interfaceName) · \(coordinator.wifiSnapshot.phyMode)" : "Wi-Fi Off",
                secondary: coordinator.wifiSnapshot.poweredOn
                    ? "Ch \(coordinator.wifiSnapshot.channelNumber.map(String.init) ?? "--") (\(coordinator.wifiSnapshot.channelBand)) · \(coordinator.wifiSnapshot.rssi.map { "\($0) dBm" } ?? "--") · CC \(coordinator.wifiSnapshot.countryCode)"
                    : "Power on Wi-Fi to schedule AWDL",
                tone: coordinator.wifiSnapshot.poweredOn ? .ok : .fail
            )

            stripTile(
                title: "BLUETOOTH / BLE",
                primary: coordinator.bluetoothSnapshot.isPoweredOn ? (coordinator.bluetoothSnapshot.supportsBLE ? "BLE READY" : "ON (NO BLE)") : "BT OFF",
                secondary: "\(coordinator.bluetoothSnapshot.chipset) · \(coordinator.bluetoothSnapshot.transport)",
                tone: (coordinator.bluetoothSnapshot.isPoweredOn && coordinator.bluetoothSnapshot.supportsBLE) ? .ok : (coordinator.bluetoothSnapshot.isPoweredOn ? .warn : .fail)
            )

            stripTile(
                title: "AIRDROP & DAEMONS",
                primary: coordinator.hardwareReport.airDropDiscoverableMode,
                secondary: "sharingd \(coordinator.daemons.sharingdRunning ? "✓" : "✕") · wifip2pd \(coordinator.daemons.wifip2pdRunning ? "✓" : "✕") · rapportd \(coordinator.daemons.rapportdRunning ? "✓" : "✕")",
                tone: (coordinator.daemons.sharingdRunning && coordinator.daemons.wifip2pdRunning && !coordinator.hardwareReport.airDropDiscoverableMode.localizedCaseInsensitiveContains("Off")) ? .ok : .warn
            )

            stripTile(
                title: "LINK QUALITY / PHY",
                primary: coordinator.awdlSnapshot.linkQualityScore.map { "\($0)/100" } ?? "--",
                secondary: formatEffRate(),
                tone: (coordinator.awdlSnapshot.linkQualityScore ?? 0) >= 70 ? .ok : (coordinator.awdlSnapshot.exists ? .warn : .neutral)
            )
        }
    }

    private func stripTile(title: String, primary: String, secondary: String, tone: StatusDotPill.Tone) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Circle()
                    .fill(tone.color)
                    .frame(width: 6, height: 6)
                Text(title)
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.4)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Text(primary)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.82)
            Text(secondary)
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(InstrumentTheme.surfaceCard)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(InstrumentTheme.hairline, lineWidth: 1)
        )
    }

    private var throughputPanel: some View {
        InstrumentPanel("awdl0 Live Send / Receive Throughput", subtitle: "Sampled at 500 ms via BSD getifaddrs") {
            StatusDotPill(
                label: coordinator.isMonitoring ? "LIVE" : "PAUSED",
                tone: coordinator.isMonitoring ? .ok : .neutral
            )
        } content: {
            ThroughputChartView(samples: coordinator.throughputHistory)

            Divider().opacity(0.5)

            HStack(spacing: 16) {
                counterBlock("TX Packets", value: "\(coordinator.awdlSnapshot.txPackets)", sub: MetricFormatter.bytes(coordinator.awdlSnapshot.txBytes), color: InstrumentTheme.txColor)
                counterBlock("RX Packets", value: "\(coordinator.awdlSnapshot.rxPackets)", sub: MetricFormatter.bytes(coordinator.awdlSnapshot.rxBytes), color: InstrumentTheme.rxColor)
                counterBlock("TX / RX Errors", value: "\(coordinator.awdlSnapshot.txErrors) / \(coordinator.awdlSnapshot.rxErrors)", sub: "Collisions: \(coordinator.awdlSnapshot.collisions)", color: (coordinator.awdlSnapshot.txErrors + coordinator.awdlSnapshot.rxErrors) > 0 ? InstrumentTheme.fail : .secondary)
                counterBlock("NDP Neighbors", value: "\(coordinator.ndpNeighbors.filter { !$0.isSelf }.count)", sub: "Active Sockets: \(coordinator.activeSockets.count)", color: .primary)
            }
        }
    }

    private func counterBlock(_ label: String, value: String, sub: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                .foregroundStyle(color)
                .monospacedDigit()
            Text(sub)
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var awdlDetailsPanel: some View {
        InstrumentPanel("Kernel Interface & Skywalk Agents", subtitle: coordinator.llwSnapshot.exists ? "awdl0 + llw0 present" : "awdl0") {
            if coordinator.awdlSnapshot.hasWifip2pdAgent {
                StatusDotPill(label: "wifip2pd attached", tone: .ok)
            } else {
                StatusDotPill(label: "no wifip2pd agent", tone: .warn)
            }
        } content: {
            VStack(spacing: 7) {
                KeyValueRow(key: "IPv6 Link-Local", value: coordinator.awdlSnapshot.ipv6LinkLocal)
                KeyValueRow(key: "Scheduler / Low Power", value: "\(coordinator.awdlSnapshot.scheduler) · LPM: \(coordinator.awdlSnapshot.lowPowerMode == true ? "Yes" : "No")")
                KeyValueRow(key: "Extended Flags", value: coordinator.awdlSnapshot.eflags.isEmpty ? "--" : coordinator.awdlSnapshot.eflags.joined(separator: ", "))
                KeyValueRow(key: "Hardware / Stack", value: "\(coordinator.hardwareReport.wifiChipName) (\(coordinator.hardwareReport.driverStack.rawValue))", mono: false)
            }

            if !coordinator.awdlSnapshot.agents.isEmpty {
                Divider().opacity(0.4)
                HStack(spacing: 6) {
                    ForEach(coordinator.awdlSnapshot.agents) { agent in
                        Text("\(agent.domain) (\(agent.type))")
                            .font(.system(size: 10, design: .monospaced))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 4).fill(InstrumentTheme.surfaceSubtle))
                    }
                }
            }
        }
    }

    private var probePanel: some View {
        InstrumentPanel("AWDL Pipeline Verification", subtitle: coordinator.lastProbeReport.map { "\($0.durationMs) ms" }) {
            Button {
                Task { await coordinator.runDiagnosticProbe() }
            } label: {
                HStack(spacing: 5) {
                    if coordinator.isProbeRunning {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "play.fill")
                            .font(.system(size: 10))
                    }
                    Text(coordinator.isProbeRunning ? "Probing…" : "Run Active Probe")
                        .font(.system(size: 11, weight: .semibold))
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .disabled(coordinator.isProbeRunning)
        } content: {
            if let report = coordinator.lastProbeReport {
                HStack(spacing: 8) {
                    StatusDotPill(
                        label: report.overallHealthy ? "PIPELINE HEALTHY" : "ISSUES FOUND",
                        tone: report.overallHealthy ? .ok : .fail
                    )
                    Text("ΔTX \(report.txPacketDelta)p · ΔRX \(report.rxPacketDelta)p")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.bottom, 2)

                VStack(spacing: 7) {
                    ForEach(report.stages) { stage in
                        HStack(alignment: .top, spacing: 8) {
                            stageBadge(stage.status)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(stage.order). \(stage.name)")
                                    .font(.system(size: 11.5, weight: .semibold))
                                Text(stage.summary)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 3)
                        if stage.id != report.stages.last?.id {
                            Divider().opacity(0.35)
                        }
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Verifies all 8 stages of AWDL & AirDrop end-to-end:")
                        .font(.system(size: 11.5, weight: .medium))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("1. Chipset & Hackintosh driver stack")
                        Text("2. Wi-Fi radio, channel & country code")
                        Text("3. Bluetooth HCI & BLE advertisement support")
                        Text("4. awdl0 interface flags & MTU")
                        Text("5. wifip2pd & Skywalk FlowSwitch agents")
                        Text("6. sharingd, rapportd & DiscoverableMode")
                        Text("7. Active P2P mDNS probe (_awdlmon._tcp)")
                        Text("8. Remote NDP neighbors & peer discovery")
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)

                    Button("Run 8-Stage Verification Now") {
                        Task { await coordinator.runDiagnosticProbe() }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(.vertical, 6)
            }
        }
    }

    private func stageBadge(_ status: ProbeStageStatus) -> some View {
        let color: Color = switch status {
        case .pass: InstrumentTheme.ok
        case .warn: InstrumentTheme.warn
        case .fail: InstrumentTheme.fail
        case .running: .secondary
        }
        return Text(status.rawValue)
            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
            .foregroundStyle(color)
            .frame(width: 38)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 4).fill(color.opacity(0.14)))
    }

    private var recentPeersPanel: some View {
        InstrumentPanel("Nearby P2P / Continuity Devices", subtitle: "\(coordinator.discoveredPeers.count) visible") {
            Button("Inspect All") {
                onNavigate(.peers)
            }
            .buttonStyle(.link)
            .font(.system(size: 11))
        } content: {
            if coordinator.discoveredPeers.isEmpty {
                Text("No peers discovered yet. Keep AirDrop open on an iPhone/iPad/Mac or toggle Broadcast Test Beacon in Devices & Peers.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                VStack(spacing: 6) {
                    ForEach(coordinator.discoveredPeers.prefix(5)) { peer in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(peer.name)
                                        .font(.system(size: 11.5, weight: .medium))
                                    if peer.isLocalHost {
                                        Text("THIS MAC")
                                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Text(peer.serviceTypes.joined(separator: " · "))
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            StatusDotPill(
                                label: peer.discoveredOverAWDL ? "awdl0" : (peer.interfaces.first ?? "LAN"),
                                tone: peer.discoveredOverAWDL ? .ok : .neutral
                            )
                        }
                        if peer.id != coordinator.discoveredPeers.prefix(5).last?.id {
                            Divider().opacity(0.35)
                        }
                    }
                }
            }
        }
    }

    private var recentLogsPanel: some View {
        InstrumentPanel("Recent sharingd / wifip2pd Activity", subtitle: "\(coordinator.logEntries.count) buffered") {
            Button("Live Stream") {
                onNavigate(.logs)
            }
            .buttonStyle(.link)
            .font(.system(size: 11))
        } content: {
            if coordinator.logEntries.isEmpty {
                Text("Waiting for sharingd, wifip2pd, or rapportd events…")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(coordinator.logEntries.suffix(6).reversed()) { entry in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(entry.rawTimestamp)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.tertiary)
                            Text(entry.direction.rawValue)
                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(entry.direction == .tx ? InstrumentTheme.txColor : (entry.direction == .rx ? InstrumentTheme.rxColor : .secondary))
                            Text(entry.process)
                                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            Text(entry.message)
                                .font(.system(size: 10.5))
                                .foregroundStyle(entry.severity == .error || entry.severity == .fault ? InstrumentTheme.fail : .secondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }
                }
            }
        }
    }

    private func formatEffRate() -> String {
        let up = coordinator.awdlSnapshot.uplinkEffectiveMbps.map { String(format: "%.0f", $0) } ?? "--"
        let down = coordinator.awdlSnapshot.downlinkEffectiveMbps.map { String(format: "%.0f", $0) } ?? "--"
        let maxR = coordinator.awdlSnapshot.downlinkMaxMbps.map { String(format: "%.0f", $0) } ?? "--"
        return "UL \(up) / DL \(down) Mbps (max \(maxR))"
    }
}
