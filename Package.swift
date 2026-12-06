// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "GemimiPet",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "GemimiPet", targets: ["GemimiPet"])
    ],
    targets: [
        .executableTarget(
            name: "GemimiPet",
            path: "Sources/GemimiPet",
            resources: [
                .process("Resources")
            ]
        ),
        .testTarget(
            name: "GemimiPetTests",
            dependencies: ["GemimiPet"],
            path: "Tests/GemimiPetTests"
        )
    ]
)
