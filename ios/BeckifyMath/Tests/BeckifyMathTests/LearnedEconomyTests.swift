@testable import BeckifyMath
import XCTest

final class LearnedEconomyTests: XCTestCase {
    private let bolt = RouteEfficiency.Economy(shape: .electric, wattHoursPerMile: 250)
    private let start = Date(timeIntervalSince1970: 1_700_000_000)

    /// Drives at a steady speed, losing `percentPerMile`, one reading a second.
    private func drive(
        _ meter: inout ConsumptionMeter, miles: Double, kph: Double = 80, from percent: Double, percentPerMile: Double, at first: Date
    ) -> [ConsumptionMeter.Sample] {
        let seconds = Int(miles * 1.609344 / kph * 3_600)
        return (0...seconds).compactMap { second in
            let gone = Double(second) / 3_600 * kph / 1.609344
            return meter.add(percent: percent - gone * percentPerMile, speedKph: kph, at: first.addingTimeInterval(Double(second)))
        }
    }

    // MARK: Measuring

    func testAStretchIsMeasuredOnceEnoughChargeIsUsed() throws {
        var meter = ConsumptionMeter(minimumDrop: 5)
        let samples = drive(&meter, miles: 30, from: 80, percentPerMile: 0.4, at: start)
        // 12% used in all: two stretches of 5%, and the rest still open.
        XCTAssertEqual(samples.count, 2)
        let first = try XCTUnwrap(samples.first)
        XCTAssertEqual(first.usedPercent / first.miles, 0.4, accuracy: 0.01)
        XCTAssertEqual(first.averageKph, 80, accuracy: 0.5)
    }

    func testChargingStartsAgain() {
        var meter = ConsumptionMeter(minimumDrop: 5)
        _ = drive(&meter, miles: 10, from: 80, percentPerMile: 0.4, at: start)
        let later = start.addingTimeInterval(500)
        // Back up to 90%: the 4% used before must not be mixed with what follows.
        let samples = drive(&meter, miles: 11, from: 90, percentPerMile: 0.4, at: later)
        XCTAssertTrue(samples.isEmpty)
    }

    func testAGapOrALongStopStartsAgain() {
        for stop in [true, false] {
            var meter = ConsumptionMeter(minimumDrop: 5)
            _ = drive(&meter, miles: 11, from: 80, percentPerMile: 0.4, at: start)
            var later = start.addingTimeInterval(800)
            if stop {
                // Parked with the climate on uses charge over no distance.
                for second in 0..<400 { XCTAssertNil(meter.add(percent: 75.6, speedKph: 0, at: later.addingTimeInterval(Double(second)))) }
                later += 401
            } else {
                later += 3_600
            }
            XCTAssertTrue(drive(&meter, miles: 5, from: 74, percentPerMile: 0.4, at: later).isEmpty, stop ? "stop" : "gap")
        }
    }

    func testBadReadingsAreIgnored() {
        var meter = ConsumptionMeter(minimumDrop: 5)
        XCTAssertNil(meter.add(percent: nil, speedKph: 80, at: start))
        XCTAssertNil(meter.add(percent: .nan, speedKph: .nan, at: start))
        XCTAssertNil(meter.add(percent: 140, speedKph: 80, at: start))
    }

    // MARK: Learning

    /// A stretch that used `times` what the estimate says.
    private func sample(times: Double, miles: Double = 20, kph: Double = 80) -> ConsumptionMeter.Sample {
        let kWh = miles * 0.25 * RouteEfficiency.relativeUse(.electric, averageKph: kph) * times
        return .init(usedPercent: kWh / 65 * 100, miles: miles, seconds: miles * 1.609344 / kph * 3_600)
    }

    func testNothingIsClaimedUntilThereIsEnoughDriving() {
        var learned = LearnedEconomy()
        learned.add(sample(times: 1.2), fullAmount: 65, published: bolt)
        XCTAssertNil(learned.factor(for: bolt))
        for _ in 0..<3 { learned.add(sample(times: 1.2), fullAmount: 65, published: bolt) }
        XCTAssertNotNil(learned.factor(for: bolt))
    }

