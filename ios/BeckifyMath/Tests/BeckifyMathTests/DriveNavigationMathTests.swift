import XCTest
@testable import BeckifyMath

final class DriveNavigationMathTests: XCTestCase {
    // An L-shaped route near Melbourne, FL: ~983 m east, then ~1,112 m north.
    private let start = NavCoordinate(latitude: 28.0, longitude: -82.0)
    private let corner = NavCoordinate(latitude: 28.0, longitude: -81.99)
    private let end = NavCoordinate(latitude: 28.01, longitude: -81.99)

    private var legEast: Double { NavGeometry.distanceMeters(from: start, to: corner) }
    private var legNorth: Double { NavGeometry.distanceMeters(from: corner, to: end) }

    private func makeEngine() -> NavigationEngine {
        let plan = NavRoutePlan(
            points: [start, corner, end],
            steps: [
                NavRouteStep(instructions: "Head east on Palm Bay Rd", distanceMeters: legEast),
                NavRouteStep(instructions: "Turn left onto Babcock St", distanceMeters: legNorth),
                NavRouteStep(instructions: "Arrive at destination", distanceMeters: 0),
            ],
            expectedTravelTime: 600
        )
        return NavigationEngine(route: plan)
    }

    /// A point `meters` east of the start along leg 1 (same latitude).
    private func east(_ meters: Double) -> NavCoordinate {
        let fraction = meters / legEast
        return NavCoordinate(latitude: 28.0, longitude: -82.0 + 0.01 * fraction)
    }

    /// A point `meters` north of the corner along leg 2.
    private func north(_ meters: Double) -> NavCoordinate {
        let fraction = meters / legNorth
        return NavCoordinate(latitude: 28.0 + 0.01 * fraction, longitude: -81.99)
    }

    /// Drives leg 1 in one-meter steps from every start: guidance must never
    /// speak sooner than it said it would.
    func testDistanceToTheNextPromptIsNeverTooLong() throws {
        for first in stride(from: 1.0, to: legEast - 60, by: 47) {
            var engine = makeEngine()
            engine.update(coordinate: east(first))
            let promised = try XCTUnwrap(engine.distanceToNextPromptMeters)
            var driven = 0.0
            while engine.update(coordinate: east(first + driven)).isEmpty, first + driven < legEast { driven += 1 }
            XCTAssertEqual(driven, promised, accuracy: 3, "from \(first) m")
        }
    }

    func testDistanceToTheNextPromptAtTheEnd() throws {
        var engine = makeEngine()
        engine.update(coordinate: east(legEast - 20))
        // "Turn left" is said; next is the 1,000 m notice for the end.
        XCTAssertEqual(try XCTUnwrap(engine.distanceToNextPromptMeters), 20 + legNorth - 1_000, accuracy: 3)
        engine.update(coordinate: north(legNorth - 35))
        XCTAssertEqual(try XCTUnwrap(engine.distanceToNextPromptMeters), 5, accuracy: 3, "arriving")
        engine.update(coordinate: end)
        XCTAssertNil(engine.distanceToNextPromptMeters)
    }

    func testNearAManeuver() {
        var engine = makeEngine()
        engine.update(coordinate: east(5))
        XCTAssertFalse(engine.isNearManeuver, "setting off is not a turn")
        engine.update(coordinate: east(400))
        XCTAssertFalse(engine.isNearManeuver)
        engine.update(coordinate: east(legEast - 140))
        XCTAssertTrue(engine.isNearManeuver)
        engine.update(coordinate: north(30))
        XCTAssertTrue(engine.isNearManeuver, "still in the turn")
        engine.update(coordinate: north(200))
        XCTAssertFalse(engine.isNearManeuver)
    }

    func testGeometryDistances() {
        XCTAssertEqual(legEast, 983, accuracy: 15)
        XCTAssertEqual(legNorth, 1_112, accuracy: 10)
        let lengths = NavGeometry.cumulativeLengths(of: [start, corner, end])
        XCTAssertEqual(lengths.count, 3)
        XCTAssertEqual(lengths[0], 0)
        XCTAssertEqual(lengths[2], legEast + legNorth, accuracy: 0.001)
    }

