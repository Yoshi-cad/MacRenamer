// swift-tools-version:5.9
import PackageDescription
let package = Package(
    name: "MacRenamer",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "RenameCore"),
        .executableTarget(name: "MacRenamer", dependencies: ["RenameCore"]),
        .testTarget(name: "RenameCoreTests", dependencies: ["RenameCore"]),
    ]
)
