import XCTest
@testable import BeckifyMath

final class CarPlayCardPackingTests: XCTestCase {
    /// The card size CarPlay allows for a full-height list row, and the
    /// size the renderer draws at (`maximumFullHeightImageSize`).
    private let cardWidth = 168.0

    // MARK: Content width

    func testContentWidthIsZeroForUnknownWindow() {
        XCTAssertEqual(CarPlayCardPacking.contentWidth(windowWidth: 0), 0)
        XCTAssertEqual(CarPlayCardPacking.contentWidth(windowWidth: -320), 0)
    }

    func testContentWidthReservesTheRailAndInsets() {
        // Bolt head unit, measured from the Dec 24, 2026 photos: the app
        // rail and list insets take the leading ~14% of the ~1,113 pt
        // window, leaving ~968 pt of list content.
        XCTAssertEqual(CarPlayCardPacking.contentWidth(windowWidth: 1113), 1113 - 1113 * 0.13, accuracy: 0.001)
        // Narrow displays keep a fixed floor of allowance: the rail does
        // not shrink with the screen.
        XCTAssertEqual(CarPlayCardPacking.contentWidth(windowWidth: 480), 480 - 96, accuracy: 0.001)
        XCTAssertEqual(CarPlayCardPacking.contentWidth(windowWidth: 375), 375 - 96, accuracy: 0.001)
    }

    // MARK: Cards per row

    func testCardsPerRowAcrossRepresentativeWidths() {
        // systemCap high enough never to bind: this is the pure fit.
        let cases: [(window: Double, expected: Int)] = [
            (100, 1),    // narrower than a card: still one per row
            (320, 1),
            (375, 1),
            (480, 2),
            (800, 3),
            (1000, 4),
            (1113, 5),   // the Bolt head unit
            (1280, 6),
            (1440, 7),
        ]
        for (window, expected) in cases {
            XCTAssertEqual(
                CarPlayCardPacking.cardsPerRow(windowWidth: window, cardWidth: cardWidth, systemCap: 99),
                expected,
                "window \(window)"
            )
        }
    }

    func testCardsPerRowOnTheBoltLeavesRoomForEveryCard() {
        // The regression #569 shipped: dividing the raw window width by
        // the card width gives 6 on the Bolt, but 6 cards plus spacing
        // (1,068 pt) exceed the ~968 pt of list content, so CarPlay would
        // drop or wrap the sixth card in every row.
        let perRow = CarPlayCardPacking.cardsPerRow(windowWidth: 1113, cardWidth: cardWidth, systemCap: 99)
        XCTAssertEqual(perRow, 5)
        let rowWidth = Double(perRow) * cardWidth + Double(perRow - 1) * CarPlayCardPacking.defaultSpacing
        XCTAssertLessThanOrEqual(rowWidth, CarPlayCardPacking.contentWidth(windowWidth: 1113))
    }

    func testCardsPerRowNeverOverflowsTheContentWidth() {
        for window in stride(from: 300.0, through: 1600.0, by: 13.0) {
            let perRow = CarPlayCardPacking.cardsPerRow(windowWidth: window, cardWidth: cardWidth, systemCap: 99)
            guard perRow > 1 else { continue }
            let rowWidth = Double(perRow) * cardWidth + Double(perRow - 1) * CarPlayCardPacking.defaultSpacing
            XCTAssertLessThanOrEqual(rowWidth, CarPlayCardPacking.contentWidth(windowWidth: window) + 0.001, "window \(window)")
        }
    }

    func testCardsPerRowIsZeroWhenTheWindowWidthIsUnknown() {
        XCTAssertEqual(CarPlayCardPacking.cardsPerRow(windowWidth: 0, cardWidth: cardWidth, systemCap: 6), 0)
        XCTAssertEqual(CarPlayCardPacking.cardsPerRow(windowWidth: -1, cardWidth: cardWidth, systemCap: 6), 0)
        XCTAssertEqual(CarPlayCardPacking.cardsPerRow(windowWidth: 1113, cardWidth: 0, systemCap: 6), 0)
    }

    func testCardsPerRowHonoursTheSystemCap() {
        XCTAssertEqual(CarPlayCardPacking.cardsPerRow(windowWidth: 1440, cardWidth: cardWidth, systemCap: 4), 4)
        XCTAssertEqual(CarPlayCardPacking.cardsPerRow(windowWidth: 1113, cardWidth: cardWidth, systemCap: 6), 5)
    }

    // MARK: Chunks

