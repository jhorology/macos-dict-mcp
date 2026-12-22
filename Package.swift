// swift-tools-version: 6.2.3
import PackageDescription

let package = Package(
  name: "macos-dict-mcp",
  platforms: [.macOS(.v15)],
  dependencies: [
    .package(url: "https://github.com/modelcontextprotocol/swift-sdk.git", from: "1.0.0"),
    .package(url: "https://github.com/apple/swift-log.git", from: "1.18.0"),
    // Command plugins: format-source-code, lint-source-code.
    .package(url: "https://github.com/swiftlang/swift-format.git", from: "602.0.0"),
  ],
  targets: [
    .target(name: "Utilities", dependencies: [.product(name: "Logging", package: "swift-log")]),
    .executableTarget(
      name: "macos-dict-mcp",
      dependencies: [
        .product(name: "MCP", package: "swift-sdk"),
        .product(name: "Logging", package: "swift-log"), "Utilities",
      ]
    ),
    .testTarget(
      name: "macos-dict-mcpTests",
      dependencies: [
        "macos-dict-mcp", "Utilities", .product(name: "MCP", package: "swift-sdk"),
        .product(name: "Logging", package: "swift-log"),
      ]
    ),
  ]
)
