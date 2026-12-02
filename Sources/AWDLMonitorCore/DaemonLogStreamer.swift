import Foundation

public final class DaemonLogStreamer {
    private var process: Process?
    private var pipe: Pipe?
    private let queue = DispatchQueue(label: "com.awdlmonitor.logstream", qos: .utility)
    private var buffer = Data()

    public init() {}

    deinit {
        stop()
    }

    public func start(onEntries: @escaping @Sendable ([DaemonLogEntry]) -> Void) {
        stop()

        queue.async { [weak self] in
            guard let self else { return }
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/log")
            proc.arguments = [
                "stream",
                "--style", "compact",
                "--level", "info",
                "--predicate",
                "process == \"sharingd\" OR process == \"wifip2pd\" OR process == \"rapportd\" OR (process == \"airportd\" AND eventMessage CONTAINS[c] \"awdl\") OR (process == \"bluetoothd\" AND (eventMessage CONTAINS[c] \"airdrop\" OR eventMessage CONTAINS[c] \"handoff\" OR eventMessage CONTAINS[c] \"advertising\" OR eventMessage CONTAINS[c] \"error\"))"
            ]

            let outPipe = Pipe()
            proc.standardOutput = outPipe
            proc.standardError = FileHandle.nullDevice

            outPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
                let chunk = handle.availableData
                guard !chunk.isEmpty else { return }
                self?.queue.async {
                    self?.processChunk(chunk, onEntries: onEntries)
                }
            }

            do {
                try proc.run()
                self.process = proc
                self.pipe = outPipe
            } catch {
                let errEntry = DaemonLogEntry(
                    rawTimestamp: "--",
                    process: "awdlmonitor",
                    category: .awdl,
                    direction: .system,
                    severity: .error,
                    message: "Failed to launch /usr/bin/log stream: \(error.localizedDescription)"
                )
                onEntries([errEntry])
            }
        }
    }

    public func stop() {
        queue.async { [weak self] in
            guard let self else { return }
            self.pipe?.fileHandleForReading.readabilityHandler = nil
            if let proc = self.process, proc.isRunning {
                proc.terminate()
            }
            self.process = nil
            self.pipe = nil
            self.buffer.removeAll(keepingCapacity: false)
        }
    }

    public func fetchRecentHistory(minutes: Int = 5) async -> [DaemonLogEntry] {
        let res = await ShellRunner.run(
            "/usr/bin/log",
            arguments: [
                "show",
                "--last", "\(minutes)m",
                "--style", "compact",
                "--predicate",
                "process == \"sharingd\" OR process == \"wifip2pd\" OR process == \"rapportd\" OR (process == \"airportd\" AND eventMessage CONTAINS[c] \"awdl\")"
            ],
            timeout: 6.0
        )
        var entries: [DaemonLogEntry] = []
        for line in res.stdout.components(separatedBy: .newlines) {
            if let entry = Self.parseCompactLogLine(line) {
                entries.append(entry)
            }
        }
        return Array(entries.suffix(150))
    }

    private func processChunk(_ chunk: Data, onEntries: @escaping @Sendable ([DaemonLogEntry]) -> Void) {
        buffer.append(chunk)
        var parsed: [DaemonLogEntry] = []

        while let newlineIndex = buffer.firstIndex(of: 0x0A) {
            let lineData = buffer[..<newlineIndex]
            buffer.removeSubrange(...newlineIndex)
            guard let line = String(data: lineData, encoding: .utf8) else { continue }
            if let entry = Self.parseCompactLogLine(line) {
                parsed.append(entry)
            }
        }

        if !parsed.isEmpty {
            onEntries(parsed)
        }
    }

    public static func parseCompactLogLine(_ line: String) -> DaemonLogEntry? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.hasPrefix("Filtering the log data"),
              !trimmed.hasPrefix("Timestamp"),
              !trimmed.contains("proc=AWDLMonitor"),
              !trimmed.contains("CWFApple80211 not found with interface name") else {
            return nil
        }

        // Example compact format:
        // 2026-12-02 20:25:27.189 Df sharingd[1937:4886] [com.apple.sharing:Handoff] Request to advertise ...
        let pattern = #"^(\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2}:\d{2}\.\d{3})\s+([A-Za-z]+)\s+([^\[]+)\[[^\]]+\]\s*(.*)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)),
              match.numberOfRanges >= 5,
              let tsRange = Range(match.range(at: 1), in: trimmed),
              let lvlRange = Range(match.range(at: 2), in: trimmed),
              let procRange = Range(match.range(at: 3), in: trimmed),
              let msgRange = Range(match.range(at: 4), in: trimmed) else {
            return nil
        }

        let tsString = String(trimmed[tsRange])
        let lvlCode = String(trimmed[lvlRange])
        let proc = String(trimmed[procRange]).trimmingCharacters(in: .whitespaces)
        let msg = String(trimmed[msgRange]).trimmingCharacters(in: .whitespaces)

        let severity: LogSeverity = switch lvlCode {
        case "E": .error
        case "F": .fault
        case "A": .activity
        case "Db": .debug
        default: .info
        }

        let lower = msg.lowercased()
        let category: LogCategory
        if lower.contains("airdrop") || lower.contains("sfoa") || lower.contains("sfairdrop") || lower.contains("discoverable") {
            category = .airDrop
        } else if proc == "wifip2pd" || lower.contains("awdl") || lower.contains("wifip2p") {
            category = .awdl
        } else if lower.contains("handoff") || lower.contains("continuity") || lower.contains("sdactivity") {
            category = .handoff
        } else if proc == "rapportd" || lower.contains("rapport") || lower.contains("companion") {
            category = .rapport
        } else if proc == "bluetoothd" || lower.contains("ble") || lower.contains("bluetooth") {
            category = .bluetooth
        } else {
            category = .wifi
        }

        let direction: LogDirection
        if lower.contains("send") || lower.contains("advertis") || lower.contains("tx ") || lower.contains("transmit") || lower.contains("outbound") || lower.contains("request to") {
            direction = .tx
        } else if lower.contains("receiv") || lower.contains("discover") || lower.contains("rx ") || lower.contains("inbound") || lower.contains("found peer") || lower.contains("accept") {
            direction = .rx
        } else {
            direction = .system
        }

        let shortTime = String(tsString.suffix(12)) // HH:mm:ss.SSS
        return DaemonLogEntry(
            timestamp: Date(),
            rawTimestamp: shortTime,
            process: proc,
            category: category,
            direction: direction,
            severity: severity,
            message: msg
        )
    }
}