    func testChunksPackTheBoltGaugesScreen() {
        // 13 gauge tiles, one row spent on the pace cluster, budget 12.
        XCTAssertEqual(
            CarPlayCardPacking.chunks(count: 13, maxRows: 11, maxPerRow: 5, systemCap: 6),
            [5, 4, 4]
        )
        // The detail screen spends no row on the cluster.
        XCTAssertEqual(
            CarPlayCardPacking.chunks(count: 13, maxRows: 12, maxPerRow: 5, systemCap: 6),
            [5, 4, 4]
        )
        // Cluster composed into the first row (UI revamp): 14 elements.
        XCTAssertEqual(
            CarPlayCardPacking.chunks(count: 14, maxRows: 12, maxPerRow: 5, systemCap: 6),
            [5, 5, 4]
        )
    }

    func testChunksBalanceInsteadOfLeavingAnOrphanRow() {
        // Greedy filling gives [6, 6, 1] and [5, 1]; a single card alone
        // in the last row reads as a rendering bug on the head unit.
        XCTAssertEqual(CarPlayCardPacking.chunks(count: 13, maxRows: 11, maxPerRow: 6, systemCap: 6), [5, 4, 4])
        XCTAssertEqual(CarPlayCardPacking.chunks(count: 6, maxRows: 11, maxPerRow: 5, systemCap: 6), [3, 3])
        XCTAssertEqual(CarPlayCardPacking.chunks(count: 8, maxRows: 11, maxPerRow: 5, systemCap: 6), [4, 4])
    }

    func testChunksFallBackToTheBudgetWhenTheWidthIsUnknown() {
        // maxPerRow 0 = no window width. The pre-#569 packing was 2 per
        // row for 13 tiles under an 11-row budget; the #569 fallback of
        // one per row would have needed 13 rows and silently dropped
        // the last two tiles off the Gauges screen.
        XCTAssertEqual(
            CarPlayCardPacking.chunks(count: 13, maxRows: 11, maxPerRow: 0, systemCap: 6),
            [2, 2, 2, 2, 2, 2, 1]
        )
    }

    func testChunksRespectTheBudgetWhenTheWindowIsNarrow() {
        // One card per row by width, but 13 tiles under an 11-row budget:
        // the budget wins and rows take two (multi-line rows wrap rather
        // than drop cards).
        XCTAssertEqual(
            CarPlayCardPacking.chunks(count: 13, maxRows: 11, maxPerRow: 1, systemCap: 6),
            [2, 2, 2, 2, 2, 2, 1]
        )
    }

    func testChunksDegenerateCases() {
        XCTAssertEqual(CarPlayCardPacking.chunks(count: 0, maxRows: 11, maxPerRow: 5, systemCap: 6), [])
        XCTAssertEqual(CarPlayCardPacking.chunks(count: 13, maxRows: 0, maxPerRow: 5, systemCap: 6), [])
        XCTAssertEqual(CarPlayCardPacking.chunks(count: 1, maxRows: 11, maxPerRow: 5, systemCap: 6), [1])
        XCTAssertEqual(CarPlayCardPacking.chunks(count: 5, maxRows: 11, maxPerRow: 5, systemCap: 6), [5])
    }

    func testChunksTruncateOnlyWhenTheBudgetItselfBreaksTheSystemCap() {
        // One row allowed, six images per row at most: six cards, the
        // rest truncated — the shipped behaviour for a corner real cars
        // do not reach.
        XCTAssertEqual(CarPlayCardPacking.chunks(count: 13, maxRows: 1, maxPerRow: 5, systemCap: 6), [6])
    }

    func testChunksInvariantsAcrossThePlausibleRange() {
        for count in 0...20 {
            for maxRows in [1, 2, 3, 7, 11, 12] {
                for maxPerRow in [0, 1, 2, 5, 6] {
                    for systemCap in [1, 4, 6, 12] {
                        let chunks = CarPlayCardPacking.chunks(
                            count: count, maxRows: maxRows, maxPerRow: maxPerRow, systemCap: systemCap
                        )
                        let label = "count \(count), maxRows \(maxRows), maxPerRow \(maxPerRow), cap \(systemCap)"
                        XCTAssertLessThanOrEqual(chunks.count, maxRows, label)
                        XCTAssertTrue(chunks.allSatisfy { $0 >= 1 && $0 <= max(1, systemCap) }, label)
                        // Balanced: non-increasing, neighbours differ by ≤ 1.
                        for (a, b) in zip(chunks, chunks.dropFirst()) {
                            XCTAssertTrue(a == b || a == b + 1, label)
                        }
                        // Nothing is lost unless the budget forces more
                        // per row than the system cap allows.
                        let needed = count == 0 ? 0 : (count + maxRows - 1) / maxRows
                        if needed <= systemCap {
                            XCTAssertEqual(chunks.reduce(0, +), count, label)
                        }
                    }
                }
            }
        }
    }
}
