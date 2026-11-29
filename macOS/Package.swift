// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ScienceBowlLearner",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(
            name: "ScienceBowlLearner",
            targets: ["ScienceBowlLearner"]
        )
    ],
    targets: [
        .executableTarget(
            name: "ScienceBowlLearner",
            path: "Sources"
        ),
        .testTarget(
            name: "ScienceBowlLearnerTests",
            dependencies: ["ScienceBowlLearner"],
            path: "Tests"
        )
    ]
)
