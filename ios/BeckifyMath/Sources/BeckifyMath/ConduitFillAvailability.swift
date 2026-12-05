import Foundation

/// #490: Conduit Fill never silently substitutes a trade size, conductor size, or insulation row.
/// These checks produce the in-tool message the view shows *before* Calculate, and they mirror the
/// `CalcError.notListed` that `ConduitFill.calculate` throws, so a missing combination never reads as a number.
public enum ConduitFillAvailability {
    /// Message when `trade` is not a Chapter 9 Table 4 size for `raceway`; nil when it is listed.
    /// The tool keeps the requested size (no swap to another row) and asks the user to pick a listed one.
    public static func tradeNotice(raceway: RacewayKind, trade: String) -> String? {
        guard NECTables.racewayInternalArea(kind: raceway, trade: trade) == nil else { return nil }
        let listed = NECTables.tradeSizes(for: raceway)
        let range = listed.first.flatMap { first in listed.last.map { "\(first)–\($0) in" } } ?? "none"
        return "\(trade) in is not a Chapter 9 Table 4 size for \(raceway.displayName) (listed: \(range)). Pick a listed trade size — Beckify will not substitute another size."
    }

    /// Message when a conductor size / insulation pair has no Chapter 9 Table 5 area; nil when listed.
    public static func conductorNotice(size: String, insulation: ConductorInsulationKind) -> String? {
        guard NECTables.conductorArea(size: size, insulation: insulation) == nil else { return nil }
        return "\(sizeLabel(size)) \(insulation.displayName) is not in Chapter 9 Table 5. Pick a listed size or insulation — Beckify will not substitute another row."
    }

    /// AWG / kcmil label for a known size; an unknown size is shown exactly as given (never relabeled as AWG).
    static func sizeLabel(_ size: String) -> String {
        NECTables.wireSizeOrder.contains(size) ? NECTables.wireLabel(size) : "Size \(size)"
    }

    /// Every missing-row message for the current inputs, in input order, de-duplicated.
    public static func notices(groups: [ConduitFillGroup], raceway: RacewayKind, trade: String) -> [String] {
        var out: [String] = []
        for group in groups {
            if let notice = conductorNotice(size: group.size, insulation: group.insulation), !out.contains(notice) {
                out.append(notice)
            }
        }
        if let notice = tradeNotice(raceway: raceway, trade: trade) {
            out.append(notice)
        }
        return out
    }

    /// Saved/restored insulation raw value. Unknown values return nil instead of silently becoming THHN.
    public static func restoredInsulation(_ raw: String?) -> ConductorInsulationKind? {
        raw.flatMap(ConductorInsulationKind.init(rawValue:))
    }

    /// The fill-row note for the recommended EGC, naming the insulation area actually used.
    /// Mixed mode counts the EGC with the THHN Table 5 area; that assumption is stated, not hidden.
    public static func egcNote(
        egcLabel: String,
        egcSize: String,
        insulation: ConductorInsulationKind,
        countEGC: Bool
    ) -> (note: String, counted: Bool) {
        guard countEGC else { return ("Recommended, not added", false) }
        guard NECTables.conductorArea(size: egcSize, insulation: insulation) != nil else {
            return ("No Table 5 area for \(egcLabel) \(insulation.displayName) — not added to the fill", false)
        }
        return ("Added 1 × \(egcLabel) (\(insulation.displayName) Table 5 area)", true)
    }
}
