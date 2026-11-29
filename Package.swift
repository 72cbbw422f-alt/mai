// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Maily",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "MailyUI", targets: ["MailyUI"])
    ],
    targets: [
        .target(name: "MailyUI", path: "Sources/MailyUI"),
        .testTarget(name: "MailyUITests", dependencies: ["MailyUI"], path: "Tests/MailyUITests")
    ]
)
