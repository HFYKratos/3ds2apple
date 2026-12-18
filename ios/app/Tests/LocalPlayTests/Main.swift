//
//  Main.swift
//  LocalPlay unit tests: @main entry point so the suite compiles with swiftc on
//  the macOS build VM or a Linux host (no XCTest, no simulator, no app target).
//

import Foundation

@main
struct LocalPlayTestsMain {
    static func main() {
        runStatusDecodingTests()
        runStateHelperTests()
        runInputParsingTests()
        runErrorMessageTests()
        runPermissionCopyTests()
        runCurrentRoomCopyTests()
        runLANAddressFilterTests()
        runPortFallbackTests()
        runDiscoveryElectionTests()
        runDiscoveryTXTRecordTests()
        runDiscoveryElectionTargetTests()
        runDiscoveryInterfaceTests()
        runDiscoveryStateMachineTests()
        runRelayModelTests()
        runHostElectionLifecycleTests()
        runDiscoveryPublishChurnTests()
        runSessionPolicyTests()
        runPageVisibilityTests()
        runProtocolConstantTests()
        exit(tests.finish())
    }
}
