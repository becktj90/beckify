import XCTest
@testable import BeckifyMath

final class CarPlayCardPackingTests: XCTestCase {
    /// CarPlay wraps a multi-line row at the real display width, so every
    /// card goes in one row. Splitting them is what left the Bolt's screen
    /// two cards wide (Dec 26, 2026 photo).
    func testEveryCardSharesOneRow() {
        for count in 1...24 {
            XCTAssertEqual(CarPlayCardPacking.rows(count: count, maxRows: 12, systemCap: 24), [count])
        }
    }

    func testASmallSystemCapSplitsIntoFullRowsWithoutLosingCards() {
        XCTAssertEqual(CarPlayCardPacking.rows(count: 14, maxRows: 12, systemCap: 8), [8, 6])
        XCTAssertEqual(CarPlayCardPacking.rows(count: 16, maxRows: 12, systemCap: 8), [8, 8])
    }

    func testTheRowBudgetIsNeverExceeded() {
        XCTAssertEqual(CarPlayCardPacking.rows(count: 14, maxRows: 2, systemCap: 5), [5, 5])
    }

    func testNothingToShow() {
        XCTAssertEqual(CarPlayCardPacking.rows(count: 0, maxRows: 12, systemCap: 24), [])
        XCTAssertEqual(CarPlayCardPacking.rows(count: 5, maxRows: 0, systemCap: 24), [])
        XCTAssertEqual(CarPlayCardPacking.rows(count: 2, maxRows: 12, systemCap: 0), [1, 1])
    }
}
