import AWDLMonitorCore
import SwiftUI

struct ThroughputChartView: View {
    let samples: [ThroughputSample]
    @State private var showPackets = false

    private var peakValue: Double {
        let vals = samples.flatMap { sample -> [Double] in
            showPackets ? [sample.txPacketsPerSec, sample.rxPacketsPerSec] : [sample.txBytesPerSec, sample.rxBytesPerSec]
        }
        let rawMax = vals.max() ?? 0
        if showPackets {
            return max(10, ceil(rawMax / 5.0) * 5.0)
        } else {
            return max(2048, rawMax * 1.2)
        }
    }

    private var latestSample: ThroughputSample? {
        samples.last
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(InstrumentTheme.txColor)
                        .frame(width: 10, height: 3)
                    Text("TX")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text(latestTXFormatted)
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .monospacedDigit()
                }

                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(InstrumentTheme.rxColor)
                        .frame(width: 10, height: 3)
                    Text("RX")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text(latestRXFormatted)
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .monospacedDigit()
                }

                Spacer()

                Picker("Scale", selection: $showPackets) {
                    Text("Bytes/s").tag(false)
                    Text("Packets/s").tag(true)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .controlSize(.small)
                .fixedSize()
            }

            HStack(alignment: .center, spacing: 8) {
                Canvas { context, size in
                    let plotWidth = max(1, size.width)
                    let plotHeight = max(1, size.height - 8)
                    let originY: CGFloat = 4

                    // Horizontal hairline gridlines (0%, 50%, 100%)
                    for step in [0.0, 0.5, 1.0] {
                        let y = originY + plotHeight * (1.0 - step)
                        var gridPath = Path()
                        gridPath.move(to: CGPoint(x: 0, y: y))
                        gridPath.addLine(to: CGPoint(x: plotWidth, y: y))
                        context.stroke(
                            gridPath,
                            with: .color(Color.primary.opacity(step == 0 ? 0.14 : 0.07)),
                            style: StrokeStyle(lineWidth: 0.75, dash: step == 0 ? [] : [3, 3])
                        )
                    }

                    guard samples.count >= 2 else { return }
                    let maxVal = peakValue
                    let capacity = 90
                    let startOffset = max(0, capacity - samples.count)

                    func point(index: Int, value: Double) -> CGPoint {
                        let xSlot = Double(startOffset + index) / Double(capacity - 1)
                        let x = CGFloat(xSlot) * plotWidth
                        let norm = min(1.0, max(0.0, value / maxVal))
                        let y = originY + plotHeight * CGFloat(1.0 - norm)
                        return CGPoint(x: x, y: y)
                    }

                    // Draw RX first (emerald), then TX (blue)
                    drawSeries(
                        context: context,
                        points: samples.enumerated().map { idx, s in
                            point(index: idx, value: showPackets ? s.rxPacketsPerSec : s.rxBytesPerSec)
                        },
                        baselineY: originY + plotHeight,
                        color: InstrumentTheme.rxColor
                    )

                    drawSeries(
                        context: context,
                        points: samples.enumerated().map { idx, s in
                            point(index: idx, value: showPackets ? s.txPacketsPerSec : s.txBytesPerSec)
                        },
                        baselineY: originY + plotHeight,
                        color: InstrumentTheme.txColor
                    )
                }
                .frame(height: 132)

                // Right-side scale labels (never wrap onto multiple lines)
                VStack(alignment: .trailing) {
                    Text(formatScale(peakValue))
                        .lineLimit(1)
                    Spacer()
                    Text(formatScale(peakValue * 0.5))
                        .lineLimit(1)
                    Spacer()
                    Text("0")
                        .lineLimit(1)
                }
                .font(.system(size: 10, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(minWidth: 72, maxWidth: 82, minHeight: 128, maxHeight: 128, alignment: .trailing)
            }
        }
    }

    private func drawSeries(context: GraphicsContext, points: [CGPoint], baselineY: CGFloat, color: Color) {
        guard let first = points.first, let last = points.last else { return }

        var strokePath = Path()
        strokePath.move(to: first)
        for pt in points.dropFirst() {
            strokePath.addLine(to: pt)
        }

        var fillPath = strokePath
        fillPath.addLine(to: CGPoint(x: last.x, y: baselineY))
        fillPath.addLine(to: CGPoint(x: first.x, y: baselineY))
        fillPath.closeSubpath()

        context.fill(
            fillPath,
            with: .linearGradient(
                Gradient(colors: [color.opacity(0.22), color.opacity(0.01)]),
                startPoint: CGPoint(x: 0, y: 0),
                endPoint: CGPoint(x: 0, y: baselineY)
            )
        )
        context.stroke(strokePath, with: .color(color), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
    }

    private var latestTXFormatted: String {
        guard let s = latestSample else { return showPackets ? "0.0 pkt/s" : "0 B/s" }
        return showPackets ? MetricFormatter.packetRate(s.txPacketsPerSec) : MetricFormatter.rate(s.txBytesPerSec)
    }

    private var latestRXFormatted: String {
        guard let s = latestSample else { return showPackets ? "0.0 pkt/s" : "0 B/s" }
        return showPackets ? MetricFormatter.packetRate(s.rxPacketsPerSec) : MetricFormatter.rate(s.rxBytesPerSec)
    }

    private func formatScale(_ val: Double) -> String {
        if showPackets {
            return String(format: "%.0f/s", val)
        }
        return MetricFormatter.rate(val)
    }
}
