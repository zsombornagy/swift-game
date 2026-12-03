// swift-tools-version: 6.0
import PackageDescription

// The whole game. Knows nothing about SDL or browsers, so it runs headless in tests.
let core = Target.target(name: "EmberwickCore")

let package: Package
if Context.environment["EMBERWICK_WEB"] != nil {
    // Set by scripts/build-web.sh, which needs a WebAssembly SDK instead of SDL2.
    package = Package(
        name: "Emberwick",
        targets: [core, .executableTarget(name: "EmberwickWeb", dependencies: ["EmberwickCore"])]
    )
} else {
    package = Package(
        name: "Emberwick",
        platforms: [.macOS(.v13), .iOS(.v16)],
        // For the iPhone app in iOS/, which is an Xcode project.
        products: [.library(name: "EmberwickCore", targets: ["EmberwickCore"])],
        targets: [
            core,
            // SDL2 is the only dependency: window, input, and an audio queue.
            .systemLibrary(
                name: "CSDL2",
                pkgConfig: "sdl2",
                providers: [.brew(["sdl2"]), .apt(["libsdl2-dev"])]
            ),
            // Thin platform layer: pumps events in, pushes pixels and samples out.
            .executableTarget(name: "Emberwick", dependencies: ["EmberwickCore", "CSDL2"]),
            .testTarget(name: "EmberwickCoreTests", dependencies: ["EmberwickCore"]),
        ]
    )
}
