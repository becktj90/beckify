import XCTest
@testable import BeckifyMath

/// #491: large Dynamic Type layout rules for shared tool chrome. Linux-only logic check;
/// the on-screen check is `LargeTextLayoutTests` in BeckifyUITests (Mac / CI).
final class ToolLayoutPolicyTests: XCTestCase {
    func testDefaultSizesKeepTheCompactSideBySideLayout() {
        XCTAssertFalse(ToolLayoutPolicy.stacksLabelAndValue(accessibilitySize: false))
        XCTAssertFalse(ToolLayoutPolicy.stacksSecondaryActions(accessibilitySize: false))
        XCTAssertFalse(ToolLayoutPolicy.capsStickyAnswerHeight(accessibilitySize: false))
        XCTAssertEqual(ToolLayoutPolicy.exampleLabelLineLimit(accessibilitySize: false), 2)
    }

    func testAccessibilitySizesStackWrapAndCapTheStickyAnswer() {
        XCTAssertTrue(ToolLayoutPolicy.stacksLabelAndValue(accessibilitySize: true))
        XCTAssertTrue(ToolLayoutPolicy.stacksSecondaryActions(accessibilitySize: true))
        XCTAssertTrue(ToolLayoutPolicy.capsStickyAnswerHeight(accessibilitySize: true))
        XCTAssertGreaterThan(
            ToolLayoutPolicy.exampleLabelLineLimit(accessibilitySize: true),
            ToolLayoutPolicy.exampleLabelLineLimit(accessibilitySize: false)
        )
    }
}
