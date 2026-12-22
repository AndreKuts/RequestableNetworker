// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "Networker",
    platforms: [.iOS(.v15), .macOS(.v13)],
    products: [
        .library(name: "Networker", targets: ["Networker"])
    ],
    targets: [
        .target(name: "Networker"),
        .testTarget(name: "NetworkerTests", dependencies: ["Networker"]),
    ],
    swiftLanguageModes: [.v6]
)
