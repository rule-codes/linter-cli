// swift-tools-version: 6.4

import PackageDescription

let package = Package(
  name: "report-format-nested-fixture",
  platforms: [.macOS(.v27)],
  dependencies: [
    .package(url: "https://github.com/rule-codes/linter", branch: "main")
  ],
  targets: [
    .executableTarget(
      name: "Lint Runner",
      dependencies: [
        .product(name: "Linter", package: "linter")
      ]
    )
  ],
  swiftLanguageModes: [.v6]
)
