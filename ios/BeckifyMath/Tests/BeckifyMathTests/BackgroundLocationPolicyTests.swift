import XCTest
@testable import BeckifyMath

final class BackgroundLocationPolicyTests: XCTestCase {
    func testBeckifyDeclaresTheMode() {
        XCTAssertTrue(BackgroundLocationPolicy.isDeclared(infoPlistModes: ["bluetooth-central", "location"]))
    }

    /// Beckify Drive's list. Setting the flag there crashed the app at launch
    /// once Location was allowed.
    func testBeckifyDriveDoesNot() {
        XCTAssertFalse(BackgroundLocationPolicy.isDeclared(infoPlistModes: ["bluetooth-central"]))
    }

    func testMissingOrMalformedListIsNotDeclared() {
        XCTAssertFalse(BackgroundLocationPolicy.isDeclared(infoPlistModes: nil))
        XCTAssertFalse(BackgroundLocationPolicy.isDeclared(infoPlistModes: "location"))
    }
}
