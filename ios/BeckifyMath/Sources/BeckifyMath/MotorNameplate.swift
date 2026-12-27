import Foundation

public enum MotorNameplateType: String, Codable, CaseIterable, Sendable, Hashable {
    case singlePhase = "1ph"
    case squirrelCageOther = "sc-bde"
    case squirrelCageEnergyEfficient = "sc-ee"
    case synchronous = "sync"
    case woundRotor = "wound"
    case dc = "dc"

    public var label: String {
        switch self {
        case .singlePhase: return "Single-phase AC"
        case .squirrelCageOther: return "Squirrel-cage (other than Design B EE/PE)"
        case .squirrelCageEnergyEfficient: return "Squirrel-cage Design B EE/PE"
        case .synchronous: return "Synchronous AC"
        case .woundRotor: return "Wound-rotor AC"
        case .dc: return "DC (constant voltage)"
        }
    }
}

public enum MotorSCPDDevice: String, Codable, CaseIterable, Sendable {
    case nontimeDelayFuse = "ntd"
    case dualElementFuse = "td"
    case instantaneousBreaker = "inst"
    case inverseTimeBreaker = "inv"

    public var label: String {
        switch self {
        case .nontimeDelayFuse: return "Nontime-delay fuse"
        case .dualElementFuse: return "Dual-element time-delay fuse"
        case .instantaneousBreaker: return "Instantaneous-trip breaker"
        case .inverseTimeBreaker: return "Inverse-time breaker"
        }
    }
}

public struct MotorOverloadResult: Equatable, Sendable {
    public var percent: Double
    public var amps: Double
    public var article: String
    public var reason: String
}

public struct MotorSCPDResult: Equatable, Sendable {
    public var percent: Double
    public var rawAmps: Double
    public var nextStandardAmps: Int?
    public var article: String
    public var motorTypeLabel: String
    public var deviceLabel: String

    /// Raw planning value, e.g. "112" or "112.5".
    public var rawAmpsText: String { FormatTrace.trimmed(rawAmps, digits: 1) }

    /// Standard device rating, or the raw maximum setting when there is none
    /// (instantaneous-trip, 430.52(C)(3)).
    public var displayAmpsText: String {
        if let next = nextStandardAmps { return "\(next) A" }
        return "\(rawAmpsText) A maximum setting"
    }

    public var displayCaption: String {
        nextStandardAmps == nil ? "SCPD maximum setting" : "SCPD"
    }

    /// Result-row text: "31.3 A → 35 A", "35 A" when that is already a standard size, or "112 A maximum setting".
    public var resultRowText: String {
        if let next = nextStandardAmps {
            return rawAmpsText == "\(next)" ? "\(next) A" : "\(rawAmpsText) A → \(next) A"
        }
        return "\(rawAmpsText) A maximum setting"
    }
}

public struct LockedRotorResult: Equatable, Sendable {
    public var letter: String
    public var kvaPerHPMin: Double
    public var kvaPerHPMax: Double?
    public var ampsMin: Double?
    public var ampsMax: Double?
    public var article: String
    public var note: String
}

public struct MotorNameplateResult: Equatable, Sendable {
    public var fla: Double
    public var tableFullLoadAmps: Double
    public var sizingCurrentBasis: String
    public var horsepower: Double?
    public var overload: MotorOverloadResult
    public var overloadNext: MotorOverloadResult
    public var scpd: MotorSCPDResult
    public var conductorRequiredAmps: Double
    public var suggestedConductorSize: String?
    public var suggestedConductorAmpacity: Double?
    public var lockedRotor: LockedRotorResult?
    public var formula: String
    /// Set when the nameplate current is too far from the table current to be the same motor at this voltage.
    public var nameplateNote: String? = nil
}

/// Nameplate → overload / SCPD / 430.22 conductor math. Structured OCR lives in
/// `NameplateFieldParser` / Motor Nameplate OCR; this module only consumes
/// reviewed numeric fields.
public enum MotorNameplate {
    /// NEC Table 430.52(C)(1) percentages: ntd, td, inst, inv.
    private static let table430_52: [MotorNameplateType: (ntd: Double, td: Double, inst: Double, inv: Double)] = [
        .singlePhase: (300, 175, 800, 250),
        .squirrelCageOther: (300, 175, 800, 250),
        .squirrelCageEnergyEfficient: (300, 175, 1100, 250),
        .synchronous: (300, 175, 800, 250),
        .woundRotor: (150, 150, 800, 150),
        .dc: (150, 150, 250, 150),
    ]

