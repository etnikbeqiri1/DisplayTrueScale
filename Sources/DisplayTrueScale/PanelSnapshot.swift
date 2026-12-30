import AppKit
import SwiftUI

enum PanelSnapshotError: Error {
    case renderingFailed
}

enum PanelSnapshot {
    private static let offscreenOrigin = NSPoint(x: -20000, y: -20000)

    static func write(to url: URL, store: DisplayStore, expandsAdvanced: Bool) throws {
        let scale: CGFloat = 2
        let view = NSHostingView(rootView: PanelView(store: store, expandsAdvanced: expandsAdvanced).environment(\.colorScheme, .dark))
        view.appearance = NSAppearance(named: .darkAqua)
        let size = view.fittingSize
        let window = NSWindow(
            contentRect: NSRect(origin: offscreenOrigin, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(srgbRed: 0.13, green: 0.13, blue: 0.15, alpha: 1)
        window.contentView = view
        view.wantsLayer = true
        window.orderFrontRegardless()
        window.displayIfNeeded()
        CATransaction.flush()
        guard let layer = view.layer,
              let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: Int(size.width * scale),
                pixelsHigh: Int(size.height * scale),
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
              ),
              let context = NSGraphicsContext(bitmapImageRep: bitmap) else { throw PanelSnapshotError.renderingFailed }
        context.cgContext.setFillColor(window.backgroundColor.cgColor)
        context.cgContext.fill(CGRect(x: 0, y: 0, width: size.width * scale, height: size.height * scale))
        context.cgContext.translateBy(x: 0, y: size.height * scale)
        context.cgContext.scaleBy(x: scale, y: -scale)
        layer.render(in: context.cgContext)
        guard let data = bitmap.representation(using: .png, properties: [:]) else { throw PanelSnapshotError.renderingFailed }
        try data.write(to: url)
    }
}
