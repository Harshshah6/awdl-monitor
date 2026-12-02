import AppKit
import AWDLMonitorCore
import SwiftUI

struct LiveLogsView: View {
    @ObservedObject var coordinator: AWDLMonitorCoordinator

    @State private var selectedCategory: LogCategory? = nil
    @State private var errorsOnly = false
    @State private var searchText = ""

    private var filteredLogs: [DaemonLogEntry] {
        coordinator.logEntries.filter { entry in
            if let cat = selectedCategory, entry.category != cat {
                return false
            }
            if errorsOnly && entry.severity != .error && entry.severity != .fault {
                return false
            }
            if !searchText.isEmpty {
                let q = searchText.lowercased()
                return entry.message.lowercased().contains(q) || entry.process.lowercased().contains(q)
            }
            return true
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            filterToolbar
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

            Divider()

            if filteredLogs.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 26))
                        .foregroundStyle(.tertiary)
                    Text("No matching daemon events yet")
                        .font(.system(size: 13, weight: .medium))
                    Text("Live stream listens to sharingd, wifip2pd, rapportd, airportd (AWDL), and bluetoothd without root.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(filteredLogs) { entry in
                                logRow(entry)
                                    .id(entry.id)
                                Divider().opacity(0.25)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                    }
                    .onChange(of: filteredLogs.last?.id) { lastID in
                        if coordinator.isLogStreaming, let lastID {
                            proxy.scrollTo(lastID, anchor: .bottom)
                        }
                    }
                }
            }
        }
    }

    private var filterToolbar: some View {
        HStack(spacing: 10) {
            Picker("Category", selection: $selectedCategory) {
                Text("All").tag(LogCategory?.none)
                ForEach(LogCategory.allCases, id: \.self) { cat in
                    Text(cat.rawValue).tag(LogCategory?.some(cat))
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .controlSize(.small)
            .fixedSize()

            Toggle("Errors Only", isOn: $errorsOnly)
                .toggleStyle(.checkbox)
                .font(.system(size: 11.5))
                .fixedSize()

            TextField("Filter logs…", text: $searchText)
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
                .frame(minWidth: 140, maxWidth: 210)

            Spacer()

            Button {
                coordinator.toggleLogStreaming()
            } label: {
                Label(coordinator.isLogStreaming ? "Pause" : "Resume", systemImage: coordinator.isLogStreaming ? "pause.fill" : "play.fill")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button {
                let text = filteredLogs.map { "\($0.rawTimestamp) [\($0.direction.rawValue)] \($0.process) (\($0.category.rawValue)): \($0.message)" }.joined(separator: "\n")
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
            } label: {
                Label("Copy", systemImage: "doc.on.doc")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button("Clear") {
                coordinator.clearLogs()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    private func logRow(_ entry: DaemonLogEntry) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(entry.rawTimestamp)
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(.tertiary)
                .frame(width: 82, alignment: .leading)

            Text(entry.direction.rawValue)
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundStyle(directionColor(entry.direction))
                .frame(width: 28, alignment: .center)
                .padding(.vertical, 1)
                .background(RoundedRectangle(cornerRadius: 3).fill(directionColor(entry.direction).opacity(0.12)))

            Text(entry.process)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .frame(width: 78, alignment: .leading)

            Text(entry.category.rawValue)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 64, alignment: .leading)

            Text(entry.message)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(severityColor(entry.severity))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 4)
    }

    private func directionColor(_ dir: LogDirection) -> Color {
        switch dir {
        case .tx: return InstrumentTheme.txColor
        case .rx: return InstrumentTheme.rxColor
        case .system: return .secondary
        }
    }

    private func severityColor(_ sev: LogSeverity) -> Color {
        switch sev {
        case .error, .fault: return InstrumentTheme.fail
        case .activity: return .primary
        default: return .primary.opacity(0.88)
        }
    }
}
