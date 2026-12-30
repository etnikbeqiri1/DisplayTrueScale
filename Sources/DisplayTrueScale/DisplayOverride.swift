import Foundation

enum DisplayOverrideError: LocalizedError {
    case unknownNativeSize
    case notAuthorized
    case writeFailed

    var errorDescription: String? {
        switch self {
        case .unknownNativeSize: return "The display's native resolution could not be determined."
        case .notAuthorized: return "An administrator password is needed to change the display's mode list."
        case .writeFailed: return "The display's mode list could not be written."
        }
    }
}

struct DisplayOverride {
    private enum Key {
        static let vendor = "DisplayVendorID"
        static let product = "DisplayProductID"
        static let pixelDimensions = "DisplayPixelDimensions"
        static let resolutions = "scale-resolutions"
    }

    private static let root = URL(fileURLWithPath: "/Library/Displays/Contents/Resources/Overrides")
    private static let scaleFactors = [1.0, 0.8, 0.75, 0.65, 0.625]
    private static let declaredPanelFactor = 1.5
    private static let hiDPIFlags: [UInt32] = [0x0000_0009, 0x0020_0000]

    let vendor: UInt32
    let product: UInt32
    let nativeWidth: Int
    let nativeHeight: Int

    var fileURL: URL {
        Self.root
            .appendingPathComponent("\(Key.vendor)-\(String(vendor, radix: 16))")
            .appendingPathComponent("\(Key.product)-\(String(product, radix: 16))")
    }

    private var backupURL: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "DisplayTrueScale")
            .appendingPathComponent("Overrides")
            .appendingPathComponent("\(String(vendor, radix: 16))-\(String(product, radix: 16)).plist")
    }

    private var absentMarkerURL: URL {
        backupURL.appendingPathExtension("absent")
    }

    var isInstalled: Bool {
        let existing = existingResolutions()
        return requestedResolutions().allSatisfy(existing.contains)
    }

    var canRemove: Bool {
        FileManager.default.fileExists(atPath: backupURL.path) || FileManager.default.fileExists(atPath: absentMarkerURL.path)
    }

    func install() throws {
        guard nativeWidth > 0, nativeHeight > 0 else { throw DisplayOverrideError.unknownNativeSize }
        try rememberOriginal()
        var contents = existingContents()
        contents[Key.vendor] = Int(vendor)
        contents[Key.product] = Int(product)
        if contents[Key.pixelDimensions] == nil {
            contents[Key.pixelDimensions] = Self.encode([
                UInt32(scaled(nativeWidth, by: Self.declaredPanelFactor)),
                UInt32(scaled(nativeHeight, by: Self.declaredPanelFactor))
            ])
        }
        let existing = existingResolutions()
        contents[Key.resolutions] = existing + requestedResolutions().filter { !existing.contains($0) }
        let data = try PropertyListSerialization.data(fromPropertyList: contents, format: .xml, options: 0)
        try place(data)
    }

    func remove() throws {
        let files = FileManager.default
        if files.fileExists(atPath: backupURL.path) {
            try place(try Data(contentsOf: backupURL))
            try files.removeItem(at: backupURL)
        } else {
            try delete()
            try? files.removeItem(at: absentMarkerURL)
        }
    }

    private func requestedResolutions() -> [Data] {
        Self.scaleFactors.flatMap { factor -> [Data] in
            let width = UInt32(scaled(nativeWidth, by: factor))
            let height = UInt32(scaled(nativeHeight, by: factor))
            return [
                Self.encode([width * 2, height * 2] + Self.hiDPIFlags),
                Self.encode([width * 2, height * 2]),
                Self.encode([width, height])
            ]
        }
    }

    private func scaled(_ value: Int, by factor: Double) -> Int {
        Int((Double(value) * factor / 2).rounded()) * 2
    }

    private func existingContents() -> [String: Any] {
        guard let data = try? Data(contentsOf: fileURL),
              let contents = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return [:] }
        return contents
    }

    private func existingResolutions() -> [Data] {
        existingContents()[Key.resolutions] as? [Data] ?? []
    }

    private func rememberOriginal() throws {
        let files = FileManager.default
        guard !canRemove else { return }
        try files.createDirectory(at: backupURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if files.fileExists(atPath: fileURL.path) {
            try files.copyItem(at: fileURL, to: backupURL)
        } else {
            files.createFile(atPath: absentMarkerURL.path, contents: nil)
        }
    }

    private func place(_ data: Data) throws {
        if (try? writeDirectly(data)) != nil { return }
        let staged = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try data.write(to: staged)
        defer { try? FileManager.default.removeItem(at: staged) }
        let directory = fileURL.deletingLastPathComponent().path
        try runAsAdministrator("/bin/mkdir -p '\(directory)' && /bin/cp '\(staged.path)' '\(fileURL.path)' && /bin/chmod 644 '\(fileURL.path)'")
    }

    private func writeDirectly(_ data: Data) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: fileURL, options: .atomic)
    }

    private func delete() throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        if (try? FileManager.default.removeItem(at: fileURL)) != nil { return }
        try runAsAdministrator("/bin/rm -f '\(fileURL.path)'")
    }

    private func runAsAdministrator(_ command: String) throws {
        let escaped = command.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", "do shell script \"\(escaped)\" with administrator privileges"]
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        do {
            try process.run()
        } catch {
            throw DisplayOverrideError.writeFailed
        }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw DisplayOverrideError.notAuthorized }
    }

    private static func encode(_ words: [UInt32]) -> Data {
        var data = Data()
        for word in words {
            withUnsafeBytes(of: word.bigEndian) { data.append(contentsOf: $0) }
        }
        return data
    }
}
