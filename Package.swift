// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "DisplayTrueScale",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "DisplayTrueScale",
            path: "Sources/DisplayTrueScale",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("IOKit"),
                .linkedFramework("CoreDisplay"),
                .unsafeFlags(["-F/System/Library/PrivateFrameworks", "-framework", "SkyLight"])
            ]
        )
    ]
)
