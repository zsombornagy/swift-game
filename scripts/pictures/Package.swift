// swift-tools-version: 6.0
import PackageDescription

// Takes the pictures in docs/pictures; see scripts/make-pictures.sh. A package of its own, so that nobody who builds the game
// builds this. Its sources are links to those of the game, whose insides it has to see.
let package = Package(
    name: "Pictures",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "EmberwickCore"),
        .systemLibrary(name: "CSDL2", pkgConfig: "sdl2", providers: [.brew(["sdl2"]), .apt(["libsdl2-dev"])]),
        .executableTarget(name: "Pictures", dependencies: ["EmberwickCore", "CSDL2"]),
    ]
)
