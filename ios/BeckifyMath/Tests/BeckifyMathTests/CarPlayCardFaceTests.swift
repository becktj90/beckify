import XCTest
@testable import BeckifyMath

final class CarPlayCardFaceTests: XCTestCase {
    private let us = DriveUnitPreference.systemDefault(measurementSystem: "us")

    private var bolt: DriveCarPlayTileInputs {
        DriveCarPlayTileInputs(
            layout: .ev, socPercent: 52, powerKW: 0.7, peakPowerKW: 61, flow: .drive,
            speedKph: 96.6, speedSource: "OBD", rangeMiles: 135, weatherRangeMiles: 121,
            whPerMile: 290, packTempC: 29, ambientC: 9, tripKm: 23.4,
            gpsSpeedKph: 95.2, gradePercent: 2.4, altitudeMeters: 241, headingDegrees: 279, gForce: 0.08
        )
    }

    private func tile(
        _ kind: DriveCarPlayTile.Kind, title: String = "T", value: String = "1", unit: String = "",
        note: String = "", gauge: DriveCarPlayTile.Gauge? = .symbol, estimate: Bool = false
    ) -> DriveCarPlayTile {
        DriveCarPlayTile(kind: kind, title: title, value: value, unit: unit, note: note, gauge: gauge,
                         tone: .accent, symbol: "bolt", isEstimate: estimate)
    }

    // MARK: Order

    func testWhatTheDriverNeedsComesFirst() {
        let kinds = CarPlayCardFace.driverOrder(DriveCarPlayTiles.makePhoneFirst(bolt, units: us)).map(\.kind)
        XCTAssertEqual(Array(kinds.prefix(5)), [.speed, .charge, .range, .power, .efficiency])
    }

    func testOrderingKeepsEveryCardOnce() {
        let shuffled = DriveCarPlayTile.Kind.allCases.reversed().map { tile($0) }
        let ordered = CarPlayCardFace.driverOrder(shuffled).map(\.kind)
        XCTAssertEqual(ordered.count, DriveCarPlayTile.Kind.allCases.count)
        XCTAssertEqual(Set(ordered), Set(DriveCarPlayTile.Kind.allCases))
    }

    /// Cards that come and go while driving sit at the end, so they never
    /// move another card under the driver's finger.
    func testCardsThatComeAndGoAreLast() {
        let ordered = CarPlayCardFace.driverOrder(DriveCarPlayTile.Kind.allCases.map { tile($0) }).map(\.kind)
        XCTAssertEqual(Array(ordered.suffix(2)), [.diminishingReturn, .zeroToSixty])
    }

    // MARK: Words

    func testEveryLabelIsShortEnoughToReadAtAGlance() {
        for tile in DriveCarPlayTiles.makePhoneFirst(bolt, units: us) {
            XCTAssertLessThanOrEqual(CarPlayCardFace(tile).label.count, 11, tile.title)
        }
        XCTAssertEqual(CarPlayCardFace(tile(.diminishingReturn, title: "Diminishing return")).label, "+10 saves")
        XCTAssertEqual(CarPlayCardFace(tile(.weatherRange, title: "Weather range")).label, "In weather")
        XCTAssertEqual(CarPlayCardFace(tile(.cabinAir, title: "Air tip")).label, "Air tip")
    }

    func testMissingWeatherRangeExplainsWhyInsteadOfLabelingADashAsAnEstimate() throws {
        var input = bolt
        input.weatherRangeMiles = nil
        input.weatherRangeHint = "No charge data"
        let tiles = DriveCarPlayTiles.makePhoneFirst(input, units: us)
        let face = CarPlayCardFace(try XCTUnwrap(tiles.first { $0.kind == .weatherRange }))
        XCTAssertEqual(face.value, DriveCarPlayTiles.missing)
        XCTAssertTrue(face.unit.isEmpty)
        XCTAssertEqual(face.footer, .words("No charge data"))
    }

    func testEstimatesAreMarked() {
        XCTAssertEqual(CarPlayCardFace(tile(.range, value: "135", unit: "mi", estimate: true)).unit, "mi est.")
        XCTAssertEqual(CarPlayCardFace(tile(.charge, value: "52", unit: "%")).unit, "%")
        XCTAssertEqual(CarPlayCardFace(tile(.skill, value: "90", estimate: true)).unit, "est.")
    }

    // MARK: Bottom line: a bar or a few words, never both

    func testGaugesBecomeOneLevelBar() {
        XCTAssertEqual(CarPlayCardFace(tile(.charge, gauge: .ring(fraction: 0.52))).footer, .level(0.52))
        XCTAssertEqual(CarPlayCardFace(tile(.speed, note: "OBD", gauge: .arc(fraction: 1.4))).footer, .level(1))
        XCTAssertEqual(CarPlayCardFace(tile(.power, gauge: .bipolar(fraction: -0.4))).footer, .balance(-0.4))
        XCTAssertEqual(CarPlayCardFace(tile(.fuel, gauge: .bar(fraction: .nan))).footer, .level(0))
    }

    func testOnlyNotesThatHelpTheDriverAreShown() {
        XCTAssertEqual(CarPlayCardFace(tile(.cabinAir, note: "Good")).footer, .words("Good"))
        XCTAssertEqual(CarPlayCardFace(tile(.heading, note: "279°")).footer, .words("279°"))
        XCTAssertEqual(CarPlayCardFace(tile(.trip, note: "This trip")).footer, .nothing)
        XCTAssertEqual(CarPlayCardFace(tile(.altitude, note: "GPS")).footer, .nothing)
        XCTAssertEqual(CarPlayCardFace(tile(.cabinAir, note: "")).footer, .nothing)
    }

    func testMinutesSavedSaysPerWhatDistance() {
        XCTAssertEqual(
            CarPlayCardFace(tile(.diminishingReturn, note: "Saved per 100 mi at +10 mph", gauge: .arc(fraction: 0.5))).footer,
            .words("per 100 mi")
        )
        XCTAssertEqual(CarPlayCardFace(tile(.pace, note: "Per 100 km")).footer, .words("per 100 km"))
    }
}
