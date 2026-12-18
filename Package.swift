// swift-tools-version:5.9
// حزمة اختبار منطق التطبيق (Core) على أي منصة. تطبيق iOS نفسه يُبنى من IELTS30D.xcodeproj.
import PackageDescription

let package = Package(
    name: "IELTSCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "IELTSCore", targets: ["IELTSCore"])],
    targets: [
        .target(name: "IELTSCore", path: "App/Core"),
        .testTarget(name: "CoreTests", dependencies: ["IELTSCore"], path: "Tests/CoreTests"),
    ]
)
