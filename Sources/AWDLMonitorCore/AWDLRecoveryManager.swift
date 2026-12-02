import Foundation

public enum RecoveryActionKind: String, CaseIterable, Identifiable, Sendable {
    case relaunchAllAWDL = "Relaunch All AWDL & AirDrop Services"
    case relaunchSharingRapport = "Relaunch sharingd & rapportd"
    case setAirDropEveryone = "Set AirDrop DiscoverableMode → Everyone"
    case bounceAWDLInterface = "Bounce awdl0 & Restart wifip2pd"
    case restartBluetoothd = "Restart Bluetooth Daemon (bluetoothd)"
    case flushMDNS = "Flush mDNS & Bonjour Cache"
    case cycleWiFi = "Cycle Wi-Fi Radio Power"
    case restartAirportd = "Restart Wi-Fi Controller (airportd)"
    case openFinderAirDrop = "Open Finder AirDrop (Wake Discovery)"

    public var id: String { rawValue }

    public var requiresAdmin: Bool {
        switch self {
        case .relaunchAllAWDL, .bounceAWDLInterface, .restartBluetoothd, .flushMDNS, .restartAirportd:
            return true
        case .relaunchSharingRapport, .setAirDropEveryone, .cycleWiFi, .openFinderAirDrop:
            return false
        }
    }

    public var summary: String {
        switch self {
        case .relaunchAllAWDL:
            return "Bounces awdl0 down/up and restarts wifip2pd, sharingd, rapportd, and mDNSResponder."
        case .relaunchSharingRapport:
            return "Restarts user-owned AirDrop & Continuity daemons (no password required)."
        case .setAirDropEveryone:
            return "Sets com.apple.sharingd DiscoverableMode to Everyone and reloads sharingd."
        case .bounceAWDLInterface:
            return "Takes awdl0 down/up and restarts wifip2pd to re-attach Skywalk agents."
        case .restartBluetoothd:
            return "Restarts macOS bluetoothd so launchd re-initializes HCI/BLE advertisements."
        case .flushMDNS:
            return "Restarts mDNSResponder to clear stale Bonjour/AirDrop peer entries."
        case .cycleWiFi:
            return "Turns Wi-Fi off for 1.2s and back on to reset channel & AWDL scheduling."
        case .restartAirportd:
            return "Restarts airportd XPC daemon (CoreWLAN / IO80211 interface manager)."
        case .openFinderAirDrop:
            return "Opens AirDrop in Finder to actively trigger BLE + awdl0 peer scanning."
        }
    }
}

public struct RecoveryActionResult: Identifiable, Sendable {
    public let id = UUID()
    public let timestamp: Date
    public let action: RecoveryActionKind
    public let succeeded: Bool
    public let message: String

    public init(timestamp: Date = Date(), action: RecoveryActionKind, succeeded: Bool, message: String) {
        self.timestamp = timestamp
        self.action = action
        self.succeeded = succeeded
        self.message = message
    }
}

public final class AWDLRecoveryManager {
    public init() {}

