import AppKit
import AWDLMonitorCore
import SwiftUI

struct RecoveryFixesView: View {
    @ObservedObject var coordinator: AWDLMonitorCoordinator

    private let unprivilegedActions = RecoveryActionKind.allCases.filter { !$0.requiresAdmin }
    private let privilegedActions = RecoveryActionKind.allCases.filter { $0.requiresAdmin }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                daemonStatusStrip
                remoteEndpointPanel

                HStack(alignment: .top, spacing: 14) {
                    actionsPanel(
                        title: "Instant User-Space Fixes",
                        subtitle: "No administrator password required",
                        actions: unprivilegedActions,
                        isPrimary: false
                    )

                    actionsPanel(
                        title: "System AWDL & Daemon Relaunch",
                        subtitle: "Prompts for macOS admin authorization",
                        actions: privilegedActions,
                        isPrimary: true
                    )
                }

                historyPanel
            }
            .padding(16)
        }
    }

    private var daemonStatusStrip: some View {
        InstrumentPanel("Live Daemon & Radio Health", subtitle: "Current state before/after recovery") {
            Button {
                Task { await coordinator.runRecoveryAction(.relaunchAllAWDL) }
            } label: {
                HStack(spacing: 5) {
                    if coordinator.isRunningRecovery {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 11))
                    }
                    Text(coordinator.isRunningRecovery ? "Applying…" : "Relaunch All AWDL Services")
                        .font(.system(size: 11, weight: .semibold))
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .disabled(coordinator.isRunningRecovery)
        } content: {
            HStack(spacing: 10) {
                StatusDotPill(label: "awdl0: \(coordinator.awdlSnapshot.isActive ? "ACTIVE" : coordinator.awdlSnapshot.statusText)", tone: coordinator.awdlSnapshot.isActive ? .ok : .warn)
                StatusDotPill(label: "sharingd", tone: coordinator.daemons.sharingdRunning ? .ok : .fail)
                StatusDotPill(label: "wifip2pd", tone: coordinator.daemons.wifip2pdRunning ? .ok : .fail)
                StatusDotPill(label: "rapportd", tone: coordinator.daemons.rapportdRunning ? .ok : .fail)
                StatusDotPill(label: "airportd", tone: coordinator.daemons.airportdRunning ? .ok : .fail)
                StatusDotPill(label: "bluetoothd", tone: coordinator.daemons.bluetoothdRunning ? .ok : .fail)
                Spacer()
                Text("Mode: \(coordinator.hardwareReport.airDropDiscoverableMode)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var remoteEndpointPanel: some View {
        let enabledBinding = Binding<Bool>(
            get: { coordinator.isRemoteServerEnabled },
            set: { coordinator.setRemoteServerEnabled($0) }
        )

        return InstrumentPanel("Remote LAN Telemetry Endpoint (Gated)", subtitle: "Share this Mac's AWDL diagnostics over local Wi-Fi/LAN") {
            HStack(spacing: 10) {
                StatusDotPill(
                    label: coordinator.remoteServerRunning ? "LISTENING :\(coordinator.remoteServerPort)" : "OFF",
                    tone: coordinator.remoteServerRunning ? .ok : .neutral
                )
                Toggle("Expose Endpoint", isOn: enabledBinding)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
            }
        } content: {
            if coordinator.remoteServerRunning {
                VStack(alignment: .leading, spacing: 8) {
                    if coordinator.remoteServerURLs.isEmpty {
                        Text("Listening on port \(coordinator.remoteServerPort) (no active LAN IPv4 address found).")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(coordinator.remoteServerURLs, id: \.self) { baseURL in
                            HStack(spacing: 8) {
                                Text("\(baseURL)/report")
                                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                    .textSelection(.enabled)
                                Spacer()
                                Button("Copy URL") {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString("\(baseURL)/report", forType: .string)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                            }
                        }
                    }
                    Text("Routes: /report (full JSON) · /markdown · /logs · /probe (runs 8-stage test) · /health")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            } else if let err = coordinator.remoteServerError {
                Text("Endpoint error: \(err)")
                    .font(.system(size: 11))
                    .foregroundStyle(InstrumentTheme.fail)
            } else {
                Text("Disabled by default. Turn on the switch above on your secondary Hackintosh to expose a temporary read-only LAN HTTP endpoint (port 8789) for remote inspection.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func actionsPanel(title: String, subtitle: String, actions: [RecoveryActionKind], isPrimary: Bool) -> some View {
        InstrumentPanel(title, subtitle: subtitle) {
            if isPrimary {
                Image(systemName: "lock.shield")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        } content: {
            VStack(spacing: 8) {
                ForEach(actions) { action in
                    HStack(alignment: .center, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(action.rawValue)
                                .font(.system(size: 12, weight: .semibold))
                            Text(action.summary)
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 10)
                        Button("Run") {
                            Task { await coordinator.runRecoveryAction(action) }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(coordinator.isRunningRecovery)
                    }
                    .padding(9)
                    .background(RoundedRectangle(cornerRadius: 6).fill(InstrumentTheme.surfaceSubtle))
                }
            }
        }
    }

    private var historyPanel: some View {
        InstrumentPanel("Recovery Action Log", subtitle: "\(coordinator.recoveryHistory.count) executed this session") {
            EmptyView()
        } content: {
            if coordinator.recoveryHistory.isEmpty {
                Text("No recovery actions run yet. Use 'Relaunch All AWDL Services' or individual fixes above if AirDrop/AWDL stops discovering nearby devices.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                VStack(spacing: 6) {
                    ForEach(coordinator.recoveryHistory) { item in
                        HStack(spacing: 8) {
                            StatusDotPill(label: item.succeeded ? "OK" : "FAILED", tone: item.succeeded ? .ok : .fail)
                            Text(Self.timeFormatter.string(from: item.timestamp))
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(.tertiary)
                            Text(item.action.rawValue)
                                .font(.system(size: 11.5, weight: .semibold))
                            Text(item.message)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                            Spacer()
                        }
                        if item.id != coordinator.recoveryHistory.last?.id {
                            Divider().opacity(0.3)
                        }
                    }
                }
            }
        }
    }

    private static let timeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss"
        return df
    }()
}
