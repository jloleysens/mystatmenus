// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "MyStatMenus",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "MyStatMenus", targets: ["MyStatMenus"])
    ],
    targets: [
        .target(name: "MyStatMenusCore"),
        .target(
            name: "MyStatMenusUI",
            dependencies: ["MyStatMenusCore"]
        ),
        .executableTarget(
            name: "MyStatMenus",
            dependencies: ["MyStatMenusCore", "MyStatMenusUI"]
        ),
        .executableTarget(
            name: "MyStatMenusUnitTests",
            dependencies: ["MyStatMenusCore", "MyStatMenusUI"]
        )
    ]
)
