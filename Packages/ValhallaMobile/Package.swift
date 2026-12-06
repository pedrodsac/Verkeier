// swift-tools-version:5.8
import PackageDescription

// Local copy of Rallista/valhalla-mobile 0.6.3 without its `src/valhalla`
// git submodule. SwiftPM always clones submodules recursively, and that
// submodule is the full Valhalla C++ repository, which the prebuilt
// xcframework below makes unnecessary. See README.md before updating.

let version = "0.6.3"
let binaryURL =
    "https://github.com/Rallista/valhalla-mobile/releases/download/\(version)/valhalla-wrapper.xcframework.zip"
let binaryChecksum = "5bdc90b66651762aaf0347b31f60e8d878f91459fa0673cc8d0b2605524405df"

let package = Package(
    name: "ValhallaMobile",
    platforms: [
        .iOS("16.4")
    ],
    products: [
        .library(
            name: "Valhalla",
            targets: ["Valhalla"]
        )
    ],
    dependencies: [
        .package(
            url: "https://github.com/Rallista/valhalla-openapi-models-swift.git",
            .upToNextMinor(from: "0.5.4")),
        .package(
            url: "https://github.com/UInt2048/Light-Swift-Untar.git", .upToNextMajor(from: "1.0.4")),
    ],
    targets: [
        .target(
            name: "Valhalla",
            dependencies: [
                "ValhallaObjc",
                "ValhallaWrapper",
                .product(name: "ValhallaConfigModels", package: "valhalla-openapi-models-swift"),
                .product(name: "ValhallaModels", package: "valhalla-openapi-models-swift"),
                .product(name: "Light-Swift-Untar", package: "Light-Swift-Untar"),
            ],
            resources: [
                .process("SupportData")
            ]
        ),
        .target(
            name: "ValhallaObjc",
            dependencies: ["ValhallaWrapper"],
            linkerSettings: [.linkedLibrary("z")]
        ),
        .binaryTarget(
            name: "ValhallaWrapper",
            url: binaryURL,
            checksum: binaryChecksum
        ),
    ],
    cLanguageStandard: .gnu17,
    cxxLanguageStandard: .cxx20
)
