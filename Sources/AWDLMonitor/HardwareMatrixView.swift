import AWDLMonitorCore
import SwiftUI

struct HardwareMatrixView: View {
    @ObservedObject var coordinator: AWDLMonitorCoordinator

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 14) {
                    wifiHardwarePanel
                    bluetoothPanel
                }

                findingsPanel

                HStack(alignment: .top, spacing: 14) {
                    loadedKextsPanel
                        .frame(width: 410)
                    compatibilityMatrixPanel
                }
            }
            .padding(16)
        }
    }

    private var wifiHardwarePanel: some View {
        let hw = coordinator.hardwareReport
        let verdictTone: StatusDotPill.Tone = switch hw.compatibilityVerdict {
        case .fullNative, .patchedSupported: .ok
        case .partialOrExperimental: .warn
        case .unsupportedDriver, .missingWiFi: .fail
        }

        return InstrumentPanel("Wireless Hardware & Driver Stack", subtitle: "\(hw.smbiosModel) · macOS \(hw.macOSVersion) (\(hw.macOSBuild))") {
            StatusDotPill(label: hw.compatibilityVerdict.rawValue, tone: verdictTone)
        } content: {
            VStack(spacing: 7) {
                KeyValueRow(key: "Chipset Vendor", value: hw.wifiVendor.rawValue, mono: false)
                KeyValueRow(key: "Controller", value: hw.wifiChipName, mono: false)
                KeyValueRow(key: "PCI / USB IDs", value: "\(hw.wifiVendorID):\(hw.wifiDeviceID) (Sub \(hw.wifiSubsystemID)) via \(hw.wifiBusType)")
                if let pciPath = hw.pciPath, !pciPath.isEmpty {
                    KeyValueRow(key: "PCI / ACPI Path", value: pciPath)
                }
                KeyValueRow(key: "Detected Stack", value: hw.driverStack.rawValue, mono: false)
                KeyValueRow(key: "Firmware String", value: coordinator.wifiSnapshot.firmwareVersion)
                if !hw.bootArgs.isEmpty {
                    KeyValueRow(key: "Boot Args", value: hw.bootArgs)
                }
                if let stats = hw.driverAWDLStats {
                    KeyValueRow(
                        key: "Driver AWDL Sync",
                        value: "Ch \(stats.channel) · Sent \(stats.sentFrames) (Fail \(stats.failedFrames)) · Svc \(stats.svcTx)/\(stats.svcRx) · Ver \(stats.peerVersion) · Data \(stats.dataTx)/\(stats.dataRx) · Ucast \(stats.unicastCount)"
                    )
                }
                KeyValueRow(key: "AirDrop / AutoUnlock Caps", value: "AirDrop: \(coordinator.wifiSnapshot.supportsAirDrop ? "Yes" : "No") · AutoUnlock: \(coordinator.wifiSnapshot.supportsAutoUnlock ? "Yes" : "No") · Channels: \(coordinator.wifiSnapshot.supportedChannelsCount)")
            }
        }
    }

    private var bluetoothPanel: some View {
        let bt = coordinator.bluetoothSnapshot
        return InstrumentPanel("Bluetooth & Continuity Transport", subtitle: bt.chipset) {
            StatusDotPill(
                label: bt.isPoweredOn ? (bt.supportsBLE ? "BLE READY" : "ON (NO BLE)") : "OFF",
                tone: (bt.isPoweredOn && bt.supportsBLE) ? .ok : (bt.isPoweredOn ? .warn : .fail)
            )
        } content: {
            VStack(spacing: 7) {
                KeyValueRow(key: "Controller Address", value: bt.address)
                KeyValueRow(key: "Transport / Vendor", value: "\(bt.transport) · \(bt.vendorID) (\(bt.productID))")
                KeyValueRow(key: "Firmware", value: bt.firmwareVersion)
                KeyValueRow(key: "Continuity Flags", value: "BLE/GATT: \(bt.supportsBLE ? "Yes" : "No") · AACP: \(bt.supportsAACP ? "Yes" : "No") · LEA: \(bt.supportsLEA ? "Yes" : "No")")
                KeyValueRow(key: "Supported Services", value: bt.supportedServices.isEmpty ? "--" : bt.supportedServices.joined(separator: " "))
                KeyValueRow(key: "AirDrop Mode (sharingd)", value: coordinator.hardwareReport.airDropDiscoverableMode)
            }
        }
    }

    private var findingsPanel: some View {
        InstrumentPanel("Hackintosh Compatibility Findings & Fixes", subtitle: "\(coordinator.hardwareReport.findings.count) checks evaluated") {
            EmptyView()
        } content: {
            if coordinator.hardwareReport.findings.isEmpty {
                Text("Scanning hardware and kexts…")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 8) {
                    ForEach(coordinator.hardwareReport.findings) { finding in
                        let tone: Color = switch finding.severity {
                        case .ok: InstrumentTheme.ok
                        case .warning: InstrumentTheme.warn
                        case .critical: InstrumentTheme.fail
                        }
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: finding.severity == .ok ? "checkmark.circle.fill" : (finding.severity == .warning ? "exclamationmark.triangle.fill" : "xmark.octagon.fill"))
                                .foregroundStyle(tone)
                                .font(.system(size: 13))
                                .padding(.top, 1)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(finding.title)
                                    .font(.system(size: 12, weight: .semibold))
                                Text(finding.detail)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                if let fix = finding.fixHint {
                                    Text("Fix: \(fix)")
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(.primary.opacity(0.85))
                                        .padding(.top, 1)
                                }
                            }
                            Spacer()
                        }
                        .padding(9)
                        .background(RoundedRectangle(cornerRadius: 6).fill(tone.opacity(0.06)))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(tone.opacity(0.2), lineWidth: 0.75))
                    }
                }
            }
        }
    }

    private var loadedKextsPanel: some View {
        InstrumentPanel("Loaded Wireless & BT Kexts", subtitle: "\(coordinator.hardwareReport.loadedKexts.count) matched") {
            EmptyView()
        } content: {
            if coordinator.hardwareReport.loadedKexts.isEmpty {
                Text("No matching wireless/Bluetooth kexts found in kmutil/kextstat.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 5) {
                    ForEach(coordinator.hardwareReport.loadedKexts) { kext in
                        HStack {
                            Text(kext.bundleID)
                                .font(.system(size: 11, design: .monospaced))
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            Text(kext.version)
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        if kext.id != coordinator.hardwareReport.loadedKexts.last?.id {
                            Divider().opacity(0.3)
                        }
                    }
                }
            }
        }
    }

    private var compatibilityMatrixPanel: some View {
        InstrumentPanel("All-Hackintosh Chipset Compatibility Reference", subtitle: "Intel · Broadcom · MediaTek · Realtek · Atheros") {
            EmptyView()
        } content: {
            VStack(spacing: 8) {
                ForEach(ChipsetReferenceGuide.matrix) { row in
                    let isCurrent = row.vendor == coordinator.hardwareReport.wifiVendor
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(row.vendor.rawValue)
                                .font(.system(size: 11.5, weight: .bold))
                            if isCurrent {
                                Text("YOUR VENDOR")
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .foregroundStyle(InstrumentTheme.txColor)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(RoundedRectangle(cornerRadius: 3).fill(InstrumentTheme.txColor.opacity(0.14)))
                            }
                            Spacer()
                            Text(row.awdlSupport)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(row.awdlSupport.contains("None") ? InstrumentTheme.fail : (row.awdlSupport.contains("Full") ? InstrumentTheme.ok : InstrumentTheme.warn))
                        }
                        Text("Chips: \(row.chipsets)")
                            .font(.system(size: 10.5, weight: .medium))
                        Text("Kexts: \(row.recommendedKexts)")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                        Text("\(row.airDropTxRx) — \(row.notes)")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                    }
                    .padding(8)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(isCurrent ? InstrumentTheme.txColor.opacity(0.06) : InstrumentTheme.surfaceSubtle)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(isCurrent ? InstrumentTheme.txColor.opacity(0.28) : Color.clear, lineWidth: 1)
                    )
                }
            }
        }
    }
}