    public func execute(_ action: RecoveryActionKind, wifiInterface: String) async -> RecoveryActionResult {
        switch action {
        case .relaunchSharingRapport:
            return await relaunchUserDaemons()

        case .setAirDropEveryone:
            let w = await ShellRunner.run("/usr/bin/defaults", arguments: ["write", "com.apple.sharingd", "DiscoverableMode", "-string", "Everyone"], timeout: 3.0)
            let r = await relaunchUserDaemons()
            let ok = (w.exitCode == 0) && r.succeeded
            return RecoveryActionResult(
                action: action,
                succeeded: ok,
                message: ok ? "DiscoverableMode set to Everyone and sharingd restarted." : "Failed: \(w.stderr) \(r.message)"
            )

        case .cycleWiFi:
            let iface = wifiInterface.isEmpty || wifiInterface == "--" ? "en0" : wifiInterface
            let off = await ShellRunner.run("/usr/sbin/networksetup", arguments: ["-setairportpower", iface, "off"], timeout: 5.0)
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            let on = await ShellRunner.run("/usr/sbin/networksetup", arguments: ["-setairportpower", iface, "on"], timeout: 5.0)
            let ok = off.exitCode == 0 && on.exitCode == 0
            return RecoveryActionResult(
                action: action,
                succeeded: ok,
                message: ok ? "Cycled Wi-Fi power on \(iface)." : "networksetup error: \((off.stderr + " " + on.stderr).trimmingCharacters(in: .whitespacesAndNewlines))"
            )

        case .openFinderAirDrop:
            let script = """
            tell application "Finder"
                activate
                try
                    make new Finder window to (POSIX file "/System/Library/CoreServices/Finder.app/Contents/Applications/AirDrop.app")
                on error
                    tell application "System Events" to keystroke "R" using {command down, shift down}
                end try
            end tell
            """
            let res = await ShellRunner.run("/usr/bin/osascript", arguments: ["-e", script], timeout: 5.0)
            // Fallback: open AirDrop URL or Finder AirDrop app if present
            if res.exitCode != 0 {
                _ = await ShellRunner.run("/usr/bin/open", arguments: ["-a", "Finder"], timeout: 3.0)
            }
            return RecoveryActionResult(
                action: action,
                succeeded: true,
                message: "Activated Finder AirDrop to wake BLE/awdl0 discovery."
            )

        case .relaunchAllAWDL:
            _ = await relaunchUserDaemons()
            let cmd = "ifconfig awdl0 down 2>/dev/null || true; sleep 0.5; ifconfig awdl0 up 2>/dev/null || true; killall wifip2pd 2>/dev/null || true; killall -HUP mDNSResponder 2>/dev/null || true; killall mDNSResponder 2>/dev/null || true"
            return await runPrivilegedShell(cmd, action: action, successMsg: "Bounced awdl0 and restarted sharingd, rapportd, wifip2pd, and mDNSResponder.")

        case .bounceAWDLInterface:
            let cmd = "ifconfig awdl0 down 2>/dev/null || true; sleep 0.5; ifconfig awdl0 up 2>/dev/null || true; killall wifip2pd 2>/dev/null || true"
            return await runPrivilegedShell(cmd, action: action, successMsg: "Bounced awdl0 and restarted wifip2pd.")

        case .restartBluetoothd:
            let cmd = "killall bluetoothd 2>/dev/null || true"
            return await runPrivilegedShell(cmd, action: action, successMsg: "Restarted bluetoothd (launchd respawned HCI/BLE service).")

        case .flushMDNS:
            let cmd = "killall -HUP mDNSResponder 2>/dev/null || true; killall mDNSResponder 2>/dev/null || true"
            return await runPrivilegedShell(cmd, action: action, successMsg: "Flushed mDNSResponder Bonjour/AirDrop cache.")

        case .restartAirportd:
            let cmd = "killall airportd 2>/dev/null || true"
            return await runPrivilegedShell(cmd, action: action, successMsg: "Restarted airportd Wi-Fi/AWDL controller daemon.")
        }
    }

    private func relaunchUserDaemons() async -> RecoveryActionResult {
        let uid = getuid()
        let r1 = await ShellRunner.run("/bin/launchctl", arguments: ["kickstart", "-k", "gui/\(uid)/com.apple.sharingd"], timeout: 4.0)
        let r2 = await ShellRunner.run("/bin/launchctl", arguments: ["kickstart", "-k", "gui/\(uid)/com.apple.rapportd"], timeout: 4.0)

        if r1.exitCode != 0 {
            _ = await ShellRunner.run("/usr/bin/killall", arguments: ["sharingd"], timeout: 3.0)
        }
        if r2.exitCode != 0 {
            _ = await ShellRunner.run("/usr/bin/killall", arguments: ["rapportd"], timeout: 3.0)
        }
        try? await Task.sleep(nanoseconds: 500_000_000)
        return RecoveryActionResult(
            action: .relaunchSharingRapport,
            succeeded: true,
            message: "Restarted sharingd and rapportd."
        )
    }

    private func runPrivilegedShell(_ shellCommand: String, action: RecoveryActionKind, successMsg: String) async -> RecoveryActionResult {
        let escaped = shellCommand
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let appleScript = "do shell script \"\(escaped)\" with administrator privileges"
        let res = await ShellRunner.run("/usr/bin/osascript", arguments: ["-e", appleScript], timeout: 45.0)
        if res.exitCode == 0 {
            return RecoveryActionResult(action: action, succeeded: true, message: successMsg)
        } else {
            let err = res.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            let cancelled = err.localizedCaseInsensitiveContains("User canceled") || err.contains("-128")
            return RecoveryActionResult(
                action: action,
                succeeded: false,
                message: cancelled ? "Admin authorization cancelled by user." : (err.isEmpty ? "Command failed (exit \(res.exitCode))." : err)
            )
        }
    }
}
