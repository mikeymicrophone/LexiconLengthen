// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ONNXRuntime",
    platforms: [.iOS(.v16), .macOS(.v14)],
    products: [.library(name: "SpeechRuntime", targets: ["SpeechRuntime"])],
    targets: [
        // The iOS device and simulator slices match Microsoft.ML.OnnxRuntime 1.24.2
        // on NuGet. This archive unpacks the nested ZIP for SwiftPM.
        .binaryTarget(
            name: "onnxruntime",
            url: "https://github.com/Trickfest/ONNXRuntimeAppleArtifacts/releases/download/v1.24.2/onnxruntime-1.24.2-nuget-apple.zip",
            checksum: "99d4d32b79e4c951a45e322e3c4c5eb08171d9b0199b68dd5c0d4c11a9e32c1d"
        ),
        .target(
            name: "SpeechRuntime",
            dependencies: ["onnxruntime"],
            linkerSettings: [.linkedFramework("CoreML"), .linkedLibrary("c++")]
        )
    ],
    cxxLanguageStandard: .cxx17
)
