@testable import AWDLMonitorCore
import XCTest

final class AWDLMonitorCoreTests: XCTestCase {
    func testParseIfconfigVerboseActiveAWDL() {
        let sample = """
        awdl0: flags=8843<UP,BROADCAST,RUNNING,SIMPLEX,MULTICAST> mtu 1484 index 8
        \teflags=443e0080<TXSTART,LOCALNET_PRIVATE,ND6ALT,RESTRICTED_RECV,AWDL,NOACKPRI,CHANNEL_DRV,FASTLN_ON>
        \tether 6e:a8:b1:a0:55:90
        \tinet6 fe80::6ca8:b1ff:fea0:5590%awdl0 prefixlen 64 scopeid 0x8 
        \tmedia: autoselect
        \tstatus: active
        \tagent domain:Skywalk type:NetIf flags:0xa443 desc:"Userspace Networking"
        \tagent domain:com.apple.wifip2pd type:AWDL flags:0x203 desc:"com.apple.wifip2pd AWDL"
        \tlink quality: 100 (good)
        \tstate availability: 0 (true)
        \tscheduler: FQ_CODEL 
        \tuplink rate: 150.00 Mbps [eff] / 300.00 Mbps
        \tdownlink rate: 150.00 Mbps [eff] / 300.00 Mbps [max]
        \tlow power mode: disabled
        """

        let snap = InterfaceTelemetryReader.parseIfconfigVerbose(sample, interfaceName: "awdl0")
        XCTAssertTrue(snap.exists)
        XCTAssertTrue(snap.isUp)
        XCTAssertTrue(snap.isRunning)
        XCTAssertTrue(snap.isActive)
        XCTAssertEqual(snap.mtu, 1484)
        XCTAssertEqual(snap.interfaceIndex, 8)
        XCTAssertEqual(snap.macAddress, "6e:a8:b1:a0:55:90")
        XCTAssertEqual(snap.ipv6LinkLocal, "fe80::6ca8:b1ff:fea0:5590%awdl0")
        XCTAssertEqual(snap.linkQualityScore, 100)
        XCTAssertEqual(snap.uplinkEffectiveMbps, 150.0)
        XCTAssertEqual(snap.downlinkMaxMbps, 300.0)
        XCTAssertEqual(snap.lowPowerMode, false)
        XCTAssertTrue(snap.hasWifip2pdAgent)
        XCTAssertTrue(snap.eflags.contains("AWDL"))
    }

    func testParseIfconfigMissingInterface() {
        let snap = InterfaceTelemetryReader.parseIfconfigVerbose("ifconfig: interface llw0 does not exist", interfaceName: "llw0")
        XCTAssertFalse(snap.exists)
        XCTAssertFalse(snap.isUp)
    }

    func testParseNDPNeighborsSeparatesSelfAndRemote() {
        let ndpOutput = """
        Neighbor                                Linklayer Address  Netif Expire    S Flags
        fe80::%awdl0                            (incomplete)       awdl0 permanent R  PW  
        fe80::6ca8:b1ff:fea0:5590%awdl0         6e:a8:b1:a0:55:90  awdl0 permanent R      
        fe80::a0d3:2bff:fe8a:a672%awdl0         a2:d3:2b:8a:a6:72  awdl0 permanent R      
        fe80::1%en0                             cc:ba:bd:59:27:71  en0   23h59m    R      
        """

        let neighbors = InterfaceTelemetryReader.parseNDPOutput(
            ndpOutput,
            interfaces: ["awdl0", "llw0"],
            localMACs: ["6e:a8:b1:a0:55:90"]
        )
        XCTAssertEqual(neighbors.count, 2)
        XCTAssertTrue(neighbors[0].isSelf)
        XCTAssertFalse(neighbors[1].isSelf)
        XCTAssertEqual(neighbors[1].macAddress, "a2:d3:2b:8a:a6:72")
        XCTAssertEqual(neighbors[1].state, .reachable)
    }

