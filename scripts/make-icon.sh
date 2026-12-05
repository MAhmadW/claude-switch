#!/usr/bin/env bash
# Draws the app icon and writes ClaudeSwitch/Resources/AppIcon.icns.
#
#   scripts/make-icon.sh                 write the .icns file
#   scripts/make-icon.sh preview.png     also save the largest size as a PNG
#
# The icon is the menu bar picture, in charcoal on a white plate. The .icns
# file is committed, so a normal build does not need this script. Run it
# again after changing the drawing below.
set -euo pipefail
cd "$(dirname "$0")/.."

work=$(mktemp -d "${TMPDIR:-/tmp}/claude-switch-icon.XXXXXX")
trap 'rm -rf "$work"' EXIT
iconset=$work/AppIcon.iconset
mkdir "$iconset"

cat > "$work/draw.swift" <<'SWIFT'
import AppKit

let charcoal = NSColor(srgbRed: 0.16, green: 0.16, blue: 0.18, alpha: 1)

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
    let plateRect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let plate = CGPath(roundedRect: plateRect, cornerWidth: 185, cornerHeight: 185, transform: nil)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10), blur: 24,
                      color: NSColor.black.withAlphaComponent(0.3).cgColor)
    context.addPath(plate)
    context.setFillColor(NSColor.white.cgColor)
    context.fillPath()
    context.restoreGState()

    // A faint edge, so the white plate does not vanish on a white window.
    context.addPath(CGPath(roundedRect: plateRect.insetBy(dx: 3, dy: 3),
                           cornerWidth: 182, cornerHeight: 182, transform: nil))
    context.setStrokeColor(charcoal.withAlphaComponent(0.22).cgColor)
    context.setLineWidth(6)
    context.strokePath()

    // The menu bar picture, in a square of side g in the middle of the plate.
    // The proportions are those of ClaudeSwitch/Views/MenuBarIcon.swift:
    // change the two together.
    let g: CGFloat = 600
    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: 512 - g / 2 + x * g, y: 512 - g / 2 + y * g)
    }

    context.beginTransparencyLayer(auxiliaryInfo: nil)
    context.setStrokeColor(charcoal.cgColor)
    context.setLineCap(.round)
    context.setLineJoin(.round)

    // The asterisk: eight rays with round ends, alternately long and short,
    // turned slightly.
    let center = point(0.42, 0.58)
    context.setLineWidth(0.14 * g)
    for index in 0..<8 {
        let angle = CGFloat(index) * (.pi / 4) + (.pi / 16)
        let length = g * (index % 2 == 0 ? 0.35 : 0.29)
        context.move(to: center)
        context.addLine(to: CGPoint(x: center.x + cos(angle) * length, y: center.y + sin(angle) * length))
    }
    context.strokePath()

    // The switch arrows lie over the asterisk's lower right: the upper one
    // points left, the lower one right. The upper arrowhead covers the end of
    // the ray it crosses, so no stray piece is left over. They are drawn by
    // hand because Apple's symbols may not be used in app icons.
    func arrows() {
        let head: CGFloat = 0.09
        for (y, tail, tip) in [(0.40, 0.90, 0.575), (0.18, 0.61, 0.935)] as [(CGFloat, CGFloat, CGFloat)] {
            let back = tip > tail ? -head : head
            context.move(to: point(tail, y))
            context.addLine(to: point(tip, y))
            context.move(to: point(tip + back, y + head))
            context.addLine(to: point(tip, y))
            context.addLine(to: point(tip + back, y - head))
        }
    }

    // A thin outline keeps the arrows apart from the rays: erase a slightly
    // fatter copy of the arrows from the layer, then draw the arrows.
    let width = 0.064 * g
    let outline = 0.034 * g
    context.setBlendMode(.clear)
    context.setLineWidth(width + 2 * outline)
    arrows()
    context.strokePath()
    context.setBlendMode(.normal)
    context.setLineWidth(width)
    arrows()
    context.strokePath()
    context.endTransparencyLayer()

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
