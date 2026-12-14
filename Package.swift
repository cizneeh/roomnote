// swift-tools-version: 5.10
import PackageDescription

let package = Package(
  name: "Roomnote",
  platforms: [.macOS("15.0")],
  products: [
    .executable(name: "RoomnoteDesktop", targets: ["Desktop"]),
    .executable(name: "roomnote", targets: ["CLI"]),
  ],
  targets: [
    .target(name: "RoomCore"),
    .executableTarget(name: "CLI", dependencies: ["RoomCore"]),
    .executableTarget(name: "Desktop", dependencies: ["RoomCore"]),
    .testTarget(name: "RoomCoreTests", dependencies: ["RoomCore"]),
  ]
)
