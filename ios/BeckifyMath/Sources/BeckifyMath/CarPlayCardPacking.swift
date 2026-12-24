// MARK: - CarPlay card row packing
//
// Pure math for laying out the Gauges screen's full-height cards
// (CarPlayDriveScene). Card elements are drawn at their image's natural
// size, leading-aligned — CarPlay does not stretch them to fill the row —
// so how many cards belong in a row has to come from the display width.
// Deciding it from the CPListTemplate item budget alone put two ~168 pt
// cards in each row of the Bolt's wide display and left the right ~40% of
// every row empty (head-unit test, Dec 24, 2026, DIAGNOSIS.md defect 1).
//
// The first width-based pass (PR #569) divided the full window width by
// the card width. Measuring the head-unit photos says that overshoots on
// the Bolt: the window is ~1,113 pt wide, but the app rail and the list's
// own insets take the leading ~14% of it, so only ~968 pt is list content
// and 5 cards fit — not the 6 the raw window division yields. A sixth card
// in a row would be dropped by CarPlay (single-line row) or wrapped onto
// a second line inside the row (multi-line row); neither is the layout
// the screen promises. The allowance below is that measurement, kept
// proportional so narrow displays are not over-reserved.

public enum CarPlayCardPacking {
    /// Share of the window width that is never list content: the CarPlay
    /// app rail on the leading edge plus the list's side insets. Measured
    /// at ~14% on the Bolt head unit (Dec 24, 2026 photos); 13% with a
    /// fixed floor so the estimate stays conservative.
    public static let railFraction = 0.13
    /// The rail and insets never shrink below this, however narrow the
    /// display: on a small screen the rail is a fixed-size element.
    public static let minimumRailAllowance: Double = 96
    /// Points of spacing CarPlay leaves between neighbouring cards in a
    /// row. The system does not publish it; 12 is deliberately on the
    /// generous side so a boundary case errs toward one card fewer, whose
    /// row still reads as full, rather than one card too many, which
    /// CarPlay drops or wraps.
    public static let defaultSpacing: Double = 12

    /// The width actually available to a list row inside a window of the
    /// given width. Zero for a non-positive window width.
    public static func contentWidth(windowWidth: Double) -> Double {
        guard windowWidth > 0 else { return 0 }
        let allowance = max(windowWidth * railFraction, minimumRailAllowance)
        return max(0, windowWidth - allowance)
    }

    /// How many cards of `cardWidth` fit side by side in a window of
    /// `windowWidth`, capped at the system's per-row image limit.
    /// Returns 0 when the window width is unknown (zero or negative), so
    /// the caller can fall back to budget-driven packing instead of
    /// guessing; a known-but-narrow window still returns at least 1.
    public static func cardsPerRow(
        windowWidth: Double,
        cardWidth: Double,
        spacing: Double = defaultSpacing,
        systemCap: Int
    ) -> Int {
        guard windowWidth > 0, cardWidth > 0 else { return 0 }
        let fit = Int((contentWidth(windowWidth: windowWidth) + spacing) / (cardWidth + spacing))
        return min(max(1, systemCap), max(1, fit))
    }

    /// Row sizes for `count` cards under a row budget and a per-row cap.
    ///
    /// - `maxPerRow` is the width-derived cap from `cardsPerRow`; pass 0
    ///   when the window width is unknown, and the budget alone decides.
    /// - `systemCap` is the system's per-row image limit
    ///   (`CPMaximumNumberOfGridImages`); no row ever exceeds it unless
    ///   the row budget itself forces more per row than the system
    ///   allows, in which case rows are clamped to the cap and the
    ///   overflow is truncated at `maxRows` — the behaviour the scene
    ///   shipped with, kept for a corner real cars do not reach
    ///   (budgets are ≥ 12 items, tile counts are ~14).
    /// - Rows are balanced: sizes differ by at most one, larger rows
    ///   first, so 13 cards at 5 per row pack as [5, 4, 4], never
    ///   [5, 5, 3] or [6, 6, 1]. A lone card in the last row reads as a
    ///   rendering bug on the head unit even when the math allowed it.
    /// - The budget always wins over the width cap: if fitting every
    ///   card inside `maxRows` needs more per row than the width
    ///   suggests, more per row it is (the rows are multi-line, so
    ///   CarPlay wraps instead of dropping cards).
    public static func chunks(count: Int, maxRows: Int, maxPerRow: Int, systemCap: Int) -> [Int] {
        guard count > 0, maxRows > 0 else { return [] }
        let rowCap = max(1, systemCap)
        let needed = (count + maxRows - 1) / maxRows
        let widthCap = maxPerRow > 0 ? max(1, maxPerRow) : needed
        let perRow = min(count, max(needed, min(widthCap, rowCap)))
        let effectivePerRow = min(perRow, rowCap)
        let rows = min(maxRows, (count + effectivePerRow - 1) / effectivePerRow)
        let total = min(count, rows * effectivePerRow)
        let base = total / rows
        let extra = total % rows
        return (0..<rows).map { base + ($0 < extra ? 1 : 0) }
    }
}
