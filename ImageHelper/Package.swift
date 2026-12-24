// swift-tools-version: 6.0
// satchel-draw: the small program Satchel starts to make pictures with the Bonsai image model.
// It is a separate package because it needs a newer Swift and macOS than the main app, and so that
// the app itself keeps compiling with plain swiftc. See NOTICE.md for where the code comes from.
import PackageDescription

let package = Package(
    name: "SatchelDraw",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "satchel-draw", targets: ["satchel-draw"]),
    ],
    dependencies: [
        // FluxTextEncoders (the Qwen3 text encoder) is used exactly as published, pinned to one revision.
        .package(url: "https://github.com/VincentGourbin/flux-2-swift-mlx", revision: "c67e1e811187f50469aa8763d1406c51585b63c5"),
        // Same pins as that package, because the vendored SatchelFlux2 target below needs them too.
        .package(url: "https://github.com/ml-explore/mlx-swift", exact: "0.33.0"),
        .package(url: "https://github.com/huggingface/swift-transformers", from: "1.3.3"),
        .package(url: "https://github.com/VincentGourbin/swift-mlx-profiler", from: "1.4.0"),
    ],
    targets: [
        .target(
            name: "SatchelFlux2",
            dependencies: [
                .product(name: "FluxTextEncoders", package: "flux-2-swift-mlx"),
                .product(name: "MLX", package: "mlx-swift"),
                .product(name: "MLXNN", package: "mlx-swift"),
                .product(name: "MLXRandom", package: "mlx-swift"),
                .product(name: "MLXFast", package: "mlx-swift"),
                .product(name: "MLXOptimizers", package: "mlx-swift"),
                .product(name: "Transformers", package: "swift-transformers"),
                .product(name: "MLXProfiler", package: "swift-mlx-profiler"),
            ]
        ),
        .executableTarget(
            name: "satchel-draw",
            dependencies: [
                "SatchelFlux2",
                .product(name: "MLX", package: "mlx-swift"),
            ]
        ),
    ]
)
