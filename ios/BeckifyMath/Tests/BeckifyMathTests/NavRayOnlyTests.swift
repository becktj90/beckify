import XCTest
@testable import BeckifyMath

/// Street names in another voice did not sound like one person guiding, so
/// Ray's prompts are Ray alone and the screen shows the name.
final class NavRayOnlyTests: XCTestCase {
    private func ray() throws -> NavVoicePack {
        let folder = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Beckify/Drive/VoicePacks/ray-delgado/pack.json")
        return try JSONDecoder().decode(NavVoicePack.self, from: Data(contentsOf: folder))
    }

    private func clips(_ instruction: String, _ pack: NavVoicePack) -> [String]? {
        NavVoicePlanner.pieces(for: .maneuver(instruction: instruction, distance: NavSpokenDistance(meters: 150, speedUnit: .mph)), pack: pack)?
            .map { if case .clip(let file) = $0 { return file } else { return "another voice" } }
    }

    func testNoDirectionWithAStreetNameNeedsAnotherVoice() throws {
        let pack = try ray()
        for instruction in [
            "Turn left onto San Jose Blvd", "Turn right onto N Alafaya Trl", "Keep left toward Semoran Blvd", "Take exit 42B toward St Augustine",
            "Take exit 180 onto I-95 N", "Merge onto I-4 W", "Continue onto S Patrick Dr", "Continue on US-1",
        ] {
            let said = try XCTUnwrap(clips(instruction, pack), instruction)
            XCTAssertFalse(said.contains("another voice"), instruction)
        }
        let start = NavVoicePlanner.pieces(for: .departure(instruction: "Head east on Alafaya Trl"), pack: pack) ?? []
        XCTAssertFalse(start.contains { if case .speech = $0 { return true } else { return false } })
    }

    /// Dropping the letter would send someone to 42A.
    func testALetteredExitIsNotCalledByHalfItsNumber() throws {
        let pack = try ray()
        XCTAssertEqual(clips("Take exit 42B toward St Augustine", pack)?.last, pack.fragments["take the exit"])
    }

    func testContinueIsOnlyStraightOnWhenItNamesARoad() throws {
        let pack = try ray()
        XCTAssertEqual(clips("Continue onto S Patrick Dr", pack)?.last, pack.fragments["continue straight"])
        XCTAssertNil(clips("Continue to the left", pack))
    }
}
