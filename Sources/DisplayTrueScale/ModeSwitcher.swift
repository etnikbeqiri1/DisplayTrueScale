import CoreGraphics

enum ModeSwitcher {
    static func currentModeNumber(_ display: CGDirectDisplayID) -> Int32 {
        var number: Int32 = -1
        _ = CGSGetCurrentDisplayMode(display, &number)
        return number
    }

    @discardableResult
    static func select(_ mode: Int32, on display: CGDirectDisplayID) -> Bool {
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success else { return false }
        guard CGSConfigureDisplayMode(config, display, mode) == 0 else {
            CGCancelDisplayConfiguration(config)
            return false
        }
        return CGCompleteDisplayConfiguration(config, .permanently) == .success
    }

    @discardableResult
    static func select(_ format: ColorFormat, on display: CGDirectDisplayID) -> Bool {
        let depthAndRange = UInt64(format.bitDepth) | UInt64(format.range) << 32
        let transferAndEncoding = UInt64(format.transfer) | UInt64(format.encoding) << 32
        return SLSSetDisplayOutputMode(display, depthAndRange, transferAndEncoding) == 0
    }
}
