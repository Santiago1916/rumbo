// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "RumboCore",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [
        .library(name: "RumboCore", targets: ["RumboCore"]),
        .library(name: "RumboOSM", targets: ["RumboOSM"]),
    ],
    targets: [
        // Dominio: sin red, sin interfaz y sin dependencias.
        .target(name: "RumboCore"),
        // Adaptador de los servicios de OpenStreetMap.
        .target(name: "RumboOSM", dependencies: ["RumboCore"]),
        .executableTarget(name: "rumbo-simulate", dependencies: ["RumboCore", "RumboOSM"]),
        .testTarget(name: "RumboCoreTests", dependencies: ["RumboCore"]),
        .testTarget(name: "RumboOSMTests", dependencies: ["RumboOSM"]),
    ]
)