    /// NEMA MG-1 Table 10-1 / NEC 430.7(B) code-letter locked-rotor kVA/HP ranges.
    private static let codeLetterRanges: [String: (Double, Double?)] = [
        "A": (0, 3.14), "B": (3.15, 3.54), "C": (3.55, 3.99), "D": (4.0, 4.49),
        "E": (4.5, 4.99), "F": (5.0, 5.59), "G": (5.6, 6.29), "H": (6.3, 7.09),
        "J": (7.1, 7.99), "K": (8.0, 8.99), "L": (9.0, 9.99), "M": (10.0, 11.19),
        "N": (11.2, 12.49), "P": (12.5, 13.99), "R": (14.0, 15.99), "S": (16.0, 17.99),
        "T": (18.0, 19.99), "U": (20.0, 22.39), "V": (22.4, nil),
    ]

    public static func overloadPercent(serviceFactor: Double?, temperatureRiseC: Double?) -> (pct: Double, reason: String) {
        let sfOK = (serviceFactor ?? 0) >= 1.15
        let riseOK = (temperatureRiseC ?? .infinity) > 0 && (temperatureRiseC ?? .infinity) <= 40
        if sfOK || riseOK {
            return (125, "SF ≥ 1.15 or temperature rise ≤ 40°C")
        }
        return (115, "all other motors")
    }

    public static func overloadNextHigherPercent(serviceFactor: Double?, temperatureRiseC: Double?) -> Double {
        let base = overloadPercent(serviceFactor: serviceFactor, temperatureRiseC: temperatureRiseC)
        return base.pct == 125 ? 140 : 130
    }

    public static func scpdPercent(motorType: MotorNameplateType, device: MotorSCPDDevice) -> Double {
        let row = table430_52[motorType] ?? table430_52[.squirrelCageOther]!
        switch device {
        case .nontimeDelayFuse: return row.ntd
        case .dualElementFuse: return row.td
        case .instantaneousBreaker: return row.inst
        case .inverseTimeBreaker: return row.inv
        }
    }

    public static func lockedRotor(
        codeLetter: String?,
        horsepower: Double?,
        volts: Double?,
        phases: Int
    ) -> LockedRotorResult? {
        guard let raw = codeLetter?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        let key = raw.uppercased()
        guard let range = codeLetterRanges[key] else { return nil }
        var ampsMin: Double?
        var ampsMax: Double?
        if let hp = horsepower, hp > 0, let v = volts, v > 0 {
            func amps(_ kvaPerHp: Double) -> Double {
                let va = kvaPerHp * hp * 1000
                return phases == 1 ? va / v : va / (sqrt(3) * v)
            }
            ampsMin = amps(range.0)
            if let hi = range.1 { ampsMax = amps(hi) }
        }
        return LockedRotorResult(
            letter: key,
            kvaPerHPMin: range.0,
            kvaPerHPMax: range.1,
            ampsMin: ampsMin,
            ampsMax: ampsMax,
            article: "NEC 430.7(B); NEMA MG-1 Table 10-1",
            note: "Table range, not a substitute for manufacturer LRA."
        )
    }

