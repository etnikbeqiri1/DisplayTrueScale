import AppKit
import CoreGraphics

struct Display {
    let id: CGDirectDisplayID
    let key: String
    let name: String
    let isBuiltin: Bool
    let isMain: Bool
    let vendor: UInt32
    let model: UInt32
    let modes: [DisplayMode]
    let currentModeNumber: Int32
    let colorFormats: [ColorFormat]
    let currentColorFormat: ColorFormat?

    private static let aspectTolerance = 0.02

    var modeUnlock: DisplayOverride? {
        let native = modes.filter(\.isNative).map(\.signature)
        let candidates = native.isEmpty ? modes.filter { !$0.resolution.isHiDPI && !$0.isUnlisted }.map(\.signature) : native
        guard !isBuiltin, let panel = candidates.max(by: { $0.pixelWidth * $0.pixelHeight < $1.pixelWidth * $1.pixelHeight }) else { return nil }
        return DisplayOverride(vendor: vendor, product: model, nativeWidth: panel.pixelWidth, nativeHeight: panel.pixelHeight)
    }

    var currentMode: DisplayMode? {
        modes.first { $0.number == currentModeNumber }
    }

    var resolutions: [Resolution] {
        var seen = Set<Resolution>()
        return modes
            .map(\.resolution)
            .filter { seen.insert($0).inserted }
            .sorted { ($0.pointWidth, $0.pointHeight) > ($1.pointWidth, $1.pointHeight) }
    }

    func matchesPanelShape(_ resolution: Resolution) -> Bool {
        let native = modes.filter(\.isNative).map(\.resolution.aspectRatio)
        let reference = native.isEmpty ? [currentMode?.resolution.aspectRatio].compactMap { $0 } : native
        guard !reference.isEmpty else { return true }
        return reference.contains { abs($0 - resolution.aspectRatio) / $0 < Self.aspectTolerance }
    }

    func modes(for resolution: Resolution) -> [DisplayMode] {
        modes
            .filter { $0.resolution == resolution }
            .sorted { $0.signature.refreshRate > $1.signature.refreshRate }
    }

    func mode(matching signature: ModeSignature) -> DisplayMode? {
        modes.first { $0.signature == signature }
    }

    func bestMode(for resolution: Resolution, preferredRefresh: Int) -> DisplayMode? {
        let candidates = modes(for: resolution)
        return candidates.first { $0.signature.refreshRate == preferredRefresh } ?? candidates.first
    }
}

enum DisplayCatalog {
    private enum ModeLayout {
        static let length: Int32 = 0xD4
        static let capacity = 256
        static let number = 0x00
        static let pointWidth = 0x08
        static let pointHeight = 0x0C
        static let refreshRate = 0x24
        static let ioFlags = 0xC0
        static let pixelWidth = 0xC8
        static let pixelHeight = 0xCC
        static let density = 0xD0
    }

    private enum ModeFlag {
        static let valid: UInt32 = 0x1
        static let safe: UInt32 = 0x2
        static let mirroringOnly: UInt32 = 0x200000
        static let native: UInt32 = 0x2000000
    }

    private static let minimumPointWidth = 640

