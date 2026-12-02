import AppKit
import AWDLMonitorCore
import SwiftUI
import UniformTypeIdentifiers

enum NavigationSection: String, CaseIterable, Identifiable {
    case overview = "Overview"
    case peers = "Devices & Peers"
    case hardware = "Hardware Matrix"
    case recovery = "Recovery & Fixes"
    case logs = "Live Stream"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .overview: return "gauge.with.dots.needle.33percent"
        case .peers: return "antenna.radiowaves.left.and.right"
        case .hardware: return "cpu"
        case .recovery: return "wrench.and.screwdriver"
        case .logs: return "text.alignleft"
        }
    }
}

struct ContentView: View {
    @ObservedObject var coordinator: AWDLMonitorCoordinator
    @State private var selection: NavigationSection

    init(coordinator: AWDLMonitorCoordinator, initialSelection: NavigationSection = .overview) {
        self.coordinator = coordinator
        _selection = State(initialValue: initialSelection)
    }

    var body: some View {
        mainContainer
            .background(shortcutOverlay)
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    if let sample = coordinator.throughputHistory.last {
                        HStack(spacing: 8) {
                            Text("↑ \(MetricFormatter.rate(sample.txBytesPerSec))")
                                .foregroundStyle(InstrumentTheme.txColor)
                            Text("↓ \(MetricFormatter.rate(sample.rxBytesPerSec))")
                                .foregroundStyle(InstrumentTheme.rxColor)
                        }
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .monospacedDigit()
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 5).fill(InstrumentTheme.surfaceSubtle))
                    }

                    Button {
                        Task { await coordinator.runDiagnosticProbe() }
                    } label: {
                        Label(coordinator.isProbeRunning ? "Probing…" : "Run Probe", systemImage: "stethoscope")
                    }
                    .disabled(coordinator.isProbeRunning)

                    Menu {
                        Button("Relaunch All AWDL Services (Admin)") {
                            Task { await coordinator.runRecoveryAction(.relaunchAllAWDL) }
                        }
                        Button("Relaunch sharingd & rapportd") {
                            Task { await coordinator.runRecoveryAction(.relaunchSharingRapport) }
                        }
                        Button("Set AirDrop → Everyone") {
                            Task { await coordinator.runRecoveryAction(.setAirDropEveryone) }
                        }
                        Divider()
                        Button("Bounce awdl0 & wifip2pd (Admin)") {
                            Task { await coordinator.runRecoveryAction(.bounceAWDLInterface) }
                        }
                        Button("Restart Bluetooth Stack (Admin)") {
                            Task { await coordinator.runRecoveryAction(.restartBluetoothd) }
                        }
                        Button("Flush mDNS Cache (Admin)") {
                            Task { await coordinator.runRecoveryAction(.flushMDNS) }
                        }
                        Button("Cycle Wi-Fi Radio") {
                            Task { await coordinator.runRecoveryAction(.cycleWiFi) }
                        }
                    } label: {
                        Label(coordinator.isRunningRecovery ? "Relaunching…" : "Relaunch", systemImage: "arrow.triangle.2.circlepath")
                    }
                    .disabled(coordinator.isRunningRecovery)

                    Menu {
                        Button(coordinator.isRemoteServerEnabled ? "Disable LAN Endpoint (:\(coordinator.remoteServerPort))" : "Enable LAN Telemetry Endpoint (:8789)") {
                            coordinator.setRemoteServerEnabled(!coordinator.isRemoteServerEnabled)
                        }
                        if coordinator.remoteServerRunning, let firstURL = coordinator.remoteServerURLs.first {
                            Button("Copy LAN URL (\(firstURL)/report)") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString("\(firstURL)/report", forType: .string)
                            }
                        }
                        Divider()
                        Button("Copy Diagnostic Markdown") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(coordinator.exportDiagnosticMarkdown(), forType: .string)
                        }
                        Button("Save Diagnostic Markdown…") {
                            saveReport(content: coordinator.exportDiagnosticMarkdown(), defaultName: "awdl-diagnostic.md", type: .plainText)
                        }
                        Button("Save Diagnostic JSON…") {
                            saveReport(content: coordinator.exportDiagnosticJSON(), defaultName: "awdl-diagnostic.json", type: .json)
                        }
                    } label: {
                        Label("Export", systemImage: "square.and.arrow.up")
                    }
                }
            }
            .onAppear {
                coordinator.start()
            }
    }

    @ViewBuilder
    private var mainContainer: some View {
        if #available(macOS 13.0, *) {
            NavigationSplitView {
                List(selection: $selection) {
                    Section("Telemetry") {
                        ForEach(NavigationSection.allCases) { section in
                            Label {
                                HStack {
                                    Text(section.rawValue)
                                    Spacer()
                                    if section == .peers && !coordinator.discoveredPeers.isEmpty {
                                        Text("\(coordinator.discoveredPeers.count)")
                                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                    } else if section == .logs && !coordinator.logEntries.isEmpty {
                                        Text("\(coordinator.logEntries.count)")
                                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            } icon: {
                                Image(systemName: section.icon)
                            }
                            .tag(section)
                        }
                    }
                }
                .listStyle(.sidebar)
                .safeAreaInset(edge: .bottom) {
                    sidebarFooter
                }
                .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 250)
            } detail: {
                detailContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(VisualEffectBackground(material: .underWindowBackground, blendingMode: .behindWindow))
            }
        } else {
            HStack(spacing: 0) {
                legacySidebar
                    .frame(width: 218)
                    .background(VisualEffectBackground(material: .sidebar, blendingMode: .behindWindow))

                Divider()

                detailContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(VisualEffectBackground(material: .underWindowBackground, blendingMode: .behindWindow))
            }
        }
    }

    @ViewBuilder
    private var detailContent: some View {
        switch selection {
        case .overview:
            OverviewView(coordinator: coordinator) { target in
                selection = target
            }
        case .peers:
            PeersAndDevicesView(coordinator: coordinator)
        case .hardware:
            HardwareMatrixView(coordinator: coordinator)
        case .recovery:
            RecoveryFixesView(coordinator: coordinator)
        case .logs:
            LiveLogsView(coordinator: coordinator)
        }
    }

    private var shortcutOverlay: some View {
        HStack {
            ForEach(Array(NavigationSection.allCases.enumerated()), id: \.element.id) { index, section in
                Button("") {
                    selection = section
                }
                .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
            }
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .allowsHitTesting(false)
    }

    private var legacySidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("TELEMETRY")
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 14)
                .padding(.top, 14)
                .padding(.bottom, 6)

            VStack(spacing: 2) {
                ForEach(Array(NavigationSection.allCases.enumerated()), id: \.element.id) { index, section in
                    let isSelected = selection == section
                    Button {
                        selection = section
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: section.icon)
                                .font(.system(size: 12.5))
                                .frame(width: 18)
                                .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                            Text(section.rawValue)
                                .font(.system(size: 12.5, weight: isSelected ? .semibold : .regular))
                                .foregroundStyle(.primary)
                            Spacer()
                            if section == .peers && !coordinator.discoveredPeers.isEmpty {
                                Text("\(coordinator.discoveredPeers.count)")
                                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            } else if section == .logs && !coordinator.logEntries.isEmpty {
                                Text("\(coordinator.logEntries.count)")
                                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isSelected ? Color.accentColor.opacity(0.15) : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                }
            }
            .padding(.horizontal, 8)

            Spacer()

            sidebarFooter
        }
    }

    private var sidebarFooter: some View {
        VStack(alignment: .leading, spacing: 6) {
            Divider()
            HStack(spacing: 6) {
                Circle()
                    .fill(coordinator.awdlSnapshot.isActive ? InstrumentTheme.ok : (coordinator.awdlSnapshot.exists ? InstrumentTheme.warn : InstrumentTheme.fail))
                    .frame(width: 7, height: 7)
                Text(coordinator.awdlSnapshot.exists ? "awdl0 \(coordinator.awdlSnapshot.statusText)" : "awdl0 missing")
                    .font(.system(size: 11, weight: .semibold))
            }
            Text("\(coordinator.hardwareReport.wifiVendor.rawValue) · \(coordinator.hardwareReport.wifiVendorID):\(coordinator.hardwareReport.wifiDeviceID)")
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text("\(coordinator.hardwareReport.smbiosModel) · macOS \(coordinator.hardwareReport.macOSVersion)")
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(.tertiary)
                .lineLimit(1)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func saveReport(content: String, defaultName: String, type: UTType) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = defaultName
        panel.allowedContentTypes = [type]
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            try? content.write(to: url, atomically: true, encoding: .utf8)
        }
    }
}

struct VisualEffectBackground: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}
