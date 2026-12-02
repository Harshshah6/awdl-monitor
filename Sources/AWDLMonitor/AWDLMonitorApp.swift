import AppKit
import AWDLMonitorCore
import SwiftUI

@main
struct AWDLMonitorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var coordinator = AWDLMonitorCoordinator()

    init() {
        _ = ScreenshotExporter.runIfRequested()
    }

    var body: some Scene {
        WindowGroup("AWDL Monitor") {
            ContentView(coordinator: coordinator)
                .frame(minWidth: 980, idealWidth: 1180, minHeight: 640, idealHeight: 760)
                .onAppear {
                    appDelegate.attach(coordinator: coordinator)
                }
        }
        .windowToolbarStyle(.unified)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private weak var coordinator: AWDLMonitorCoordinator?

    func attach(coordinator: AWDLMonitorCoordinator) {
        guard self.coordinator !== coordinator else { return }
        self.coordinator = coordinator
        setupStatusBar(coordinator: coordinator)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            openMainWindow()
        }
        return true
    }

    private func setupStatusBar(coordinator: AWDLMonitorCoordinator) {
        if statusItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            if let btn = item.button {
                btn.image = NSImage(systemSymbolName: "antenna.radiowaves.left.and.right", accessibilityDescription: "AWDL Monitor")
                btn.action = #selector(togglePopover(_:))
                btn.target = self
            }
            statusItem = item
        }

        let pop = NSPopover()
        pop.behavior = .transient
        pop.contentSize = NSSize(width: 295, height: 240)
        pop.contentViewController = NSHostingController(
            rootView: MenuBarPopoverView(coordinator: coordinator) { [weak self] in
                self?.popover?.performClose(nil)
                self?.openMainWindow()
            }
        )
        popover = pop
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem?.button, let popover else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func openMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        if let win = NSApp.windows.first(where: { $0.canBecomeMain }) {
            win.makeKeyAndOrderFront(nil)
        }
    }
}

private struct MenuBarPopoverView: View {
    @ObservedObject var coordinator: AWDLMonitorCoordinator
    let onOpenMainWindow: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                StatusDotPill(
                    label: coordinator.awdlSnapshot.exists
                        ? "awdl0 · \(coordinator.awdlSnapshot.statusText.uppercased())"
                        : "awdl0 ABSENT",
                    tone: coordinator.awdlSnapshot.isActive ? .ok : (coordinator.awdlSnapshot.exists ? .warn : .fail)
                )
                Spacer()
                Text(coordinator.hardwareReport.wifiVendor.rawValue)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            Divider()

            VStack(spacing: 5) {
                if let sample = coordinator.throughputHistory.last {
                    KeyValueRow(key: "TX / RX Rate", value: "↑ \(MetricFormatter.rate(sample.txBytesPerSec)) · ↓ \(MetricFormatter.rate(sample.rxBytesPerSec))")
                }
                KeyValueRow(key: "Session Packets", value: "TX \(coordinator.awdlSnapshot.txPackets) · RX \(coordinator.awdlSnapshot.rxPackets)")
                KeyValueRow(key: "NDP Neighbors", value: "\(coordinator.ndpNeighbors.filter { !$0.isSelf }.count) remote")
                KeyValueRow(key: "P2P Peers", value: "\(coordinator.discoveredPeers.count) (\(coordinator.discoveredPeers.filter { $0.discoveredOverAWDL }.count) awdl0)")
                KeyValueRow(key: "AirDrop Mode", value: coordinator.hardwareReport.airDropDiscoverableMode)
            }

            Divider()

            HStack {
                Button("Open Window") {
                    onOpenMainWindow()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                Button(coordinator.isProbeRunning ? "Probing…" : "Run Probe") {
                    Task { await coordinator.runDiagnosticProbe() }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(coordinator.isProbeRunning)

                Spacer()

                Button("Quit") {
                    NSApp.terminate(nil)
                }
                .buttonStyle(.plain)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .frame(width: 295)
    }
}
