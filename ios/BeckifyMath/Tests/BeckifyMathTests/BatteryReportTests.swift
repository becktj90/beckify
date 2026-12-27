@testable import BeckifyMath
import XCTest

final class BatteryReportTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_767_225_600) // Jan 1, 2026 UTC

    private func log(_ readings: [(day: Double, ah: Double)]) -> CapacityLog {
        var log = CapacityLog()
        for reading in readings { log.record(ampHours: reading.ah, at: start.addingTimeInterval(reading.day * 86_400)) }
        return log
    }

    private func report(_ readings: [(day: Double, ah: Double)], published: Double? = 65) -> BatteryReport? {
        BatteryReport(log: log(readings), vehicle: "Chevrolet Bolt EV", publishedKWh: published, nominalVolts: 350)
    }

    func testNoReadingsMeansNoReport() {
        XCTAssertNil(report([]))
    }

    func testTheLatestReadingIsSizedAgainstThePublishedBattery() throws {
        let report = try XCTUnwrap(report([(0, 170), (10, 165.4)]))
        XCTAssertEqual(report.estimatedKWh, 57.89, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(report.percentOfPublished), 89.06, accuracy: 0.01)
        XCTAssertEqual(report.headline, "About 89% of its published size")
    }

    func testAnUnlikelyMatchGivesNoPercentage() throws {
        // A 60 kWh figure against a bigger battery, or none known.
        for published in [nil, 40, 400, 0, Double.nan] {
            let report = try XCTUnwrap(report([(0, 165.4)], published: published))
            XCTAssertNil(report.percentOfPublished)
            XCTAssertEqual(report.headline, "About 58 kWh when full")
        }
    }

    func testATrendNeedsAMonth() throws {
        let early = try XCTUnwrap(report([(0, 166), (10, 165.8), (20, 165.7)]))
        XCTAssertNil(early.percentPerYear)
        XCTAssertEqual(early.trendText, "Not enough history yet. A trend needs a month of readings.")
        let year = try XCTUnwrap(report([(0, 166), (182.625, 164.34), (365.25, 162.68)]))
        XCTAssertEqual(try XCTUnwrap(year.percentPerYear), -2, accuracy: 0.01)
        XCTAssertEqual(year.trendText, "Losing about 2.0% a year")
        let steady = try XCTUnwrap(report([(0, 166), (50, 166), (100, 166)]))
        XCTAssertEqual(steady.trendText, "Holding steady")
        let rising = try XCTUnwrap(report([(0, 160), (182.625, 161), (365.25, 162)]))
        XCTAssertEqual(rising.trendText, "Holding steady", "readings wander; a battery does not grow")
    }

    func testTheSharedTextSaysWhatItIsAndIsNot() throws {
        let text = try XCTUnwrap(report([(0, 166), (182.625, 164.34), (365.25, 162.68)])).shareText
        for part in ["Chevrolet Bolt EV", "Jan 1, 2026", "Jan 1, 2027", "3 days", "162.7 Ah", "65 kWh",
                     "Losing about 2.0% a year", "not a certificate", "estimate"] {
            XCTAssertTrue(text.contains(part), "missing \(part) in:\n\(text)")
        }
    }
}