    func testItSettlesOnWhatTheCarReallyUses() throws {
        var learned = LearnedEconomy()
        for _ in 0..<40 { learned.add(sample(times: 1.2), fullAmount: 65, published: bolt) }
        XCTAssertEqual(try XCTUnwrap(learned.factor(for: bolt)), 1.2, accuracy: 0.03)
        // Then new tires, or a gentler driver: recent driving wins.
        for _ in 0..<60 { learned.add(sample(times: 0.95), fullAmount: 65, published: bolt) }
        XCTAssertEqual(try XCTUnwrap(learned.factor(for: bolt)), 0.95, accuracy: 0.05)
    }

    func testSpeedAndColdAreNotMistakenForTheCar() throws {
        var learned = LearnedEconomy()
        for _ in 0..<10 { learned.add(sample(times: 1, kph: 115), fullAmount: 65, published: bolt) }
        XCTAssertEqual(try XCTUnwrap(learned.factor(for: bolt)), 1, accuracy: 0.01)
        var winter = LearnedEconomy()
        for _ in 0..<10 { winter.add(sample(times: 1 / 0.7), fullAmount: 65, published: bolt, rangeChange: -0.3) }
        XCTAssertEqual(try XCTUnwrap(winter.factor(for: bolt)), 1, accuracy: 0.01)
    }

    func testAnImpossibleStretchIsThrownAway() {
        var learned = LearnedEconomy()
        for _ in 0..<10 { learned.add(sample(times: 4), fullAmount: 65, published: bolt) }
        XCTAssertNil(learned.factor(for: bolt))
        learned.add(sample(times: 1), fullAmount: 0, published: bolt)
        learned.add(sample(times: 1), fullAmount: 65, published: .init(shape: .electric))
        XCTAssertEqual(learned, LearnedEconomy())
    }

    func testANewPublishedFigureStartsAgain() {
        var learned = LearnedEconomy()
        for _ in 0..<10 { learned.add(sample(times: 1.2), fullAmount: 65, published: bolt) }
        let other = RouteEfficiency.Economy(shape: .electric, wattHoursPerMile: 300)
        XCTAssertNil(learned.factor(for: other))
    }

    func testAGasCarLearnsItsOwnMPG() throws {
        let truck = RouteEfficiency.Economy(shape: .engine, milesPerGallon: 20)
        let use = RouteEfficiency.relativeUse(.engine, averageKph: 80)
        var learned = LearnedEconomy()
        for _ in 0..<40 {
            learned.add(.init(usedPercent: 40 / 16 * use / 26 * 100, miles: 40, seconds: 40 * 1.609344 / 80 * 3_600), fullAmount: 26, published: truck)
        }
        let factor = try XCTUnwrap(learned.factor(for: truck))
        XCTAssertEqual(truck.scaled(by: factor).milesPerGallon ?? 0, 16, accuracy: 0.3)
        XCTAssertEqual(bolt.scaled(by: 1.1).wattHoursPerMile ?? 0, 275, accuracy: 0.001)
    }

    func testOnlyTotalsAreSaved() throws {
        var learned = LearnedEconomy()
        for _ in 0..<5 { learned.add(sample(times: 1.1), fullAmount: 65, published: bolt) }
        let data = try JSONEncoder().encode(learned)
        XCTAssertEqual(try JSONDecoder().decode(LearnedEconomy.self, from: data), learned)
        let keys = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any]).keys.sorted()
        XCTAssertEqual(keys, ["actual", "baseline", "expected"])
    }

    func testTheDriverIsToldInPlainWords() {
        var learned = LearnedEconomy()
        for _ in 0..<40 { learned.add(sample(times: 1.2), fullAmount: 65, published: bolt) }
        // (600 + 25) ÷ (500 + 25): 25 miles of agreeing with the figure are assumed.
        XCTAssertEqual(learned.summary(for: bolt), "Tuned to your driving: 19% more than published")
        var same = LearnedEconomy()
        for _ in 0..<40 { same.add(sample(times: 1), fullAmount: 65, published: bolt) }
        XCTAssertEqual(same.summary(for: bolt), "Tuned to your driving: matches the published figure")
        XCTAssertNil(LearnedEconomy().summary(for: bolt))
    }
}
