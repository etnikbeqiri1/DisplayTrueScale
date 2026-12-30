import CoreGraphics
import Foundation
import IOKit

enum BrightnessKind {
    case native
    case ddc
    case software
}

protocol BrightnessBackend: AnyObject {
    var kind: BrightnessKind { get }
    var level: Double { get }
    func setLevel(_ level: Double)
}

final class NativeBrightness: BrightnessBackend {
    let kind = BrightnessKind.native
    private let display: CGDirectDisplayID
    private var lastLevel = 1.0

    init(display: CGDirectDisplayID) {
        self.display = display
    }

    var level: Double {
        DisplayServices.brightness(display) ?? lastLevel
    }

    func setLevel(_ level: Double) {
        lastLevel = level
        DisplayServices.setBrightness(display, level)
    }
}

final class DDCBrightness: BrightnessBackend {
    private enum Wire {
        static let chipAddress: UInt32 = 0x37
        static let dataAddress: UInt32 = 0x51
        static let hostAddress: UInt8 = 0x6E
        static let brightnessCode: UInt8 = 0x10
        static let settle: useconds_t = 40_000
        static let readAttempts = 4
        static let writeRepeats = 2
    }

    let kind = BrightnessKind.ddc
    private let service: CFTypeRef
    private let maximum: Int
    private let queue = DispatchQueue(label: "displaytruescale.ddc")
    private let lock = NSLock()
    private var pending: Int?
    private var cachedLevel: Double

    private init(service: CFTypeRef, maximum: Int, current: Int) {
        self.service = service
        self.maximum = maximum
        self.cachedLevel = Double(current) / Double(maximum)
    }

    var level: Double { cachedLevel }

    func setLevel(_ level: Double) {
        cachedLevel = level
        let value = Int((level * Double(maximum)).rounded())
        lock.lock()
        pending = value
        lock.unlock()
        queue.async { [self] in
            lock.lock()
            let next = pending
            pending = nil
            lock.unlock()
            guard let next else { return }
            Self.write(next, to: service)
        }
    }

    static func connect(to display: CGDirectDisplayID) -> DDCBrightness? {
        guard let service = avService(for: display) else { return nil }
        guard let reading = read(from: service), reading.maximum > 0 else { return nil }
        return DDCBrightness(service: service, maximum: reading.maximum, current: reading.current)
    }

    private static func checksum(_ bytes: ArraySlice<UInt8>) -> UInt8 {
        bytes.reduce(Wire.hostAddress ^ UInt8(Wire.dataAddress)) { $0 ^ $1 }
    }

    private static func write(_ value: Int, to service: CFTypeRef) {
        var packet: [UInt8] = [0x84, 0x03, Wire.brightnessCode, UInt8(value >> 8 & 0xFF), UInt8(value & 0xFF), 0]
        packet[5] = checksum(packet[0..<5])
        for _ in 0..<Wire.writeRepeats {
            usleep(Wire.settle)
            _ = IOAVServiceWriteI2C(service, Wire.chipAddress, Wire.dataAddress, &packet, UInt32(packet.count))
        }
    }

    private static func read(from service: CFTypeRef) -> (current: Int, maximum: Int)? {
        var request: [UInt8] = [0x82, 0x01, Wire.brightnessCode, 0]
        request[3] = checksum(request[0..<3])
        for _ in 0..<Wire.readAttempts {
            usleep(Wire.settle)
            guard IOAVServiceWriteI2C(service, Wire.chipAddress, Wire.dataAddress, &request, UInt32(request.count)) == 0 else { continue }
            usleep(Wire.settle)
            var reply = [UInt8](repeating: 0, count: 12)
            guard IOAVServiceReadI2C(service, Wire.chipAddress, Wire.dataAddress, &reply, UInt32(reply.count)) == 0 else { continue }
            guard reply[2] == 0x02, reply[3] == 0x00, reply[4] == Wire.brightnessCode else { continue }
            return (Int(reply[8]) << 8 | Int(reply[9]), Int(reply[6]) << 8 | Int(reply[7]))
        }
        return nil
    }

    private static func avService(for display: CGDirectDisplayID) -> CFTypeRef? {
        let location = DisplayCatalog.infoDictionary(of: display)["IODisplayLocation"] as? String ?? ""
        let pipe = location.split(separator: "/").map(String.init).first { $0.hasPrefix("dispext") }?.split(separator: "@").first.map(String.init)
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        var external: [(path: String, service: io_service_t)] = []
        while case let service = IOIteratorNext(iterator), service != 0 {
            let place = IORegistryEntryCreateCFProperty(service, "Location" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String
            guard place == "External" else {
                IOObjectRelease(service)
                continue
            }
            var buffer = [CChar](repeating: 0, count: 1024)
            IORegistryEntryGetPath(service, kIOServicePlane, &buffer)
            external.append((String(cString: buffer), service))
        }
        defer { external.forEach { IOObjectRelease($0.service) } }
        let match = pipe.flatMap { pipe in external.first { $0.path.contains("/\(pipe):") } }
        guard let chosen = match ?? (pipe == nil && external.count == 1 ? external.first : nil) else { return nil }
        return IOAVServiceCreateWithService(kCFAllocatorDefault, chosen.service)?.takeRetainedValue()
    }
}

struct GammaTable {
    let red: [CGGammaValue]
    let green: [CGGammaValue]
    let blue: [CGGammaValue]

