// swift-tools-version:5.9
import PackageDescription
let package = Package(
  name: "Dashi",
  platforms: [.macOS("26.0")],
  dependencies: [.package(url: "https://github.com/migueldeicaza/SwiftTerm", from: "1.2.0")],
  targets: [.executableTarget(name: "Dashi", dependencies: ["SwiftTerm"], path: "Sources/Dashi")]
)
