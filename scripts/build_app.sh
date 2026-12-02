#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="AWDL Monitor"
BUNDLE_DIR="$ROOT_DIR/dist/${APP_NAME}.app"
CONTENTS_DIR="$BUNDLE_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

cd "$ROOT_DIR"

if [[ "${1:-}" == "--native-only" ]]; then
    echo "==> Building AWDLMonitor (native arch release)..."
    swift build -c release
    BIN_PATH="$(swift build -c release --show-bin-path)/AWDLMonitor"
else
    echo "==> Building AWDLMonitor (Universal x86_64 + arm64 via SwiftPM + lipo)..."
    swift build -c release --arch x86_64
    swift build -c release --arch arm64
    X64_BIN="$(swift build -c release --arch x86_64 --show-bin-path)/AWDLMonitor"
    ARM64_BIN="$(swift build -c release --arch arm64 --show-bin-path)/AWDLMonitor"
    mkdir -p "$ROOT_DIR/.build/universal-release"
    BIN_PATH="$ROOT_DIR/.build/universal-release/AWDLMonitor"
    lipo -create "$X64_BIN" "$ARM64_BIN" -output "$BIN_PATH"
fi

if [[ -z "$BIN_PATH" || ! -x "$BIN_PATH" ]]; then
    echo "Error: compiled binary not found"
    exit 1
fi

echo "==> Packaging ${APP_NAME}.app..."
rm -rf "$BUNDLE_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$BIN_PATH" "$MACOS_DIR/AWDLMonitor"
chmod +x "$MACOS_DIR/AWDLMonitor"

# Generate crisp vector macOS app icon (.icns)
ICONSET_DIR="$ROOT_DIR/.build/AppIcon.iconset"
rm -rf "$ICONSET_DIR"
mkdir -p "$ICONSET_DIR"

swift - "$ICONSET_DIR" <<'SWIFT'
import AppKit
import Foundation

let outDir = CommandLine.arguments[1]
let sizes: [(Int, String)] = [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"),
    (1024, "icon_512x512@2x.png")
]

