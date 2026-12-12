// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "amazon-s3-client",
    platforms: [
        .macOS(.v27),
        .iOS(.v27),
        .tvOS(.v27),
        .watchOS(.v27),
        .visionOS(.v27),
    ],
    products: [
        .library(name: "Amazon S3 Client", targets: ["Amazon S3 Client"])
    ],
    dependencies: [
        .package(url: "https://github.com/rule-codes/amazon-s3", branch: "main", traits: ["HTTPClient"])
    ],
    targets: [
        .target(
            name: "Amazon S3 Client",
            dependencies: [
                .product(name: "Amazon S3", package: "amazon-s3"),
                .product(name: "Amazon S3 HTTP Client", package: "amazon-s3"),
            ]
        )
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
