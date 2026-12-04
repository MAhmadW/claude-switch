import AppKit

/// The picture in the menu bar: a Claude-style asterisk with a small pair of
/// switch arrows at the bottom right.
///
/// It is drawn in code, so there is no image file to keep in sync, and it is a
/// template image: macOS uses only its shape and paints it in whatever colour
/// suits the menu bar, dark or light.
///
/// The app icon repeats this shape. It is drawn by scripts/make-icon.sh, so
/// change the two together.
enum MenuBarIcon {
    /// Menu bar pictures are 18 points tall.
    static let side: CGFloat = 18

    static let image: NSImage = {
        let image = make(side: side)
        image.accessibilityDescription = "Claude Switch"
        return image
    }()

    static func make(side: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            let s = rect.width

            // The asterisk: eight rays with round ends, alternately long and
            // short, turned slightly and moved up and left to leave the
            // bottom right corner for the arrows.
            let center = CGPoint(x: s * 0.42, y: s * 0.58)
            let rays = NSBezierPath()
            rays.lineWidth = s * 0.14
            rays.lineCapStyle = .round
            for index in 0..<8 {
                let angle = CGFloat(index) * (.pi / 4) + (.pi / 16)
                let length = s * (index.isMultiple(of: 2) ? 0.35 : 0.29)
                rays.move(to: center)
                rays.line(to: CGPoint(x: center.x + cos(angle) * length, y: center.y + sin(angle) * length))
            }
            NSColor.black.setStroke()
            rays.stroke()

            // The badge: first erase a disc from the rays so the arrows get a
            // clear margin, then draw the arrows inside it.
            let badge = NSRect(x: s * 0.50, y: 0, width: s * 0.50, height: s * 0.50)
            context.saveGState()
            context.setBlendMode(.clear)
            context.fillEllipse(in: badge.insetBy(dx: -s * 0.05, dy: -s * 0.05))
            context.restoreGState()

            let weight = NSImage.SymbolConfiguration(pointSize: s * 0.46, weight: .black)
            if let arrows = NSImage(systemSymbolName: "arrow.left.arrow.right", accessibilityDescription: nil)?
                .withSymbolConfiguration(weight) {
                let scale = min(badge.width / arrows.size.width, badge.height / arrows.size.height)
                let size = NSSize(width: arrows.size.width * scale, height: arrows.size.height * scale)
                let origin = NSPoint(x: badge.midX - size.width / 2, y: badge.midY - size.height / 2)
                arrows.draw(in: NSRect(origin: origin, size: size), from: .zero, operation: .sourceOver, fraction: 1)
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    /// A PNG of the picture, enlarged, as it looks on a light and on a dark
    /// menu bar. Only for looking at it closely; see `--render-icon`.
    static func previewPNG(scale: CGFloat) -> Data? {
        let pixels = Int(side * scale)
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels * 2, pixelsHigh: pixels,
                                            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }

        let glyph = make(side: side)
        let light = NSRect(x: 0, y: 0, width: pixels, height: pixels)
        let dark = light.offsetBy(dx: CGFloat(pixels), dy: 0)

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        NSColor(white: 0.90, alpha: 1).setFill()
        light.fill()
        glyph.draw(in: light)
        NSColor(white: 0.14, alpha: 1).setFill()
        dark.fill()
        tinted(glyph, with: .white).draw(in: dark)
        context.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()

        return bitmap.representation(using: .png, properties: [:])
    }

    /// The same shape in another colour, which is what macOS does with a
    /// template image.
    private static func tinted(_ image: NSImage, with color: NSColor) -> NSImage {
        NSImage(size: image.size, flipped: false) { rect in
            image.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
    }
}
