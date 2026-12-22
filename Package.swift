// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "linter-cli",
    platforms: [
        .macOS(.v27),
        .iOS(.v27),
        .tvOS(.v27),
        .watchOS(.v27),
        .visionOS(.v27),
    ],
    products: [
        .executable(name: "swift-linter", targets: ["Swift Linter CLI"])
    ],
    dependencies: [
        .package(url: "https://github.com/rule-codes/command", branch: "main"),
        .package(url: "https://github.com/rule-codes/environment", branch: "main"),
        .package(url: "https://github.com/rule-codes/file-system", branch: "main"),
        .package(url: "https://github.com/rule-codes/json", branch: "main"),
        .package(url: "https://github.com/rule-codes/kernel", branch: "main"),
        .package(url: "https://github.com/rule-codes/linter", branch: "main"),
        .package(url: "https://github.com/rule-codes/microsoft-windows-32", branch: "main", traits: ["Terminal", "Directory"]),
        .package(url: "https://github.com/rule-codes/process", branch: "main"),
        .package(url: "https://github.com/rule-codes/terminal", branch: "main"),
    ],
    targets: [
        .executableTarget(
            name: "Swift Linter CLI",
            dependencies: [
                .product(name: "Command", package: "command"),
                .product(name: "Environment", package: "environment"),
                .product(name: "File System", package: "file-system"),
                .product(name: "Kernel", package: "kernel"),
                .product(name: "Linter", package: "linter"),
                .product(name: "Linter Reporter SARIF", package: "linter"),
                .product(name: "Linter Reporter Structured", package: "linter"),
                .product(name: "Linter Reporter Text", package: "linter"),
                .product(name: "Terminal", package: "terminal"),
                .product(
                    name: "Microsoft Windows 32 Kernel Directory",
                    package: "microsoft-windows-32",
                    condition: .when(platforms: [.windows])
                ),
                .product(
                    name: "Microsoft Windows 32 Kernel Terminal",
                    package: "microsoft-windows-32",
                    condition: .when(platforms: [.windows])
                ),
            ]
        ),
        .executableTarget(
            name: "swift-linter-cli-runner-fixture",
            dependencies: [
                .product(name: "Linter", package: "linter")
            ],
            path: "Tests/Fixtures/report-format-executable"
        ),
        .executableTarget(
            name: "swift-linter-cli-exit-fixture",
            dependencies: [
                .product(name: "Process", package: "process")
            ],
            path: "Tests/Fixtures/exit-status-executable"
        ),
        .testTarget(
            name: "Swift Linter CLI Tests",
            dependencies: [
                .target(name: "Swift Linter CLI"),
                .target(name: "swift-linter-cli-runner-fixture"),
                .target(name: "swift-linter-cli-exit-fixture"),
                .product(name: "Environment", package: "environment"),
                .product(name: "JSON", package: "json"),
                .product(name: "Linter", package: "linter"),
                .product(name: "Linter Reporter Text", package: "linter"),
                .product(name: "Process", package: "process"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)

for target in package.targets where ![.system, .binary, .plugin, .macro].contains(target.type) {
    target.swiftSettings =
        (target.swiftSettings ?? []) + [
            .strictMemorySafety(),
            .enableUpcomingFeature("ExistentialAny"),
            .enableUpcomingFeature("InternalImportsByDefault"),
            .enableUpcomingFeature("MemberImportVisibility"),
            .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
            .enableUpcomingFeature("InferIsolatedConformances"),
            .enableExperimentalFeature("Lifetimes"),
            .treatAllWarnings(as: .error),
        ]
}
