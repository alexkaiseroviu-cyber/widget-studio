// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WidgetStudio",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "WidgetCore", targets: ["WidgetCore"])],
    targets: [
        .target(name: "WidgetCore"),
        .testTarget(name: "WidgetCoreTests", dependencies: ["WidgetCore"])
    ]
)
