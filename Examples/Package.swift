// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "NetworkerExamples",
    platforms: [.macOS(.v13)],
    dependencies: [.package(name: "RequestableNetworker", path: "..")],
    targets: [
        .executableTarget(
            name: "CatalogExample",
            dependencies: [.product(name: "Networker", package: "RequestableNetworker")]
        )
    ],
    swiftLanguageModes: [.v6]
)