    func testChipsetCatalogAllMajorVendors() {
        XCTAssertEqual(ChipsetCatalog.identifyPCI(vendor: 0x8086, device: 0x2725).0, .intel)
        XCTAssertEqual(ChipsetCatalog.identifyPCI(vendor: 0x14C3, device: 0x0616).0, .mediatek)
        XCTAssertEqual(ChipsetCatalog.identifyPCI(vendor: 0x14E4, device: 0x43A0).0, .broadcom)
        XCTAssertEqual(ChipsetCatalog.identifyPCI(vendor: 0x10EC, device: 0xC821).0, .realtek)
        XCTAssertEqual(ChipsetCatalog.identifyPCI(vendor: 0x10EC, device: 0xB520).1, "Realtek RTL8852BTE / RTL8852BE (Wi-Fi 6)")
        XCTAssertEqual(ChipsetCatalog.identifyPCI(vendor: 0x168C, device: 0x0030).0, .atheros)

        let usb = ChipsetCatalog.isKnownUSBWiFi(vendor: 0x0BDA, product: 0x8812, name: "802.11ac NIC")
        XCTAssertEqual(usb?.0, .realtek)
    }

    func testDriverStackClassification() {
        let detector = HackintoshHardwareDetector()

        let brcmOCLP = detector.classifyDriverStack(
            vendor: .broadcom,
            busType: "PCIe",
            kexts: [
                LoadedKextInfo(bundleID: "com.apple.driver.AirPort.BrcmNIC", version: "1400.1.1", index: 10),
                LoadedKextInfo(bundleID: "com.apple.iokit.IOSkywalkFamily", version: "1.0", index: 11)
            ],
            wifiSnapshot: WiFiInterfaceSnapshot(),
            pciMatches: []
        )
        XCTAssertEqual(brcmOCLP, .broadcomOCLP)

        let itlwmEth = detector.classifyDriverStack(
            vendor: .intel,
            busType: "PCIe",
            kexts: [LoadedKextInfo(bundleID: "com.zxystd.itlwm", version: "2.3.0", index: 20)],
            wifiSnapshot: WiFiInterfaceSnapshot(),
            pciMatches: []
        )
        XCTAssertEqual(itlwmEth, .itlwmEthernet)

        let mtk = detector.classifyDriverStack(
            vendor: .mediatek,
            busType: "PCIe",
            kexts: [],
            wifiSnapshot: WiFiInterfaceSnapshot(firmwareVersion: "itlwm: 2.4.0950f163 fw: MT7922"),
            pciMatches: []
        )
        XCTAssertEqual(mtk, .airportMtkWlan)

        let rtw89 = detector.classifyDriverStack(
            vendor: .realtek,
            busType: "PCIe",
            kexts: [LoadedKextInfo(bundleID: "com.rtw89.driver", version: "0.7.1", index: 12)],
            wifiSnapshot: WiFiInterfaceSnapshot(firmwareVersion: "RTL8852BTE (AirPort_RTW89 0.7.1)"),
            pciMatches: []
        )
        XCTAssertEqual(rtw89, .realtekRTW89)
    }

    func testParseKextLineAndDaemonLogLine() {
        let kextLine = "   94    1 0xffffff8002188000 0x2cd011   0x2cd011   com.apple.iokit.IO80211Family (1200.13.1) 4C2B4969"
        let parsedKext = HackintoshHardwareDetector.parseKextLine(kextLine)
        XCTAssertEqual(parsedKext?.bundleID, "com.apple.iokit.IO80211Family")
        XCTAssertEqual(parsedKext?.version, "1200.13.1")
        XCTAssertEqual(parsedKext?.index, 94)

        let logLine = "2026-12-02 20:25:27.189 Df sharingd[1937:4886] [com.apple.sharing:Handoff] Request to advertise BBHzGkXi with options <private>"
        let parsedLog = DaemonLogStreamer.parseCompactLogLine(logLine)
        XCTAssertNotNil(parsedLog)
        XCTAssertEqual(parsedLog?.process, "sharingd")
        XCTAssertEqual(parsedLog?.category, .handoff)
        XCTAssertEqual(parsedLog?.direction, .tx)
        XCTAssertEqual(parsedLog?.rawTimestamp, "20:25:27.189")
    }