    func testProjectionOnAndOffLine() throws {
        let points = [start, corner, end]
        let cumulative = NavGeometry.cumulativeLengths(of: points)
        let mid = try XCTUnwrap(NavGeometry.project(east(400), onto: points, cumulative: cumulative))
        XCTAssertEqual(mid.distanceAlongMeters, 400, accuracy: 2)
        XCTAssertEqual(mid.crossTrackMeters, 0, accuracy: 1)
        XCTAssertEqual(mid.segmentIndex, 0)

        // 0.001° north of leg 1 is about 111 m off the line.
        let offLine = NavCoordinate(latitude: 28.001, longitude: -81.995)
        let off = try XCTUnwrap(NavGeometry.project(offLine, onto: points, cumulative: cumulative))
        XCTAssertEqual(off.crossTrackMeters, 111, accuracy: 5)
    }

    func testStepAdvancementAndManeuverNow() {
        var engine = makeEngine()
        XCTAssertEqual(engine.currentStepIndex, 0)
        XCTAssertEqual(engine.nextStep?.instructions, "Turn left onto Babcock St")
        XCTAssertEqual(engine.distanceToNextManeuverMeters ?? -1, legEast, accuracy: 2)

        var prompts = engine.update(coordinate: east(legEast / 2))
        XCTAssertEqual(engine.currentStepIndex, 0)
        XCTAssertFalse(prompts.contains(.maneuverNow(stepIndex: 1)))

        prompts = engine.update(coordinate: north(50))
        XCTAssertEqual(engine.currentStepIndex, 1)
        XCTAssertTrue(prompts.contains(.maneuverNow(stepIndex: 1)))
        XCTAssertEqual(engine.nextStep?.instructions, "Arrive at destination")
    }

    func testAnnounceBandsFireOnceInOrder() {
        var engine = makeEngine()
        // 900 m before the corner: the 1,000 m band fires.
        var prompts = engine.update(coordinate: east(legEast - 900))
        XCTAssertEqual(prompts, [.announce(stepIndex: 1, bandMeters: 1_000)])
        // Same spot again: nothing repeats.
        prompts = engine.update(coordinate: east(legEast - 890))
        XCTAssertTrue(prompts.isEmpty)
        // Inside 400, then inside 150.
        prompts = engine.update(coordinate: east(legEast - 300))
        XCTAssertEqual(prompts, [.announce(stepIndex: 1, bandMeters: 400)])
        prompts = engine.update(coordinate: east(legEast - 100))
        XCTAssertEqual(prompts, [.announce(stepIndex: 1, bandMeters: 150)])
    }

    func testAnnounceBandJumpSkipsStaleBands() {
        var engine = makeEngine()
        // First fix is already 300 m out: only the 400 band is announced,
        // never a stale 1,000 m notice after it.
        let prompts = engine.update(coordinate: east(legEast - 300))
        XCTAssertEqual(prompts, [.announce(stepIndex: 1, bandMeters: 400)])
        let later = engine.update(coordinate: east(legEast - 250))
        XCTAssertTrue(later.isEmpty)
    }

    func testOffRouteNeedsSustainedFixes() {
        var engine = makeEngine()
        let offLine = NavCoordinate(latitude: 28.002, longitude: -81.995) // ~222 m north of leg 1
        XCTAssertTrue(engine.update(coordinate: offLine).isEmpty)
        XCTAssertTrue(engine.update(coordinate: offLine).isEmpty)
        XCTAssertEqual(engine.phase, .enRoute)
        let prompts = engine.update(coordinate: offLine)
        XCTAssertEqual(prompts, [.offRoute])
        XCTAssertEqual(engine.phase, .offRoute)
        // Once declared, it does not re-fire, and steps do not advance.
        XCTAssertTrue(engine.update(coordinate: offLine).isEmpty)
        XCTAssertEqual(engine.currentStepIndex, 0)
    }

    func testArrival() {
        var engine = makeEngine()
        _ = engine.update(coordinate: north(legNorth / 2))
        XCTAssertEqual(engine.phase, .enRoute)
        let prompts = engine.update(coordinate: end)
        XCTAssertEqual(engine.phase, .arrived)
        XCTAssertTrue(prompts.contains(.arrived))
        XCTAssertEqual(engine.distanceRemainingMeters, 0, accuracy: 1)
        // Arrived is terminal: later fixes change nothing.
        XCTAssertTrue(engine.update(coordinate: start).isEmpty)
        XCTAssertEqual(engine.phase, .arrived)
    }

