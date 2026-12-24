// swift-tools-version:5.9
// Lets you open the project in Xcode (File > Open > this folder) or build it with `swift build`.
// The language mode defaults to Swift 5 with this tools version.
// The release build used for downloads is scripts/build_app.sh, which also makes the .app bundle.
import PackageDescription

let package = Package(
    name: "Satchel",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Satchel",
            path: "Sources/Satchel"
        ),
        .testTarget(
            name: "SatchelTests",
            dependencies: ["Satchel"],
            path: "Tests/SatchelTests"
        )
    ]
)