    func testBluetoothProfilerParsingAttribOn() {
        let btJSON = """
        {
          "SPBluetoothDataType": [
            {
              "controller_properties": {
                "controller_address": "78:46:5C:8F:29:F8",
                "controller_chipset": "SRS_7922",
                "controller_discoverable": "attrib_off",
                "controller_firmwareVersion": "HCI Revision:3000, LMP Subrevision:2311",
                "controller_state": "attrib_on",
                "controller_supportedServices": "0x392039 < HFP AVRCP A2DP HID Braille LEA AACP GATT SerialPort >",
                "controller_transport": "USB",
                "controller_vendorID": "0x004C (Apple)"
              }
            }
          ]
        }
        """
        let info = InterfaceTelemetryReader.parseSystemProfilerJSON(btJSON)
        let bt = InterfaceTelemetryReader().readBluetoothSnapshot(cachedProfilerInfo: info)
        XCTAssertTrue(bt.available)
        XCTAssertTrue(bt.isPoweredOn)
        XCTAssertFalse(bt.discoverable)
        XCTAssertTrue(bt.supportsBLE)
        XCTAssertTrue(bt.supportsAACP)
        XCTAssertEqual(bt.chipset, "SRS_7922")
    }

    func testParseMtkAWDLStats() {
        let log = "[5353.048] SimpleMtkWlan-mwx: mwx0: awdl chan=44 dev=1 sent=60173 fail=0 svc=19662/0 ver=0 data=396/2 ucast=0 last=0 rate=0"
        let stats = HackintoshHardwareDetector.parseMtkAWDLStats(log)
        XCTAssertNotNil(stats)
        XCTAssertEqual(stats?.channel, 44)
        XCTAssertEqual(stats?.sentFrames, 60173)
        XCTAssertEqual(stats?.svcTx, 19662)
        XCTAssertEqual(stats?.svcRx, 0)
        XCTAssertEqual(stats?.peerVersion, 0)
        XCTAssertEqual(stats?.dataTx, 396)
        XCTAssertEqual(stats?.dataRx, 2)
        XCTAssertEqual(stats?.unicastCount, 0)
    }

    func testRemoteTelemetryServerStartsAndServesJSON() async throws {
        let server = RemoteTelemetryServer(
            snapshotProvider: {
                RemoteEndpointPayload(
                    generatedAt: Date(),
                    hostName: "TestHackintosh",
                    hardware: HackintoshHardwareReport(),
                    awdl: AWDLInterfaceSnapshot(),
                    llw: AWDLInterfaceSnapshot(interfaceName: "llw0"),
                    wifi: WiFiInterfaceSnapshot(),
                    bluetooth: BluetoothSnapshot(),
                    daemons: DaemonHealthStatus(),
                    ndpNeighbors: [],
                    activeSockets: [],
                    discoveredPeers: [],
                    lastProbe: nil,
                    recentLogs: []
                )
            },
            markdownProvider: { "# Test Report" },
            probeRunner: { nil }
        )

        let startedPort: UInt16 = try await withCheckedThrowingContinuation { cont in
            server.start(port: 18789) { running, port, error in
                if running {
                    cont.resume(returning: port)
                } else if let error {
                    cont.resume(throwing: NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: error]))
                }
            }
        }
        defer { server.stop() }

        let url = URL(string: "http://127.0.0.1:\(startedPort)/health")!
        let (data, response) = try await URLSession.shared.data(from: url)
        let http = response as? HTTPURLResponse
        XCTAssertEqual(http?.statusCode, 200)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: String]
        XCTAssertEqual(json?["host"], "TestHackintosh")
        XCTAssertEqual(json?["ok"], "true")
    }
}