    func testRemainingAndETAScaleWithProgress() {
        var engine = makeEngine()
        let total = engine.totalDistanceMeters
        XCTAssertEqual(total, legEast + legNorth, accuracy: 0.001)
        _ = engine.update(coordinate: east(legEast / 2))
        XCTAssertEqual(engine.distanceRemainingMeters, total - legEast / 2, accuracy: 2)
        XCTAssertEqual(engine.progressFraction, (legEast / 2) / total, accuracy: 0.01)
        XCTAssertEqual(engine.estimatedTimeRemaining, 600 * (total - legEast / 2) / total, accuracy: 5)
    }

    func testUpcomingStepsList() {
        var engine = makeEngine()
        _ = engine.update(coordinate: east(100))
        let upcoming = engine.upcomingSteps
        XCTAssertEqual(upcoming.count, 2)
        XCTAssertEqual(upcoming[0].step.instructions, "Turn left onto Babcock St")
        XCTAssertEqual(upcoming[0].distanceMeters, legEast - 100, accuracy: 2)
        XCTAssertEqual(upcoming[1].step.instructions, "Arrive at destination")
    }

    func testEmptyRouteIsInert() {
        var engine = NavigationEngine(route: NavRoutePlan(points: [], steps: [], expectedTravelTime: 0))
        XCTAssertTrue(engine.update(coordinate: start).isEmpty)
        XCTAssertEqual(engine.totalDistanceMeters, 0)
        XCTAssertNil(engine.nextStep)
        XCTAssertNil(engine.distanceToNextManeuverMeters)
    }

    func testOutAndBackKeepsReturnLegProgress() {
        // A → B → A retraces the same road. Without progress disambiguation
        // the return to A snaps to distance 0 and never arrives.
        let a = NavCoordinate(latitude: 28.0, longitude: -82.0)
        let b = NavCoordinate(latitude: 28.0, longitude: -81.99)
        let outbound = NavGeometry.distanceMeters(from: a, to: b)
        let plan = NavRoutePlan(
            points: [a, b, a],
            steps: [
                NavRouteStep(instructions: "Head east", distanceMeters: outbound),
                NavRouteStep(instructions: "Turn around", distanceMeters: outbound),
                NavRouteStep(instructions: "Arrive at destination", distanceMeters: 0),
            ],
            expectedTravelTime: 400
        )
        var engine = NavigationEngine(route: plan)
        _ = engine.update(coordinate: a)
        XCTAssertEqual(engine.distanceAlongMeters, 0, accuracy: 2)

        let midOut = NavCoordinate(latitude: 28.0, longitude: -81.995)
        _ = engine.update(coordinate: midOut)
        XCTAssertEqual(engine.distanceAlongMeters, outbound / 2, accuracy: 5)
        XCTAssertEqual(engine.currentStepIndex, 0)

        _ = engine.update(coordinate: b)
        XCTAssertEqual(engine.currentStepIndex, 1)
        XCTAssertEqual(engine.distanceAlongMeters, outbound, accuracy: 5)

        _ = engine.update(coordinate: midOut)
        XCTAssertEqual(engine.currentStepIndex, 1)
        XCTAssertEqual(engine.distanceAlongMeters, outbound + outbound / 2, accuracy: 8)
        XCTAssertEqual(engine.phase, .enRoute)

        let prompts = engine.update(coordinate: a)
        XCTAssertEqual(engine.phase, .arrived)
        XCTAssertTrue(prompts.contains(.arrived))
        XCTAssertEqual(engine.distanceRemainingMeters, 0, accuracy: 2)
        XCTAssertEqual(engine.distanceAlongMeters, outbound * 2, accuracy: 5)
    }

