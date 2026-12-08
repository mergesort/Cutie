// swift-tools-version: 6.2

import PackageDescription

let package = Package(
	name: "Cutie",
	platforms: [.iOS(.v18), .macOS(.v15)],
	products: [.library(name: "Cutie", targets: ["Cutie"])],
	dependencies: [.package(url: "https://github.com/mergesort/Boutique", from: "3.1.0")],
	targets: [
		.target(name: "Cutie", dependencies: [.product(name: "Boutique", package: "Boutique")]),
		.testTarget(name: "CutieTests", dependencies: ["Cutie", .product(name: "Boutique", package: "Boutique")])
	])
