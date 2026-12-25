// swift-tools-version:5.9
import Foundation
import PackageDescription

// 只在自己电脑上用的部分放在 Sources/Core/Local，不进 git，见 Sources/Core/Extra.swift
// Parts that stay on your own computer go into Sources/Core/Local, which git ignores. See Sources/Core/Extra.swift
let extra: [SwiftSetting] = FileManager.default.fileExists(atPath: Context.packageDirectory + "/Sources/Core/Local") ? [.define("LOCAL")] : []

let package = Package(
    name: "DeskCalendar",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "Core", swiftSettings: extra),
        .executableTarget(name: "DeskCalendar", dependencies: ["Core"], path: "Sources/App"),
        .executableTarget(name: "SelfTest", dependencies: ["Core"], swiftSettings: extra),
    ]
)