    func testAntimeridianProjectionUsesShortCrossing() throws {
        let west = NavCoordinate(latitude: 0, longitude: 179.999)
        let east = NavCoordinate(latitude: 0, longitude: -179.999)
        let hop = NavGeometry.distanceMeters(from: west, to: east)
        XCTAssertEqual(hop, 222, accuracy: 5)

        let points = [west, east]
        let cumulative = NavGeometry.cumulativeLengths(of: points)
        XCTAssertEqual(cumulative.last ?? -1, hop, accuracy: 0.001)

        let atEnd = try XCTUnwrap(NavGeometry.project(east, onto: points, cumulative: cumulative))
        XCTAssertEqual(atEnd.distanceAlongMeters, hop, accuracy: 2)
        XCTAssertEqual(atEnd.crossTrackMeters, 0, accuracy: 1)

        let mid = NavCoordinate(latitude: 0, longitude: 180)
        let midProjection = try XCTUnwrap(NavGeometry.project(mid, onto: points, cumulative: cumulative))
        XCTAssertEqual(midProjection.distanceAlongMeters, hop / 2, accuracy: 5)
        XCTAssertEqual(midProjection.crossTrackMeters, 0, accuracy: 2)

        var engine = NavigationEngine(route: NavRoutePlan(
            points: points,
            steps: [
                NavRouteStep(instructions: "Cross the date line", distanceMeters: hop),
                NavRouteStep(instructions: "Arrive at destination", distanceMeters: 0),
            ],
            expectedTravelTime: 60
        ))
        _ = engine.update(coordinate: west)
        XCTAssertEqual(engine.phase, .enRoute)
        XCTAssertGreaterThan(engine.distanceRemainingMeters, 100)
        let prompts = engine.update(coordinate: east)
        XCTAssertEqual(engine.phase, .arrived)
        XCTAssertTrue(prompts.contains(.arrived))
    }

    // MARK: MapKit step convention

    /// `MKRoute.steps` as MapKit really returns them: an empty zero-length
    /// first step, then steps whose instruction applies at their END.
    private var mapKitLegs: [NavRouteStep] {
        [
            NavRouteStep(instructions: "", distanceMeters: 0),
            NavRouteStep(instructions: "Turn left onto Babcock St", distanceMeters: legEast),
            NavRouteStep(instructions: "Arrive at the destination", distanceMeters: legNorth),
        ]
    }

    func testMapKitLegsShiftInstructionsToTheirManeuver() {
        let plan = NavRoutePlan(points: [start, corner, end], mapKitLegs: mapKitLegs, expectedTravelTime: 600)
        XCTAssertEqual(plan.steps, [
            NavRouteStep(instructions: "", distanceMeters: legEast),
            NavRouteStep(instructions: "Turn left onto Babcock St", distanceMeters: legNorth),
            NavRouteStep(instructions: "Arrive at the destination", distanceMeters: 0),
        ])
        XCTAssertEqual(plan.maneuvers, [.depart, .left, .arrive])
    }

    /// The defect this guards: the left turn was spoken at departure and the
    /// banner then showed the arrival instruction all the way to the turn.
    func testTurnIsAnnouncedAtTheTurnNotAtDeparture() {
        var engine = NavigationEngine(route: NavRoutePlan(
            points: [start, corner, end], mapKitLegs: mapKitLegs, expectedTravelTime: 600
        ))
        XCTAssertFalse(engine.update(coordinate: start).contains(.maneuverNow(stepIndex: 1)))
        XCTAssertEqual(engine.nextStep?.instructions, "Turn left onto Babcock St")
        XCTAssertEqual(engine.nextManeuver, .left)
        XCTAssertEqual(engine.distanceToNextManeuverMeters ?? -1, legEast, accuracy: 2)
        XCTAssertTrue(engine.update(coordinate: east(legEast - 20)).contains(.maneuverNow(stepIndex: 1)))
        _ = engine.update(coordinate: north(100))
        XCTAssertEqual(engine.nextStep?.instructions, "Arrive at the destination")
    }

    func testEmptyInstructionLegsOnlyAddDistance() {
        let plan = NavRoutePlan(points: [start, corner, end], mapKitLegs: [
            NavRouteStep(instructions: "Turn left", distanceMeters: 100),
            NavRouteStep(instructions: "", distanceMeters: 40),
            NavRouteStep(instructions: "Arrive", distanceMeters: 60),
        ], expectedTravelTime: 1)
        XCTAssertEqual(plan.steps.map(\.distanceMeters), [100, 100, 0])
        XCTAssertEqual(plan.steps.map(\.instructions), ["", "Turn left", "Arrive"])
        XCTAssertTrue(NavRoutePlan(points: [], mapKitLegs: [], expectedTravelTime: 0).steps.isEmpty)
    }

