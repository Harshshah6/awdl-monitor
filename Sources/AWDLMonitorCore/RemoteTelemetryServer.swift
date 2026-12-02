import Darwin
import Foundation
import Network

public struct RemoteEndpointPayload: Codable, Sendable {
    public let generatedAt: Date
    public let hostName: String
    public let hardware: HackintoshHardwareReport
    public let awdl: AWDLInterfaceSnapshot
    public let llw: AWDLInterfaceSnapshot
    public let wifi: WiFiInterfaceSnapshot
    public let bluetooth: BluetoothSnapshot
    public let daemons: DaemonHealthStatus
    public let ndpNeighbors: [NDPNeighbor]
    public let activeSockets: [ActiveSocketEntry]
    public let discoveredPeers: [DiscoveredPeer]
    public let lastProbe: ProbeReport?
    public let recentLogs: [DaemonLogEntry]
}

public final class RemoteTelemetryServer {
    public typealias SnapshotProvider = @Sendable () async -> RemoteEndpointPayload
    public typealias MarkdownProvider = @Sendable () async -> String
    public typealias ProbeRunner = @Sendable () async -> ProbeReport?

    private var listener: NWListener?
    private let queue = DispatchQueue(label: "com.awdlmonitor.httpserver", qos: .utility)
    private let snapshotProvider: SnapshotProvider
    private let markdownProvider: MarkdownProvider
    private let probeRunner: ProbeRunner

    public private(set) var port: UInt16 = 8789

    public init(
        snapshotProvider: @escaping SnapshotProvider,
        markdownProvider: @escaping MarkdownProvider,
        probeRunner: @escaping ProbeRunner
    ) {
        self.snapshotProvider = snapshotProvider
        self.markdownProvider = markdownProvider
        self.probeRunner = probeRunner
    }

    deinit {
        stop()
    }

    public func start(port: UInt16 = 8789, onStateChange: @escaping @Sendable (Bool, UInt16, String?) -> Void) {
        stop()
        self.port = port

        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        guard let nwPort = NWEndpoint.Port(rawValue: port),
              let listener = try? NWListener(using: params, on: nwPort) else {
            onStateChange(false, port, "Failed to bind TCP port \(port)")
            return
        }

        listener.stateUpdateHandler = { state in
            switch state {
            case .ready:
                let actualPort = listener.port?.rawValue ?? port
                onStateChange(true, actualPort, nil)
            case let .failed(error):
                onStateChange(false, port, error.localizedDescription)
            case .cancelled:
                onStateChange(false, port, nil)
            default:
                break
            }
        }

        listener.newConnectionHandler = { [weak self] conn in
            self?.handleConnection(conn)
        }

        self.listener = listener
        listener.start(queue: queue)
    }

    public func stop() {
        listener?.cancel()
        listener = nil
    }

    private func handleConnection(_ conn: NWConnection) {
        conn.start(queue: queue)
        conn.receive(minimumIncompleteLength: 1, maximumLength: 16384) { [weak self] data, _, _, error in
            guard let self, error == nil, let data, let requestText = String(data: data, encoding: .utf8) else {
                conn.cancel()
                return
            }

            let firstLine = requestText.components(separatedBy: "\r\n").first ?? ""
            let parts = firstLine.split(separator: " ")
            let path = parts.count >= 2 ? String(parts[1]) : "/"

            Task {
                let response = await self.route(path: path)
                conn.send(content: response, completion: .contentProcessed { _ in
                    conn.cancel()
                })
            }
        }
    }

    private func route(path: String) async -> Data {
        let cleanPath = path.split(separator: "?").first.map(String.init) ?? "/"
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        switch cleanPath {
        case "/", "/report", "/snapshot":
            let payload = await snapshotProvider()
            let body = (try? encoder.encode(payload)) ?? Data("{}".utf8)
            return buildHTTPResponse(status: "200 OK", contentType: "application/json; charset=utf-8", body: body)

        case "/markdown":
            let md = await markdownProvider()
            return buildHTTPResponse(status: "200 OK", contentType: "text/markdown; charset=utf-8", body: Data(md.utf8))

        case "/logs":
            let payload = await snapshotProvider()
            let body = (try? encoder.encode(payload.recentLogs)) ?? Data("[]".utf8)
            return buildHTTPResponse(status: "200 OK", contentType: "application/json; charset=utf-8", body: body)

        case "/probe":
            let report = await probeRunner()
            let body = (try? encoder.encode(report)) ?? Data("{}".utf8)
            return buildHTTPResponse(status: "200 OK", contentType: "application/json; charset=utf-8", body: body)

        case "/health":
            let payload = await snapshotProvider()
            let health: [String: String] = [
                "ok": "true",
                "host": payload.hostName,
                "awdlExists": "\(payload.awdl.exists)",
                "awdlActive": "\(payload.awdl.isActive)",
                "wifi": payload.wifi.interfaceName,
                "chip": payload.hardware.wifiChipName
            ]
            let body = (try? encoder.encode(health)) ?? Data("{}".utf8)
            return buildHTTPResponse(status: "200 OK", contentType: "application/json; charset=utf-8", body: body)

        default:
            let err = Data("{\"error\":\"Unknown endpoint. Available: /report, /markdown, /logs, /probe, /health\"}\n".utf8)
            return buildHTTPResponse(status: "404 Not Found", contentType: "application/json; charset=utf-8", body: err)
        }
    }

    private func buildHTTPResponse(status: String, contentType: String, body: Data) -> Data {
        var header = ""
        header += "HTTP/1.1 \(status)\r\n"
        header += "Content-Type: \(contentType)\r\n"
        header += "Content-Length: \(body.count)\r\n"
        header += "Access-Control-Allow-Origin: *\r\n"
        header += "Connection: close\r\n\r\n"
        var result = Data(header.utf8)
        result.append(body)
        return result
    }

    public static func localLANIPv4Addresses() -> [String] {
        var ifaddrsPtr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddrsPtr) == 0, let first = ifaddrsPtr else { return [] }
        defer { freeifaddrs(first) }

        var ips: [(iface: String, ip: String)] = []
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let current = cursor {
            let addr = current.pointee
            let name = String(cString: addr.ifa_name)
            if let sa = addr.ifa_addr, Int32(sa.pointee.sa_family) == AF_INET {
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(sa, socklen_t(sa.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                    let ip = String(cString: host)
                    if !ip.hasPrefix("127.") && !ip.hasPrefix("169.254.") && name.hasPrefix("en") {
                        ips.append((name, ip))
                    }
                }
            }
            cursor = addr.ifa_next
        }
        // Prefer Wi-Fi / primary en* sorted cleanly
        return ips.sorted { $0.iface < $1.iface }.map { $0.ip }
    }
}
