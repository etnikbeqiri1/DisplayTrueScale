import AppKit

enum Icon {
    private static let grid: CGFloat = 18

    static func statusImage() -> NSImage {
        let image = NSImage(size: NSSize(width: grid, height: grid), flipped: false) { rect in
            drawGlyph(in: rect, lineWidth: 1.35, color: .black)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Displays"
        return image
    }

    static func writeIconset(to directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for points in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let suffix = scale == 1 ? "" : "@2x"
                let url = directory.appendingPathComponent("icon_\(points)x\(points)\(suffix).png")
                try appIcon(pixels: points * scale).write(to: url)
            }
        }
    }

    private static func appIcon(pixels: Int) -> Data {
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixels,
            pixelsHigh: pixels,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let side = CGFloat(pixels)
        let tile = NSRect(x: side * 0.098, y: side * 0.098, width: side * 0.804, height: side * 0.804)
        let shape = NSBezierPath(roundedRect: tile, xRadius: side * 0.181, yRadius: side * 0.181)
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
        shadow.shadowBlurRadius = side * 0.022
        shadow.shadowOffset = NSSize(width: 0, height: -side * 0.01)
        NSGraphicsContext.saveGraphicsState()
        shadow.set()
        NSColor.black.setFill()
        shape.fill()
        NSGraphicsContext.restoreGraphicsState()
        let gradient = NSGradient(
            starting: NSColor(srgbRed: 0.36, green: 0.52, blue: 1.0, alpha: 1),
            ending: NSColor(srgbRed: 0.20, green: 0.16, blue: 0.62, alpha: 1)
        )
        gradient?.draw(in: shape, angle: -90)
        let glyph = tile.insetBy(dx: tile.width * 0.17, dy: tile.height * 0.17)
        drawGlyph(in: glyph, lineWidth: 1.5, color: .white)
        NSGraphicsContext.restoreGraphicsState()
        return bitmap.representation(using: .png, properties: [:]) ?? Data()
    }

    private static func drawGlyph(in rect: NSRect, lineWidth: CGFloat, color: NSColor) {
        let unit = min(rect.width, rect.height) / grid
        let point = { (x: CGFloat, y: CGFloat) in NSPoint(x: rect.minX + x * unit, y: rect.minY + y * unit) }
        color.setStroke()
        color.setFill()

        let screenOrigin = point(1.75, 5.2)
        let screen = NSBezierPath(
            roundedRect: NSRect(x: screenOrigin.x, y: screenOrigin.y, width: 14.5 * unit, height: 10.3 * unit),
            xRadius: 2.4 * unit,
            yRadius: 2.4 * unit
        )
        screen.lineWidth = lineWidth * unit
        screen.stroke()

        let stand = NSBezierPath()
        stand.move(to: point(9, 5.2))
        stand.line(to: point(9, 2.6))
        stand.move(to: point(5.8, 2.6))
        stand.line(to: point(12.2, 2.6))
        stand.lineWidth = lineWidth * unit
        stand.lineCapStyle = .round
        stand.stroke()

        let center = point(9, 10.35)
        let radius = 2.55 * unit
        let ring = NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        ring.lineWidth = lineWidth * unit * 0.8
        ring.stroke()
        let half = NSBezierPath()
        half.move(to: NSPoint(x: center.x, y: center.y + radius))
        half.appendArc(withCenter: center, radius: radius, startAngle: 90, endAngle: 270)
        half.close()
        half.fill()
    }
}