    static func onlineDisplays() -> [Display] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 32)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(UInt32(ids.count), &ids, &count) == .success else { return [] }
        var usedKeys: [String: Int] = [:]
        return ids[0..<Int(count)].map { id in
            let baseKey = String(format: "%x-%x-%x", CGDisplayVendorNumber(id), CGDisplayModelNumber(id), CGDisplaySerialNumber(id))
            let occurrence = (usedKeys[baseKey] ?? 0) + 1
            usedKeys[baseKey] = occurrence
            let currentMode = ModeSwitcher.currentModeNumber(id)
            let formats = colorFormats(of: id, mode: currentMode)
            return Display(
                id: id,
                key: occurrence == 1 ? baseKey : "\(baseKey)#\(occurrence)",
                name: name(of: id),
                isBuiltin: CGDisplayIsBuiltin(id) != 0,
                isMain: CGDisplayIsMain(id) != 0,
                vendor: CGDisplayVendorNumber(id),
                model: CGDisplayModelNumber(id),
                modes: modes(of: id),
                currentModeNumber: currentMode,
                colorFormats: formats.all,
                currentColorFormat: formats.current
            )
        }
    }

    static func infoDictionary(of id: CGDirectDisplayID) -> [String: Any] {
        CoreDisplay_DisplayCreateInfoDictionary(id)?.takeRetainedValue() as? [String: Any] ?? [:]
    }

    private static func colorFormats(of id: CGDirectDisplayID, mode: Int32) -> (all: [ColorFormat], current: ColorFormat?) {
        let capacity = 64
        let stride = 16
        let buffer = UnsafeMutableRawPointer.allocate(byteCount: capacity * stride, alignment: 8)
        defer { buffer.deallocate() }
        buffer.initializeMemory(as: UInt8.self, repeating: 0, count: capacity * stride)
        var count = Int32(capacity)
        var currentIndex: Int32 = -1
        guard SLSGetDisplayOutputModeLinkDescriptions(id, mode, buffer, &count, &currentIndex) == 0, count > 0 else { return ([], nil) }
        let formats = (0..<Int(count)).map { index in
            let field = { (offset: Int) in Int(buffer.load(fromByteOffset: index * stride + offset, as: UInt32.self)) }
            return ColorFormat(bitDepth: field(0), range: field(4), transfer: field(8), encoding: field(12))
        }
        return (formats, formats.indices.contains(Int(currentIndex)) ? formats[Int(currentIndex)] : nil)
    }

    private static func name(of id: CGDirectDisplayID) -> String {
        let screen = NSScreen.screens.first {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id
        }
        if let screen { return screen.localizedName }
        let names = infoDictionary(of: id)["DisplayProductName"] as? [String: String]
        return names?["en_US"] ?? names?.values.first ?? "Display \(id)"
    }

    private static func listedSignatures(of id: CGDirectDisplayID) -> Set<ModeSignature> {
        let options = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
        let modes = CGDisplayCopyAllDisplayModes(id, options) as? [CGDisplayMode] ?? []
        return Set(modes.flatMap { mode in
            [mode.refreshRate.rounded(.down), mode.refreshRate.rounded()].map {
                ModeSignature(
                    pointWidth: mode.width,
                    pointHeight: mode.height,
                    pixelWidth: mode.pixelWidth,
                    pixelHeight: mode.pixelHeight,
                    refreshRate: Int($0)
                )
            }
        })
    }

    private static func modes(of id: CGDirectDisplayID) -> [DisplayMode] {
        var count: Int32 = 0
        guard CGSGetNumberOfDisplayModes(id, &count) == 0, count > 0 else { return [] }
        let listed = listedSignatures(of: id)
        let buffer = UnsafeMutableRawPointer.allocate(byteCount: ModeLayout.capacity, alignment: 8)
        defer { buffer.deallocate() }
        var seen = Set<ModeSignature>()
        var modes: [DisplayMode] = []
        for index in 0..<count {
            buffer.initializeMemory(as: UInt8.self, repeating: 0, count: ModeLayout.capacity)
            guard CGSGetDisplayModeDescriptionOfLength(id, index, buffer, ModeLayout.length) == 0 else { continue }
            let flags = buffer.load(fromByteOffset: ModeLayout.ioFlags, as: UInt32.self)
            guard flags & ModeFlag.valid != 0, flags & ModeFlag.safe != 0 else { continue }
            let density = buffer.load(fromByteOffset: ModeLayout.density, as: Float.self)
            let signature = ModeSignature(
                pointWidth: Int(buffer.load(fromByteOffset: ModeLayout.pointWidth, as: UInt32.self)),
                pointHeight: Int(buffer.load(fromByteOffset: ModeLayout.pointHeight, as: UInt32.self)),
                pixelWidth: Int(buffer.load(fromByteOffset: ModeLayout.pixelWidth, as: UInt32.self)),
                pixelHeight: Int(buffer.load(fromByteOffset: ModeLayout.pixelHeight, as: UInt32.self)),
                refreshRate: Int(buffer.load(fromByteOffset: ModeLayout.refreshRate, as: UInt32.self))
            )
            guard signature.pointWidth >= minimumPointWidth, signature.pointHeight > 0 else { continue }
            guard signature.pixelWidth == Int((Float(signature.pointWidth) * density).rounded()) else { continue }
            guard seen.insert(signature).inserted else { continue }
            modes.append(DisplayMode(
                number: buffer.load(fromByteOffset: ModeLayout.number, as: Int32.self),
                signature: signature,
                isUnlisted: flags & ModeFlag.mirroringOnly != 0 || !listed.contains(signature),
                isNative: flags & ModeFlag.native != 0
            ))
        }
        return modes
    }
}
