import Foundation

/// One file in the Crew Talk clip cache (`Caches/CrewTalkClips`).
public struct CrewTalkClipCacheEntry: Equatable, Sendable {
    public var name: String
    public var bytes: Int64
    public var modified: Date

    public init(name: String, bytes: Int64, modified: Date) {
        self.name = name
        self.bytes = bytes
        self.modified = modified
    }
}

/// Which cached clips to delete so the folder stays small. Pure logic, no file access.
///
/// Limits (the clips are cheap to re-render from the cached voice recording, so a tight cap is fine):
/// - at most `maxBytes` of finished clips in total (default 150 MB, about 40 clips at ~3.5 MB),
/// - at most `maxCount` finished clips (default 40),
/// - nothing older than `maxAge` (default 14 days), judged by modification date. The app touches
///   a clip each time it is reused, so "older" means "not used for 14 days".
///
/// Over a limit, the oldest clips go first. Names in `protecting` (the clip just made or reused)
/// are never returned. Files that are not `.mp4` are never touched. A temp file mid-render is a
/// bare-UUID `.mp4`; it is left alone until it is `staleTempAge` old (an orphan from a crash).
public struct CrewTalkClipCachePolicy: Equatable, Sendable {
    public var maxBytes: Int64
    public var maxCount: Int
    public var maxAge: TimeInterval
    public var staleTempAge: TimeInterval

    public static let standard = CrewTalkClipCachePolicy(
        maxBytes: 150 * 1_024 * 1_024,
        maxCount: 40,
        maxAge: 14 * 24 * 3_600,
        staleTempAge: 6 * 3_600
    )

    public init(maxBytes: Int64, maxCount: Int, maxAge: TimeInterval, staleTempAge: TimeInterval) {
        self.maxBytes = maxBytes
        self.maxCount = maxCount
        self.maxAge = maxAge
        self.staleTempAge = staleTempAge
    }

    /// True for the render's in-progress file: `<UUID>.mp4`.
    public static func isInProgressTemp(_ name: String) -> Bool {
        guard name.lowercased().hasSuffix(".mp4") else { return false }
        return UUID(uuidString: String(name.dropLast(4))) != nil
    }

    /// File names to delete, oldest first.
    public func namesToRemove(
        from entries: [CrewTalkClipCacheEntry],
        now: Date,
        protecting: Set<String> = []
    ) -> [String] {
        var remove: [(name: String, modified: Date)] = []
        var kept: [CrewTalkClipCacheEntry] = []

        for entry in entries where entry.name.lowercased().hasSuffix(".mp4") {
            let age = now.timeIntervalSince(entry.modified)
            if Self.isInProgressTemp(entry.name) {
                if age > staleTempAge, !protecting.contains(entry.name) {
                    remove.append((entry.name, entry.modified))
                }
                continue
            }
            if age > maxAge, !protecting.contains(entry.name) {
                remove.append((entry.name, entry.modified))
            } else {
                kept.append(entry)
            }
        }

        // Oldest first; name breaks ties so the result is deterministic.
        kept.sort { $0.modified != $1.modified ? $0.modified < $1.modified : $0.name < $1.name }
        var count = kept.count
        var bytes = kept.reduce(Int64(0)) { $0 + max($1.bytes, 0) }
        for entry in kept where count > maxCount || bytes > maxBytes {
            if protecting.contains(entry.name) { continue }
            remove.append((entry.name, entry.modified))
            count -= 1
            bytes -= max(entry.bytes, 0)
        }

        remove.sort { $0.modified != $1.modified ? $0.modified < $1.modified : $0.name < $1.name }
        return remove.map(\.name)
    }
}
