// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Insomnia",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "InsomniaShared"),
        .executableTarget(name: "Insomnia", dependencies: ["InsomniaShared"]),
        .executableTarget(name: "insomniad", dependencies: ["InsomniaShared"]),
    ]
)
