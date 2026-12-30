import Foundation

struct ModeSignature: Codable, Hashable {
    let pointWidth: Int
    let pointHeight: Int
    let pixelWidth: Int
    let pixelHeight: Int
    let refreshRate: Int
}

struct Resolution: Hashable {
    let pointWidth: Int
    let pointHeight: Int
    let pixelWidth: Int
    let pixelHeight: Int

    var isHiDPI: Bool { pixelWidth > pointWidth }
    var aspectRatio: Double { Double(pointWidth) / Double(max(pointHeight, 1)) }
    var title: String { "\(pointWidth) × \(pointHeight)" }
    var summary: String { isHiDPI ? "\(title) HiDPI" : title }
}

struct ColorFormat: Hashable {
    let bitDepth: Int
    let range: Int
    let transfer: Int
    let encoding: Int

    var title: String {
        let encodings = [0: "RGB", 1: "YCbCr 4:4:4", 2: "YCbCr 4:2:2", 3: "YCbCr 4:2:0"]
        let parts = [
            encodings[encoding] ?? "Encoding \(encoding)",
            range == 1 ? "Full range" : "Limited range",
            "\(bitDepth)-bit",
            transfer == 0 ? nil : "HDR"
        ]
        return parts.compactMap { $0 }.joined(separator: " · ")
    }
}

struct DisplayMode: Hashable {
    let number: Int32
    let signature: ModeSignature
    let isUnlisted: Bool
    let isNative: Bool

    var resolution: Resolution {
        Resolution(
            pointWidth: signature.pointWidth,
            pointHeight: signature.pointHeight,
            pixelWidth: signature.pixelWidth,
            pixelHeight: signature.pixelHeight
        )
    }

    var refreshTitle: String {
        signature.refreshRate > 0 ? "\(signature.refreshRate) Hz" : "Default"
    }
}
