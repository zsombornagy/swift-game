// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Emberwick",
    platforms: [.macOS(.v13)],
    targets: [
        // SDL2 is the only dependency: window, input, and an audio queue.
        .systemLibrary(
            name: "CSDL2",
            pkgConfig: "sdl2",
            providers: [.brew(["sdl2"]), .apt(["libsdl2-dev"])]
        ),
        // The whole game. Knows nothing about SDL, so it runs headless in tests.
        .target(name: "EmberwickCore"),
        // Thin platform layer: pumps events in, pushes pixels and samples out.
        .executableTarget(name: "Emberwick", dependencies: ["EmberwickCore", "CSDL2"]),
        .testTarget(name: "EmberwickCoreTests", dependencies: ["EmberwickCore"]),
    ]
)
