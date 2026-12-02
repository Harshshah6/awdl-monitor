import AppKit
import AWDLMonitorCore
import SwiftUI

enum InstrumentTheme {
    static let surfacePrimary = Color(nsColor: .windowBackgroundColor)
    static let surfaceCard = Color(nsColor: .controlBackgroundColor)
    static let surfaceSubtle = Color.primary.opacity(0.035)
    static let hairline = Color.primary.opacity(0.09)

    static let ok = Color(red: 0.16, green: 0.78, blue: 0.42)
    static let warn = Color(red: 0.95, green: 0.65, blue: 0.15)
    static let fail = Color(red: 0.94, green: 0.28, blue: 0.30)

    static let txColor = Color(red: 0.08, green: 0.55, blue: 0.98)
    static let rxColor = Color(red: 0.16, green: 0.78, blue: 0.45)
}

enum MetricFormatter {
    static func rate(_ bytesPerSec: Double) -> String {
        if bytesPerSec < 1024 {
            return String(format: "%.0f B/s", bytesPerSec)
        } else if bytesPerSec < 1024 * 1024 {
            return String(format: "%.1f KB/s", bytesPerSec / 1024.0)
        } else {
            return String(format: "%.2f MB/s", bytesPerSec / (1024.0 * 1024.0))
        }
    }

    static func bytes(_ count: UInt64) -> String {
        if count < 1024 {
            return "\(count) B"
        } else if count < 1024 * 1024 {
            return String(format: "%.1f KB", Double(count) / 1024.0)
        } else if count < 1024 * 1024 * 1024 {
            return String(format: "%.2f MB", Double(count) / (1024.0 * 1024.0))
        } else {
            return String(format: "%.2f GB", Double(count) / (1024.0 * 1024.0 * 1024.0))
        }
    }

    static func packetRate(_ pps: Double) -> String {
        if pps < 10 {
            return String(format: "%.1f pkt/s", pps)
        }
        return String(format: "%.0f pkt/s", pps)
    }
}

struct InstrumentPanel<Content: View, HeaderTrailing: View>: View {
    let title: String
    let subtitle: String?
    @ViewBuilder let headerTrailing: () -> HeaderTrailing
    @ViewBuilder let content: () -> Content

    init(
        _ title: String,
        subtitle: String? = nil,
        @ViewBuilder headerTrailing: @escaping () -> HeaderTrailing = { EmptyView() },
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.headerTrailing = headerTrailing
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                headerTrailing()
            }
            content()
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(InstrumentTheme.surfaceCard)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(InstrumentTheme.hairline, lineWidth: 1)
        )
    }
}

struct StatusDotPill: View {
    let label: String
    let tone: Tone

    enum Tone {
        case ok, warn, fail, neutral, tx, rx

        var color: Color {
            switch self {
            case .ok: return InstrumentTheme.ok
            case .warn: return InstrumentTheme.warn
            case .fail: return InstrumentTheme.fail
            case .neutral: return .secondary
            case .tx: return InstrumentTheme.txColor
            case .rx: return InstrumentTheme.rxColor
            }
        }
    }

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(tone.color)
                .frame(width: 6, height: 6)
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(tone == .neutral ? .secondary : .primary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(
            Capsule()
                .fill(tone.color.opacity(0.11))
        )
        .overlay(
            Capsule()
                .strokeBorder(tone.color.opacity(0.28), lineWidth: 0.75)
        )
    }
}

struct KeyValueRow: View {
    let key: String
    let value: String
    var mono: Bool = true

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(key)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(value)
                .font(mono ? .system(size: 11, design: .monospaced) : .system(size: 11, weight: .medium))
                .foregroundStyle(.primary)
                .textSelection(.enabled)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }
}
