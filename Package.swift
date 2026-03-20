// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "GifToLivePhoto",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(
            name: "GifToLivePhoto",
            targets: ["GifToLivePhoto"]
        )
    ],
    targets: [
        .executableTarget(
            name: "GifToLivePhoto"
        ),
        .testTarget(
            name: "GifToLivePhotoTests",
            dependencies: ["GifToLivePhoto"]
        )
    ]
)
