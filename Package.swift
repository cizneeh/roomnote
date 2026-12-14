// swift-tools-version: 5.10
import PackageDescription

let package = Package(
  name: "Roomnote",
  platforms: [.macOS("15.0"), .iOS("18.0")],
  products: [
    .library(name: "RoomPhone", targets: ["RoomPhone"]),
    .executable(name: "RoomnoteDesktop", targets: ["Desktop"]),
    .executable(name: "roomnote", targets: ["CLI"]),
  ],
  targets: [
    .target(name: "RoomCore"),
    .target(name: "RoomScene", dependencies: ["RoomCore"]),
    .target(name: "RoomPhone", dependencies: ["RoomCore", "RoomScene"]),
    .executableTarget(name: "CLI", dependencies: ["RoomCore"]),
    .executableTarget(name: "Desktop", dependencies: ["RoomCore", "RoomScene"]),
    .testTarget(name: "RoomCoreTests", dependencies: ["RoomCore"]),
  ]
)