func renderIcon(px: Int) -> Data? {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: px,
        pixelsHigh: px,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let rect = NSRect(x: 0, y: 0, width: px, height: px)
    let s = CGFloat(px)

    // Rounded dark instrument squircle
    let inset = s * 0.08
    let bgRect = rect.insetBy(dx: inset, dy: inset)
    let bgPath = NSBezierPath(roundedRect: bgRect, xRadius: s * 0.19, yRadius: s * 0.19)
    let grad = NSGradient(colors: [
        NSColor(calibratedRed: 0.11, green: 0.13, blue: 0.16, alpha: 1.0),
        NSColor(calibratedRed: 0.07, green: 0.08, blue: 0.10, alpha: 1.0)
    ])!
    grad.draw(in: bgPath, angle: -90)

    NSColor(white: 1.0, alpha: 0.14).setStroke()
    bgPath.lineWidth = max(1.0, s * 0.012)
    bgPath.stroke()

    // Subtle concentric RF rings
    let center = NSPoint(x: s * 0.5, y: s * 0.46)
    for (idx, radiusFactor) in [0.14, 0.24, 0.34].enumerated() {
        let r = s * radiusFactor
        let arc = NSBezierPath()
        arc.appendArc(withCenter: center, radius: r, startAngle: 25, endAngle: 155)
        let alpha = idx == 0 ? 0.95 : (idx == 1 ? 0.65 : 0.38)
        NSColor(calibratedRed: 0.18, green: 0.80, blue: 0.48, alpha: alpha).setStroke()
        arc.lineWidth = max(1.5, s * 0.036)
        arc.lineCapStyle = .round
        arc.stroke()
    }

    // Center node dot + baseline TX/RX pulse line
    let dotR = s * 0.045
    let dot = NSBezierPath(ovalIn: NSRect(x: center.x - dotR, y: center.y - dotR, width: dotR * 2, height: dotR * 2))
    NSColor(calibratedRed: 0.12, green: 0.58, blue: 0.98, alpha: 1.0).setFill()
    dot.fill()

    let pulse = NSBezierPath()
    pulse.move(to: NSPoint(x: s * 0.22, y: s * 0.26))
    pulse.line(to: NSPoint(x: s * 0.36, y: s * 0.26))
    pulse.line(to: NSPoint(x: s * 0.43, y: s * 0.34))
    pulse.line(to: NSPoint(x: s * 0.50, y: s * 0.20))
    pulse.line(to: NSPoint(x: s * 0.58, y: s * 0.31))
    pulse.line(to: NSPoint(x: s * 0.64, y: s * 0.26))
    pulse.line(to: NSPoint(x: s * 0.78, y: s * 0.26))
    NSColor(calibratedRed: 0.12, green: 0.58, blue: 0.98, alpha: 0.95).setStroke()
    pulse.lineWidth = max(1.5, s * 0.028)
    pulse.lineCapStyle = .round
    pulse.lineJoinStyle = .round
    pulse.stroke()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

for (px, filename) in sizes {
    if let data = renderIcon(px: px) {
        let url = URL(fileURLWithPath: outDir).appendingPathComponent(filename)
        try data.write(to: url)
    }
}
SWIFT

iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/AppIcon.icns"

cat > "$CONTENTS_DIR/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>AWDLMonitor</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.hackintosh.AWDLMonitor</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>AWDL Monitor</string>
    <key>CFBundleDisplayName</key>
    <string>AWDL Monitor</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>12.0</string>
    <key>LSArchitecturePriority</key>
    <array>
        <string>x86_64</string>
        <string>arm64</string>
    </array>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSLocalNetworkUsageDescription</key>
    <string>AWDL Monitor discovers AirDrop, Continuity, AirPlay, and peer-to-peer AWDL devices on your local wireless interfaces.</string>
    <key>NSBluetoothAlwaysUsageDescription</key>
    <string>AWDL Monitor checks Bluetooth Low Energy readiness required for AirDrop and Continuity discovery.</string>
    <key>NSBonjourServices</key>
    <array>
        <string>_airdrop._tcp</string>
        <string>_companion-link._tcp</string>
        <string>_rdlink._tcp</string>
        <string>_airplay._tcp</string>
        <string>_raop._tcp</string>
        <string>_awdlmon._tcp</string>
    </array>
</dict>
</plist>
PLIST

echo "==> Ad-hoc signing app bundle..."
xattr -cr "$BUNDLE_DIR"
codesign --force --deep --sign - "$BUNDLE_DIR"
codesign --verify --deep --strict "$BUNDLE_DIR"

echo "==> Creating transfer-safe ZIP and DMG..."
ZIP_PATH="$ROOT_DIR/dist/AWDL-Monitor-macOS.zip"
DMG_PATH="$ROOT_DIR/dist/AWDL-Monitor.dmg"
rm -f "$ZIP_PATH" "$DMG_PATH"
ditto -c -k --sequesterRsrc --keepParent "$BUNDLE_DIR" "$ZIP_PATH"

# Retry hdiutil on headless CI runners where Spotlight/APFS can briefly hold locks
for attempt in 1 2 3 4 5; do
    if hdiutil create -volname "AWDL Monitor" -srcfolder "$BUNDLE_DIR" -ov -format UDZO "$DMG_PATH" >/dev/null; then
        break
    fi
    echo "hdiutil attempt $attempt failed, retrying in 3s..."
    rm -f "$DMG_PATH"
    sleep 3
done

if [[ ! -f "$DMG_PATH" ]]; then
    echo "Error: failed to create DMG at $DMG_PATH"
    exit 1
fi

echo "==> Done:"
echo "    App: $BUNDLE_DIR"
echo "    ZIP: $ZIP_PATH"
echo "    DMG: $DMG_PATH"
