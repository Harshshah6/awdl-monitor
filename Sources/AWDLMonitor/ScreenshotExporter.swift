import AppKit
import AWDLMonitorCore
import SwiftUI

@MainActor
enum ScreenshotExporter {
    static func runIfRequested() -> Bool {
        guard let idx = CommandLine.arguments.firstIndex(of: "--screenshots"),
              idx + 1 < CommandLine.arguments.count else {
            return false
        }
        let outDir = URL(fileURLWithPath: CommandLine.arguments[idx + 1], isDirectory: true)
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.appearance = NSAppearance(named: .darkAqua)

        let coordinator = AWDLMonitorCoordinator()
        coordinator.start()

        Task { @MainActor in
            // Wait for live telemetry, system_profiler, peers, and log stream to populate
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            await coordinator.runDiagnosticProbe()
            try? await Task.sleep(nanoseconds: 1_500_000_000)

            let sections: [(NavigationSection, String)] = [
                (.overview, "overview.png"),
                (.peers, "peers.png"),
                (.hardware, "hardware.png"),
                (.recovery, "recovery.png"),
                (.logs, "logs.png")
            ]

            for (section, filename) in sections {
                let view = ContentView(coordinator: coordinator, initialSelection: section)
                    .frame(width: 1180, height: 760)
                    .environment(\.colorScheme, .dark)
                render(view: view, size: NSSize(width: 1180, height: 760), to: outDir.appendingPathComponent(filename))
            }

            coordinator.stop()
            exit(0)
        }

        app.run()
        return true
    }

    private static func render<V: View>(view: V, size: NSSize, to url: URL) {
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.appearance = NSAppearance(named: .darkAqua)

        let window = NSWindow(
            contentRect: NSRect(origin: CGPoint(x: -4000, y: -4000), size: size),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: .darkAqua)
        window.titlebarAppearsTransparent = true
        window.backgroundColor = .windowBackgroundColor
        window.title = "AWDL Monitor"
        window.contentView = hosting
        window.layoutIfNeeded()
        hosting.layoutSubtreeIfNeeded()

        RunLoop.current.run(until: Date().addingTimeInterval(0.35))

        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { return }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        if let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: url)
        }
        window.orderOut(nil)
    }
}
