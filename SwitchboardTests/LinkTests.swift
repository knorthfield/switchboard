import LiveKit
import MatrixRustSDK
import Testing

@Test func bothSDKsLink() {
    #expect(!MatrixRustSDK.sdkGitSha().isEmpty)
    #expect(!LiveKitSDK.version.isEmpty)
}