    // MARK: Turn-now timing

    func testManeuverNowFiresOnceBeforeTheTurn() {
        var engine = makeEngine()
        _ = engine.update(coordinate: east(legEast - 100))
        XCTAssertEqual(engine.update(coordinate: east(legEast - 30)), [.maneuverNow(stepIndex: 1)])
        // Still short of the corner: the banner keeps showing this turn.
        XCTAssertEqual(engine.currentStepIndex, 0)
        XCTAssertTrue(engine.update(coordinate: east(legEast - 10)).isEmpty)
        XCTAssertFalse(engine.update(coordinate: north(20)).contains(.maneuverNow(stepIndex: 1)))
        XCTAssertEqual(engine.currentStepIndex, 1)
    }

    func testNoAdvanceNoticeOnceTheTurnIsAtHand() {
        var engine = makeEngine()
        // First fix is already 30 m out: "now", without "in 500 feet" after it.
        XCTAssertEqual(engine.update(coordinate: east(legEast - 30)), [.maneuverNow(stepIndex: 1)])
    }

    // MARK: Prompt priority

    func testNextTurnsNoticeDoesNotCutOffTheTurnBeingSpoken() {
        // Chatter gives way to every prompt and never cuts anything off.
        for prompt in [NavVoicePriority.advance, .notice, .urgent] {
            XCTAssertTrue(prompt.interrupts(.chatter))
            XCTAssertFalse(NavVoicePriority.chatter.interrupts(prompt))
        }
        XCTAssertFalse(NavVoicePriority.chatter.interrupts(.chatter))
        XCTAssertFalse(NavVoicePriority.advance.interrupts(.urgent))
        XCTAssertFalse(NavVoicePriority.advance.interrupts(.notice))
        XCTAssertFalse(NavVoicePriority.notice.interrupts(.urgent))
        XCTAssertTrue(NavVoicePriority.advance.interrupts(.advance))
        for speaking in [NavVoicePriority.advance, .notice, .urgent] {
            XCTAssertTrue(NavVoicePriority.urgent.interrupts(speaking))
        }
    }

    // MARK: Maneuver shape

    func testManeuverFromBend() {
        XCTAssertEqual(NavManeuver(turnDegrees: nil), .straight)
        XCTAssertEqual(NavManeuver(turnDegrees: 5), .straight)
        XCTAssertEqual(NavManeuver(turnDegrees: 30), .slightRight)
        XCTAssertEqual(NavManeuver(turnDegrees: -30), .slightLeft)
        XCTAssertEqual(NavManeuver(turnDegrees: 90), .right)
        XCTAssertEqual(NavManeuver(turnDegrees: -90), .left)
        XCTAssertEqual(NavManeuver(turnDegrees: 178), .uTurn)
        XCTAssertEqual(NavManeuver(turnDegrees: -178), .uTurn)
    }

    /// Step distances that put the maneuver ~30 m short of the drawn corner
    /// must still give the left arrow.
    func testManeuverSurvivesStepDistancesThatMissTheCorner() {
        let plan = NavRoutePlan(points: [start, corner, end], mapKitLegs: [
            NavRouteStep(instructions: "Turn left", distanceMeters: legEast - 30),
            NavRouteStep(instructions: "Arrive", distanceMeters: legNorth + 30),
        ], expectedTravelTime: 1)
        XCTAssertEqual(plan.maneuvers, [.depart, .left, .arrive])
    }

    func testBendReadsRightTurnAcrossARoundedCorner() throws {
        // East, a short diagonal cutting the corner, then south.
        let points = [
            NavCoordinate(latitude: 28.0, longitude: -82.0),
            NavCoordinate(latitude: 28.0, longitude: -81.99),
            NavCoordinate(latitude: 27.99995, longitude: -81.98995),
            NavCoordinate(latitude: 27.99, longitude: -81.98995),
        ]
        let cumulative = NavGeometry.cumulativeLengths(of: points)
        let bend = try XCTUnwrap(NavGeometry.bendDegrees(at: cumulative[1], points: points, cumulative: cumulative))
        XCTAssertEqual(NavManeuver(turnDegrees: bend), .right)
    }
}
