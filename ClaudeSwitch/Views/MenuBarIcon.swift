import AppKit

/// The picture in the menu bar: a Claude-style asterisk with a pair of switch
/// arrows laid over its lower right.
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
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: y * s) }

            context.setStrokeColor(NSColor.black.cgColor)
            context.setLineCap(.round)
            context.setLineJoin(.round)

            // The asterisk: eight rays with round ends, alternately long and
            // short, turned slightly.
            let center = point(0.42, 0.58)
            context.setLineWidth(s * 0.14)
            for index in 0..<8 {
                let angle = CGFloat(index) * (.pi / 4) + (.pi / 16)
                let length = s * (index.isMultiple(of: 2) ? 0.35 : 0.29)
                context.move(to: center)
                context.addLine(to: CGPoint(x: center.x + cos(angle) * length, y: center.y + sin(angle) * length))
            }
            context.strokePath()

            // The switch arrows lie over the asterisk's lower right: the upper
            // one points left, the lower one right. The upper arrowhead covers
            // the end of the ray it crosses, so no stray piece is left over.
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

            // A thin clear outline keeps the arrows apart from the rays: erase
            // a slightly fatter copy of the arrows, then draw the arrows.
            let width = s * 0.064
            let outline = s * 0.034
            context.setBlendMode(.clear)
            context.setLineWidth(width + 2 * outline)
            arrows()
            context.strokePath()
            context.setBlendMode(.normal)
            context.setLineWidth(width)
            arrows()
            context.strokePath()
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
