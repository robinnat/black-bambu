// swift-tools-version: 5.9
import PackageDescription

// The core of Black Bambu, without an interface: reading the reports, states, calculations and connection.
let package = Package(
    name: "BlackBambuCore",
    platforms: [.macOS(.v14)],
    products: [.library(name: "BlackBambuCore", targets: ["BlackBambuCore"])],
    dependencies: [
        // Reviewed commit: no outside call. What the app sends is in PrinterRequest.swift. Do not follow a branch.
        .package(url: "https://github.com/troglodisme/bambu-swift.git", revision: "18ddc9e8aa8e3e0a574dd75d52bb44fc63eb9bf2"),
    ],
    targets: [
        .target(name: "BlackBambuCore", dependencies: [.product(name: "BambuLAN", package: "bambu-swift")]),
        .testTarget(name: "BlackBambuCoreTests", dependencies: ["BlackBambuCore"], exclude: ["Saved-1.0.1"]),
    ]
)
