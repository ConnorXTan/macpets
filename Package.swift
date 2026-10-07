// swift-tools-version:5.9
// Mac Pets — your pet, cut out of a photo, living under the MacBook notch.
// Cover the notch with your hand (the ambient light sensor lives there) and
// you are petting it.
//
//   swift build            debug binary in .build/debug/MacPets
//   swift test             the Swift unit tests (the C suite is `make test`)
//   make app               release build wrapped as build/MacPets.app
//   open Package.swift     the same targets inside Xcode
//
// Layout: the C sensor engine (src/, include/) is exposed to Swift as the
// CLightSensor module, untouched. PetKit holds everything testable without a
// window; the MacPets executable is the AppKit/SwiftUI shell.
import PackageDescription

let package = Package(
    name: "MacPets",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "MacPets", targets: ["MacPets"]),
        .library(name: "PetKit", targets: ["PetKit"]),
    ],
    dependencies: [
        // Accounts, synced pets and server-side XP (PetKit's Cloud folder).
        .package(url: "https://github.com/supabase/supabase-swift", from: "2.55.0"),
        // Updates: checks the site's appcast, verifies the EdDSA signature,
        // installs (the app shell only; see Updates.swift).
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0"),
    ],
    targets: [
        // The C engine. Only the pieces the app needs are compiled; main.c,
        // config, the terminal UI, actions and the CLI glow overlay stay with the
        // Makefile (the sensor lab).
        .target(
            name: "CLightSensor",
            path: ".",
            exclude: [
                "MacPets", "tests", "tools", "docs", "examples",
                "build", "demo", "supabase", "Makefile", "README.md", "LICENSE", ".github",
                "src/main.c", "src/ui.c", "src/glow.c", "src/overlay_macos.m",
                "src/action.c", "src/mediakey_macos.m", "src/config.c",
            ],
            sources: [
                "src/detector.c", "src/sensor.c", "src/sensor_iokit.c",
                "src/sensor_replay.c", "src/trace.c",
            ],
            publicHeadersPath: "include",
            cSettings: [
                .define("LS_HAVE_IOKIT", to: "1"),
            ],
            linkerSettings: [
                .linkedFramework("CoreFoundation"),
                .linkedFramework("IOKit"),
            ]
        ),
        .target(
            name: "PetKit",
            dependencies: [
                "CLightSensor",
                .product(name: "Supabase", package: "supabase-swift"),
            ],
            path: "MacPets/Kit"
        ),
        .executableTarget(
            name: "MacPets",
            dependencies: ["PetKit", .product(name: "Sparkle", package: "Sparkle")],
            path: "MacPets/App"
        ),
        .testTarget(
            name: "PetKitTests",
            dependencies: ["PetKit"],
            path: "MacPets/Tests"
        ),
    ],
    swiftLanguageVersions: [.v5]
)
