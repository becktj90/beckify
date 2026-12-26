/// How many gauge cards go in each CarPlay list row.
///
/// CarPlay wraps a multi-line row at the display's real width, so the app
/// must not work out the width itself. It used to: `carWindow` belongs to
/// navigation apps, and when its width was unknown the cards were split into
/// rows of two, leaving more than half of the Bolt's screen empty
/// (head-unit photo, Dec 26, 2026).
public enum CarPlayCardPacking {
    /// One row holds every card, up to `systemCap` cards
    /// (`CPMaximumNumberOfGridImages`); CarPlay ignores any beyond that.
    /// Only a larger set needs another row, and never more than `maxRows`.
    public static func rows(count: Int, maxRows: Int, systemCap: Int) -> [Int] {
        guard count > 0, maxRows > 0 else { return [] }
        let cap = max(1, systemCap)
        return stride(from: 0, to: count, by: cap).prefix(maxRows).map { min(cap, count - $0) }
    }
}