    public static func analyze(
        fla: Double,
        phases: Int,
        horsepower: Double? = nil,
        kilowatts: Double? = nil,
        volts: Double? = nil,
        serviceFactor: Double? = nil,
        temperatureRiseC: Double? = nil,
        motorType: MotorNameplateType = .squirrelCageOther,
        device: MotorSCPDDevice = .inverseTimeBreaker,
        material: ConductorMaterial = .copper,
        codeLetter: String? = nil,
        tableFullLoadAmps: Double? = nil
    ) throws -> MotorNameplateResult {
        let i = try Positive.require(fla, name: "Nameplate FLA")
        guard phases == 1 || phases == 3 else {
            throw CalcError.outOfRange("Phase must be 1 or 3.")
        }

        var hp = horsepower
        if (hp == nil || (hp ?? 0) <= 0), let kw = kilowatts, kw > 0 {
            hp = kw / 0.746
        }

        // 430.6(A)(1): table FLC sizes branch conductors and SCPD;
        // reviewed nameplate FLA remains the overload basis (430.32).
        let sizingAmps: Double
        let sizingBasis: String
        var nameplateNote: String?
        if let supplied = tableFullLoadAmps {
            sizingAmps = try Positive.require(supplied, name: "Reviewed NEC table FLC")
            sizingBasis = "User-reviewed NEC table FLC (430.6(A)(1))"
        } else {
            let supported = motorType == .singlePhase || motorType == .squirrelCageOther ||
                motorType == .squirrelCageEnergyEfficient || motorType == .woundRotor
            let table = phases == 3 ? MotorFLA.table430_250 : MotorFLA.table430_248
            guard supported,
                  let hp, hp.isFinite, hp > 0,
                  let volts, volts.isFinite, volts > 0,
                  let column = MotorFLA.tableVoltage(forSystemVolts: volts, threePhase: phases == 3),
                  let columnVolts = Double(column), (0.95...1.06).contains(volts / columnVolts),
                  let row = tableRow(for: hp, in: table),
                  let amps = row.amps(at: column) else {
                throw CalcError.missing("reviewed NEC table FLC — provide HP and a supported voltage, or enter table current explicitly; do not substitute nameplate FLA")
            }
            sizingAmps = amps
            sizingBasis = "NEC Table \(phases == 3 ? "430.250" : "430.248"), \(row.horsepower) HP, \(column) V (430.6(A)(1))"
            nameplateNote = mismatchNote(fla: i, row: row, column: column, tableAmps: amps)
        }

        let ol = overloadPercent(serviceFactor: serviceFactor, temperatureRiseC: temperatureRiseC)
        let olNextPct = overloadNextHigherPercent(serviceFactor: serviceFactor, temperatureRiseC: temperatureRiseC)
        let scpdPct = scpdPercent(motorType: motorType, device: device)
        let scpdRaw = sizingAmps * scpdPct / 100
        let conductorNeed = MotorFLA.conductorAmps(fla: sizingAmps)

        var size: String?
        var sizeAmp: Double?
        if let pick = try? WireAmpacity.smallestConductor(loadAmps: conductorNeed, material: material) {
            size = pick.size
            sizeAmp = Double(pick.ampacity)
        }

        return MotorNameplateResult(
            fla: i,
            tableFullLoadAmps: sizingAmps,
            sizingCurrentBasis: sizingBasis,
            horsepower: hp,
            overload: MotorOverloadResult(
                percent: ol.pct,
                amps: i * ol.pct / 100,
                article: "NEC 430.32(A)(1)",
                reason: ol.reason
            ),
            overloadNext: MotorOverloadResult(
                percent: olNextPct,
                amps: i * olNextPct / 100,
                article: "NEC 430.32(C)",
                reason: "next higher size if motor will not start"
            ),
            scpd: MotorSCPDResult(
                percent: scpdPct,
                rawAmps: scpdRaw,
                // 430.52(C)(3): the instantaneous-trip setting is a maximum, not a standard device rating.
                nextStandardAmps: device == .instantaneousBreaker ? nil : NECTables.nextStandardOCPD(scpdRaw),
                article: "NEC Table 430.52(C)(1)",
                motorTypeLabel: motorType.label,
                deviceLabel: device.label
            ),
            conductorRequiredAmps: conductorNeed,
            suggestedConductorSize: size,
            suggestedConductorAmpacity: sizeAmp,
            lockedRotor: lockedRotor(codeLetter: codeLetter, horsepower: hp, volts: volts, phases: phases),
            formula: "OL ≤ % × nameplate FLA; SCPD ≤ Table 430.52(C)(1) % × table FLC; conductor ≥ 125% × table FLC (430.6(A)(1), 430.22)",
            nameplateNote: nameplateNote
        )
    }

    /// Metric plates land a little off the horsepower rows: 7.5 kW is 10.05 HP by arithmetic and a 10 HP motor.
    private static func tableRow(for horsepower: Double, in table: [MotorFLARow]) -> MotorFLARow? {
        func distance(_ row: MotorFLARow) -> Double {
            guard let value = MotorFLA.horsepowerValue(row.horsepower), value > 0 else { return .infinity }
            return abs(value - horsepower) / value
        }
        return table.min { distance($0) < distance($1) }.flatMap { distance($0) <= 0.02 ? $0 : nil }
    }

    /// Real motors run from about 60 % to 135 % of the table current (slow motors run high).
    /// Past that, the usual cause is reading the other voltage on a dual-voltage plate.
    private static func mismatchNote(fla: Double, row: MotorFLARow, column: String, tableAmps: Double) -> String? {
        guard !(0.6...1.35).contains(fla / tableAmps) else { return nil }
        func text(_ amps: Double) -> String { String(format: "%g", amps) }
        var note = "\(text(fla)) A is far from the \(text(tableAmps)) A in the table for \(row.horsepower) HP at \(column) V."
        let others = ["115", "200", "208", "230", "460", "575"].filter { $0 != column }
        if let other = others.min(by: { abs((row.amps(at: $0) ?? .infinity) - fla) < abs((row.amps(at: $1) ?? .infinity) - fla) }),
           let amps = row.amps(at: other), (0.8...1.15).contains(fla / amps) {
            note += " It fits \(other) V, where the table says \(text(amps)) A."
        }
        return note + " Check the voltage and current on the plate before setting the overload."
    }
}
