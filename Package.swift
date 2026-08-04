// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "WeChatAIAssistant",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "WeChatAIAssistant",
            path: "Sources/WeChatAIAssistant"
        ),
        .testTarget(
            name: "WeChatAIAssistantTests",
            dependencies: ["WeChatAIAssistant"],
            path: "Tests/WeChatAIAssistantTests"
        ),
    ]
)