    static func capture(_ display: CGDirectDisplayID) -> GammaTable? {
        let capacity: UInt32 = 256
        var red = [CGGammaValue](repeating: 0, count: Int(capacity))
        var green = red
        var blue = red
        var count: UInt32 = 0
        guard CGGetDisplayTransferByTable(display, capacity, &red, &green, &blue, &count) == .success, count > 0 else { return nil }
        let size = Int(count)
        return GammaTable(red: Array(red[0..<size]), green: Array(green[0..<size]), blue: Array(blue[0..<size]))
    }

    func apply(to display: CGDirectDisplayID, scaledBy factor: Double) {
        let scale = CGGammaValue(factor)
        let red = self.red.map { $0 * scale }
        let green = self.green.map { $0 * scale }
        let blue = self.blue.map { $0 * scale }
        CGSetDisplayTransferByTable(display, UInt32(red.count), red, green, blue)
    }
}

final class SoftwareBrightness: BrightnessBackend {
    private static let darkestFactor = 0.12

    let kind = BrightnessKind.software
    private let display: CGDirectDisplayID
    private let baseline: GammaTable
    private let persist: (Double) -> Void
    private(set) var level: Double

    init(display: CGDirectDisplayID, baseline: GammaTable, level: Double, persist: @escaping (Double) -> Void) {
        self.display = display
        self.baseline = baseline
        self.level = level
        self.persist = persist
    }

    func setLevel(_ level: Double) {
        self.level = level
        persist(level)
        reapply()
    }

    func reapply() {
        baseline.apply(to: display, scaledBy: Self.darkestFactor + (1 - Self.darkestFactor) * level)
    }
}

final class BrightnessController {
    private let preferences: Preferences
    private let probeQueue = DispatchQueue(label: "displaytruescale.probe")
    private var backends: [String: BrightnessBackend] = [:]
    private var displayIDs: [String: CGDirectDisplayID] = [:]
    private var probing = Set<String>()
    private var baselines: [String: GammaTable] = [:]
    var onChange: (() -> Void)?

    init(preferences: Preferences) {
        self.preferences = preferences
    }

    func backend(for display: Display) -> BrightnessBackend? {
        displayIDs[display.key] == display.id ? backends[display.key] : nil
    }

    func sync(with displays: [Display], rediscover: Bool) {
        let online = Set(displays.map(\.key))
        for key in backends.keys where !online.contains(key) {
            backends[key] = nil
            displayIDs[key] = nil
        }
        for display in displays {
            let known = backends[display.key] != nil && displayIDs[display.key] == display.id
            let stale = rediscover && backends[display.key]?.kind == .ddc
            guard !known || stale else { continue }
            resolve(display)
        }
    }

    func reapplySoftware() {
        backends.values.compactMap { $0 as? SoftwareBrightness }.forEach { $0.reapply() }
    }

    private func resolve(_ display: Display) {
        if DisplayServices.canChangeBrightness(display.id) {
            install(NativeBrightness(display: display.id), for: display)
            return
        }
        guard !display.isBuiltin, !probing.contains(display.key) else { return }
        probing.insert(display.key)
        probeQueue.async { [weak self] in
            let ddc = DDCBrightness.connect(to: display.id)
            DispatchQueue.main.async {
                guard let self else { return }
                self.probing.remove(display.key)
                if let ddc {
                    self.install(ddc, for: display)
                } else if let software = self.makeSoftware(for: display) {
                    self.install(software, for: display)
                    software.reapply()
                }
            }
        }
    }

    private func makeSoftware(for display: Display) -> SoftwareBrightness? {
        if baselines[display.key] == nil {
            baselines[display.key] = GammaTable.capture(display.id)
        }
        guard let baseline = baselines[display.key] else { return nil }
        let key = display.key
        let preferences = self.preferences
        return SoftwareBrightness(
            display: display.id,
            baseline: baseline,
            level: preferences.softwareBrightness(for: key) ?? 1,
            persist: { preferences.setSoftwareBrightness($0, for: key) }
        )
    }

    private func install(_ backend: BrightnessBackend, for display: Display) {
        backends[display.key] = backend
        displayIDs[display.key] = display.id
        onChange?()
    }
}
