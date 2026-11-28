// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ThrowTokens",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "ThrowTokens", targets: ["ThrowTokens"])],
    targets: [.executableTarget(name: "ThrowTokens")]
)
