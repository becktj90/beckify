import XCTest
@testable import BeckifyMath

final class CrewTalkClipCachePolicyTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let mb: Int64 = 1_024 * 1_024

    private func clip(_ name: String, mb size: Int64 = 1, daysAgo: Double = 0) -> CrewTalkClipCacheEntry {
        CrewTalkClipCacheEntry(name: name, bytes: size * mb, modified: now.addingTimeInterval(-daysAgo * 86_400))
    }

    private let small = CrewTalkClipCachePolicy(maxBytes: 10 * 1_024 * 1_024, maxCount: 3, maxAge: 14 * 86_400, staleTempAge: 3_600)

    func testStandardLimitsAreDocumented() {
        let policy = CrewTalkClipCachePolicy.standard
        XCTAssertEqual(policy.maxBytes, 150 * 1_024 * 1_024)
        XCTAssertEqual(policy.maxCount, 40)
        XCTAssertEqual(policy.maxAge, 14 * 86_400)
    }

    func testUnderLimitsRemovesNothing() {
        let entries = [clip("Bodie-a.mp4"), clip("Tito-b.mp4", daysAgo: 2)]
        XCTAssertEqual(small.namesToRemove(from: entries, now: now), [])
    }

    func testRemovesOldestOverCountLimit() {
        let entries = [
            clip("a.mp4", daysAgo: 1), clip("b.mp4", daysAgo: 4), clip("c.mp4", daysAgo: 3),
            clip("d.mp4", daysAgo: 2), clip("e.mp4", daysAgo: 0.5),
        ]
        XCTAssertEqual(small.namesToRemove(from: entries, now: now), ["b.mp4", "c.mp4"])
    }

    func testRemovesOldestOverSizeLimit() {
        let entries = [
            clip("a.mp4", mb: 6, daysAgo: 3), clip("b.mp4", mb: 6, daysAgo: 2), clip("c.mp4", mb: 6, daysAgo: 1),
        ]
        // 18 MB over a 10 MB cap: drop oldest until <= 10 MB, so a and b go.
        XCTAssertEqual(small.namesToRemove(from: entries, now: now), ["a.mp4", "b.mp4"])
    }

    func testRemovesExpiredEvenWhenUnderLimits() {
        let entries = [clip("fresh.mp4", daysAgo: 1), clip("stale.mp4", daysAgo: 15)]
        XCTAssertEqual(small.namesToRemove(from: entries, now: now), ["stale.mp4"])
    }

    func testNeverRemovesProtectedClip() {
        let entries = [
            clip("old.mp4", mb: 20, daysAgo: 30), clip("a.mp4", daysAgo: 2), clip("b.mp4", daysAgo: 1),
        ]
        let removed = small.namesToRemove(from: entries, now: now, protecting: ["old.mp4"])
        XCTAssertFalse(removed.contains("old.mp4"))
        // The protected oversized clip stays, so the others are trimmed to fit what is left.
        XCTAssertEqual(removed, ["a.mp4", "b.mp4"])
    }

    func testProtectedNewestClipSurvivesTightCount() {
        let tight = CrewTalkClipCachePolicy(maxBytes: 100 * 1_024 * 1_024, maxCount: 1, maxAge: 86_400, staleTempAge: 3_600)
        let entries = [clip("new.mp4", daysAgo: 0), clip("older.mp4", daysAgo: 0.5)]
        XCTAssertEqual(tight.namesToRemove(from: entries, now: now, protecting: ["new.mp4"]), ["older.mp4"])
    }

    func testTempRenderFilesAreIgnoredUntilStale() {
        let tmp = "3F2504E0-4F89-11D3-9A0C-0305E82C3301.mp4"
        XCTAssertTrue(CrewTalkClipCachePolicy.isInProgressTemp(tmp))
        XCTAssertFalse(CrewTalkClipCachePolicy.isInProgressTemp("Bodie-3F2504E0.mp4"))
        // Fresh temp: never deleted, never counted toward limits.
        let fresh = CrewTalkClipCacheEntry(name: tmp, bytes: 500 * mb, modified: now.addingTimeInterval(-60))
        XCTAssertEqual(small.namesToRemove(from: [fresh, clip("a.mp4")], now: now), [])
        // Orphaned temp from a crash hours ago: cleaned up.
        let orphan = CrewTalkClipCacheEntry(name: tmp, bytes: mb, modified: now.addingTimeInterval(-7_200))
        XCTAssertEqual(small.namesToRemove(from: [orphan], now: now), [tmp])
    }

    func testIgnoresNonMP4Files() {
        let entries = [
            CrewTalkClipCacheEntry(name: ".DS_Store", bytes: mb, modified: now.addingTimeInterval(-90 * 86_400)),
            CrewTalkClipCacheEntry(name: "notes.txt", bytes: 900 * mb, modified: now),
        ]
        XCTAssertEqual(small.namesToRemove(from: entries, now: now), [])
    }

    func testEmptyFolderAndDeterministicTies() {
        XCTAssertEqual(small.namesToRemove(from: [], now: now), [])
        let tied = [clip("b.mp4"), clip("a.mp4"), clip("c.mp4"), clip("d.mp4")]
        XCTAssertEqual(small.namesToRemove(from: tied, now: now), ["a.mp4"])
    }
}
