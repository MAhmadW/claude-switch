#!/usr/bin/env bash
# Draws the app icon and writes ClaudeSwitch/Resources/AppIcon.icns.
#
#   scripts/make-icon.sh                 write the .icns file
#   scripts/make-icon.sh preview.png     also save the largest size as a PNG
#
# The .icns file is committed, so a normal build does not need this script.
# Run it again after changing the drawing below.
set -euo pipefail
cd "$(dirname "$0")/.."

work=$(mktemp -d "${TMPDIR:-/tmp}/claude-switch-icon.XXXXXX")
trap 'rm -rf "$work"' EXIT
iconset=$work/AppIcon.iconset
mkdir "$iconset"

cat > "$work/draw.swift" <<'SWIFT'
import AppKit

/// Draws the icon at one pixel size. All coordinates are on a 1024-unit grid
/// and scaled down, so every size is drawn fresh rather than shrunk.
func icon(pixels: Int) -> NSBitmapImageRep {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                  bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let graphics = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = graphics
    let context = graphics.cgContext
    context.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)

    // The plate. macOS app icons are a rounded square of 824 units centred on
    // the canvas, with a soft shadow underneath.
    let plate = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824),
                       cornerWidth: 185, cornerHeight: 185, transform: nil)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10), blur: 24,
                      color: NSColor.black.withAlphaComponent(0.3).cgColor)
    context.addPath(plate)
    context.setFillColor(NSColor.black.cgColor)
    context.fillPath()
    context.restoreGState()

    // Teal at the top left to indigo at the bottom right.
    context.saveGState()
    context.addPath(plate)
    context.clip()
    let colors = [NSColor(srgbRed: 0.09, green: 0.72, blue: 0.65, alpha: 1).cgColor,
                  NSColor(srgbRed: 0.26, green: 0.22, blue: 0.79, alpha: 1).cgColor] as CFArray
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: [0, 1])!
    context.drawLinearGradient(gradient, start: CGPoint(x: 100, y: 924), end: CGPoint(x: 924, y: 100), options: [])
    context.restoreGState()

    // Two arrows passing each other: the switch. The lower one is slightly
    // fainter, like the account that is not active.
    func arrow(from tail: CGPoint, to tip: CGPoint, opacity: CGFloat) {
        let head: CGFloat = 120
        let back: CGFloat = tip.x > tail.x ? -head : head
        context.setStrokeColor(NSColor.white.withAlphaComponent(opacity).cgColor)
        context.setLineWidth(76)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.move(to: tail)
        context.addLine(to: tip)
        context.move(to: CGPoint(x: tip.x + back, y: tip.y + head))
        context.addLine(to: tip)
        context.addLine(to: CGPoint(x: tip.x + back, y: tip.y - head))
        context.strokePath()
    }
    arrow(from: CGPoint(x: 290, y: 640), to: CGPoint(x: 734, y: 640), opacity: 1)
    arrow(from: CGPoint(x: 734, y: 384), to: CGPoint(x: 290, y: 384), opacity: 0.78)

    graphics.flushGraphics()
    NSGraphicsContext.restoreGraphicsState()
    return bitmap
}

// The sizes an .icns file holds: each point size at 1x and at 2x.
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = scale == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@2x.png"
        let png = icon(pixels: points * scale).representation(using: .png, properties: [:])!
        try! png.write(to: folder.appendingPathComponent(name))
    }
}
SWIFT

swift "$work/draw.swift" "$iconset"
iconutil --convert icns --output ClaudeSwitch/Resources/AppIcon.icns "$iconset"
echo "Wrote ClaudeSwitch/Resources/AppIcon.icns"

if [ $# -gt 0 ]; then
  cp "$iconset/icon_512x512@2x.png" "$1"
  echo "Wrote $1"
fi
