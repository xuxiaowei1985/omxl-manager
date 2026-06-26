// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "OmxlManager",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "OmxlManager",
            swiftSettings: [
                .unsafeFlags(["-parse-as-library"])
            ]
        )
    ]
)
