import Foundation

public struct MotorFLARow: Equatable, Sendable {
    public var horsepower: String
    public var amps: [String: Double?]

    public init(horsepower: String, amps: [String: Double?]) {
        self.horsepower = horsepower
        self.amps = amps
    }

    public func amps(at voltage: String) -> Double? {
        amps[voltage] ?? nil
    }
}

/// NEC Tables 430.248 (1Ø) and 430.250 (3Ø squirrel-cage). Use table FLA for
/// conductor and OCPD sizing per 430.6(A)(1), not nameplate current.
public enum MotorFLA {
    public static let singlePhaseVoltages = ["115", "200", "208", "230"]
    public static let threePhaseVoltages = ["115", "200", "208", "230", "460", "575"]

    /// NEC Table 430.248 — single-phase AC motors.
    public static let table430_248: [MotorFLARow] = [
        MotorFLARow(horsepower: "1/6", amps: ["115": 4.4, "200": 2.5, "208": 2.4, "230": 2.2]),
        MotorFLARow(horsepower: "1/4", amps: ["115": 5.8, "200": 3.3, "208": 3.2, "230": 2.9]),
        MotorFLARow(horsepower: "1/3", amps: ["115": 7.2, "200": 4.1, "208": 4.0, "230": 3.6]),
        MotorFLARow(horsepower: "1/2", amps: ["115": 9.8, "200": 5.6, "208": 5.4, "230": 4.9]),
        MotorFLARow(horsepower: "3/4", amps: ["115": 13.8, "200": 7.9, "208": 7.6, "230": 6.9]),
        MotorFLARow(horsepower: "1", amps: ["115": 16, "200": 9.2, "208": 8.8, "230": 8.0]),
        MotorFLARow(horsepower: "1-1/2", amps: ["115": 20, "200": 11.5, "208": 11, "230": 10]),
        MotorFLARow(horsepower: "2", amps: ["115": 24, "200": 13.8, "208": 13.2, "230": 12]),
        MotorFLARow(horsepower: "3", amps: ["115": 34, "200": 19.6, "208": 18.7, "230": 17]),
        MotorFLARow(horsepower: "5", amps: ["115": 56, "200": 32.2, "208": 30.8, "230": 28]),
        MotorFLARow(horsepower: "7-1/2", amps: ["115": 80, "200": 46, "208": 44, "230": 40]),
        MotorFLARow(horsepower: "10", amps: ["115": 100, "200": 57.5, "208": 55, "230": 50]),
    ]

    /// NEC Table 430.250 — three-phase squirrel-cage and wound-rotor.
    public static let table430_250: [MotorFLARow] = [
        MotorFLARow(horsepower: "1/2", amps: ["115": 4.4, "200": 2.5, "208": 2.4, "230": 2.2, "460": 1.1, "575": 0.9]),
        MotorFLARow(horsepower: "3/4", amps: ["115": 6.4, "200": 3.7, "208": 3.5, "230": 3.2, "460": 1.6, "575": 1.3]),
        MotorFLARow(horsepower: "1", amps: ["115": 8.4, "200": 4.8, "208": 4.6, "230": 4.2, "460": 2.1, "575": 1.7]),
        MotorFLARow(horsepower: "1-1/2", amps: ["115": 12, "200": 6.9, "208": 6.6, "230": 6.0, "460": 3.0, "575": 2.4]),
        MotorFLARow(horsepower: "2", amps: ["115": 13.6, "200": 7.8, "208": 7.5, "230": 6.8, "460": 3.4, "575": 2.7]),
        MotorFLARow(horsepower: "3", amps: ["115": nil, "200": 11, "208": 10.6, "230": 9.6, "460": 4.8, "575": 3.9]),
        MotorFLARow(horsepower: "5", amps: ["115": nil, "200": 17.5, "208": 16.7, "230": 15.2, "460": 7.6, "575": 6.1]),
        MotorFLARow(horsepower: "7-1/2", amps: ["115": nil, "200": 25.3, "208": 24.2, "230": 22, "460": 11, "575": 9.0]),
        MotorFLARow(horsepower: "10", amps: ["115": nil, "200": 32.2, "208": 30.8, "230": 28, "460": 14, "575": 11]),
        MotorFLARow(horsepower: "15", amps: ["115": nil, "200": 48.3, "208": 46.2, "230": 42, "460": 21, "575": 17]),
        MotorFLARow(horsepower: "20", amps: ["115": nil, "200": 62.1, "208": 59.4, "230": 54, "460": 27, "575": 22]),
        MotorFLARow(horsepower: "25", amps: ["115": nil, "200": 78.2, "208": 74.8, "230": 68, "460": 34, "575": 27]),
        MotorFLARow(horsepower: "30", amps: ["115": nil, "200": 92, "208": 88, "230": 80, "460": 40, "575": 32]),
        MotorFLARow(horsepower: "40", amps: ["115": nil, "200": 120, "208": 114, "230": 104, "460": 52, "575": 41]),
        MotorFLARow(horsepower: "50", amps: ["115": nil, "200": 150, "208": 143, "230": 130, "460": 65, "575": 52]),
        MotorFLARow(horsepower: "60", amps: ["115": nil, "200": 177, "208": 169, "230": 154, "460": 77, "575": 62]),
        MotorFLARow(horsepower: "75", amps: ["115": nil, "200": 221, "208": 211, "230": 192, "460": 96, "575": 77]),
        MotorFLARow(horsepower: "100", amps: ["115": nil, "200": 285, "208": 273, "230": 248, "460": 124, "575": 99]),
        MotorFLARow(horsepower: "125", amps: ["115": nil, "200": 359, "208": 343, "230": 312, "460": 156, "575": 125]),
        MotorFLARow(horsepower: "150", amps: ["115": nil, "200": 414, "208": 396, "230": 360, "460": 180, "575": 144]),
        MotorFLARow(horsepower: "200", amps: ["115": nil, "200": 552, "208": 528, "230": 480, "460": 240, "575": 192]),
        MotorFLARow(horsepower: "250", amps: ["115": nil, "200": nil, "208": nil, "230": nil, "460": 302, "575": 242]),
        MotorFLARow(horsepower: "300", amps: ["115": nil, "200": nil, "208": nil, "230": nil, "460": 361, "575": 289]),
        MotorFLARow(horsepower: "350", amps: ["115": nil, "200": nil, "208": nil, "230": nil, "460": 414, "575": 336]),
        MotorFLARow(horsepower: "400", amps: ["115": nil, "200": nil, "208": nil, "230": nil, "460": 477, "575": 382]),
        MotorFLARow(horsepower: "450", amps: ["115": nil, "200": nil, "208": nil, "230": nil, "460": 515, "575": 412]),
        MotorFLARow(horsepower: "500", amps: ["115": nil, "200": nil, "208": nil, "230": nil, "460": 590, "575": 472]),
    ]

    /// Map a system voltage to the NEC table column, or nil when the voltage is not covered.
    ///
    /// Tables 430.248 and 430.250 list currents for motors rated 115, 200, 208, 230, 460 and 575 V
    /// and are used for systems of 110–120, 220–240, 440–480 and 550–600 V (NEC 430.250 note),
    /// so 480 V uses the 460 V column. Voltages between those bands (for example 380/400 V, 277 V)
    /// are not in the tables and return nil instead of silently using a different column.
    public static func tableVoltage(forSystemVolts volts: Double, threePhase: Bool) -> String? {
        guard volts.isFinite else { return nil }
        // Half-open bands so no finite voltage falls into a gap (e.g. 204.995 V).
        // Every band stays inside `MotorNameplate.analyze`'s 0.95...1.06 ratio guard.
        let bands: [(Range<Double>, String)] = [
            (110..<120.0.nextUp, "115"),
            (190..<205, "200"),
            (205..<220, "208"),
            (220..<240.0.nextUp, "230"),
            (440..<480.0.nextUp, "460"),
            (550..<600.0.nextUp, "575"),
        ]
        guard let column = bands.first(where: { $0.0.contains(volts) })?.1 else { return nil }
        let allowed = threePhase ? threePhaseVoltages : singlePhaseVoltages
        return allowed.contains(column) ? column : nil
    }

    public static func lookup(horsepower: String, voltageColumn: String, threePhase: Bool) -> Double? {
        let table = threePhase ? table430_250 : table430_248
        return table.first(where: { $0.horsepower == horsepower })?.amps(at: voltageColumn)
    }

    /// Conductor minimum = 125 % of table FLA (NEC 430.22).
    public static func conductorAmps(fla: Double) -> Double { fla * 1.25 }

    /// Parse a table or nameplate HP token (`7-1/2`, `1/2`, `10`, `7.5`).
    public static func horsepowerValue(_ token: String) -> Double? {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: "")
        guard !trimmed.isEmpty else { return nil }

        if let direct = Double(trimmed), direct > 0, direct.isFinite {
            return direct
        }

        let compact = trimmed.replacingOccurrences(of: " ", with: "")
        if let mixed = compact.range(of: "-") {
            let whole = Double(compact[..<mixed.lowerBound])
            let frac = fractionValue(String(compact[mixed.upperBound...]))
            if let whole, let frac { return whole + frac }
        }
        return fractionValue(compact)
    }

    /// Closest listed HP row for seeding Motor FLA from a reviewed nameplate.
    public static func nearestListedHorsepower(value: Double, threePhase: Bool) -> String? {
        guard value > 0, value.isFinite else { return nil }
        let table = threePhase ? table430_250 : table430_248
        return table.min { lhs, rhs in
            let a = horsepowerValue(lhs.horsepower) ?? .infinity
            let b = horsepowerValue(rhs.horsepower) ?? .infinity
            return abs(a - value) < abs(b - value)
        }?.horsepower
    }

    private static func fractionValue(_ token: String) -> Double? {
        let parts = token.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2,
              let num = Double(parts[0]),
              let den = Double(parts[1]),
              den != 0
        else { return nil }
        let value = num / den
        return value > 0 && value.isFinite ? value : nil
    }
}

/// Readout for the Motor FLA table card. This is NEC table current, not nameplate amps.
public struct TableFLAPlate: Equatable, Sendable {
    public var horsepower: String
    public var columnVolts: String
    public var systemVolts: Double?
    public var threePhase: Bool
    public var tableAmps: Double

    /// Nameplate current stays on Motor Nameplate. This card does not carry it.
    public static let nameplateRedirect = "Nameplate FLA is on Motor Nameplate, not this card."

    public init?(
        horsepower: String,
        columnVolts: String,
        systemVolts: Double?,
        threePhase: Bool,
        tableAmps: Double
    ) {
        let hp = horsepower.trimmingCharacters(in: .whitespacesAndNewlines)
        let column = columnVolts.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !hp.isEmpty,
              let columnValue = Double(column), columnValue.isFinite, columnValue > 0,
              tableAmps.isFinite, tableAmps > 0
        else { return nil }
        self.horsepower = hp
        self.columnVolts = column
        if let systemVolts, systemVolts.isFinite, systemVolts > 0 {
            self.systemVolts = systemVolts
        } else {
            self.systemVolts = nil
        }
        self.threePhase = threePhase
        self.tableAmps = tableAmps
    }

    public var article: String { threePhase ? "430.250" : "430.248" }
    public var conductorAmps: Double { MotorFLA.conductorAmps(fla: tableAmps) }

    public var horsepowerLabel: String { "\(horsepower) HP" }
    public var voltageLabel: String { "\(columnVolts) V" }
    public var phaseLabel: String { threePhase ? "3 phase" : "1 phase" }
    public var tableFLALabel: String { Self.amps(tableAmps) }
    public var conductorLabel: String { Self.amps(conductorAmps) }

    /// Present when the job voltage is not the table column, as with 480 V on the 460 V column.
    public var columnNote: String? {
        guard let systemVolts,
              let column = Double(columnVolts),
              abs(systemVolts - column) >= 0.5
        else { return nil }
        return "\(Self.volts(systemVolts)) system uses the \(voltageLabel) column."
    }

    /// VoiceOver. Each clause leads with the number and its unit. The nameplate redirect is last.
    public var announcement: String {
        var clauses = [
            "\(tableFLALabel) table FLA",
            "\(conductorLabel) conductor minimum, 125% of table FLA",
            horsepowerLabel,
            "\(voltageLabel) table column",
        ]
        if let columnNote {
            clauses.append(columnNote.trimmingCharacters(in: CharacterSet(charactersIn: ".")))
        }
        clauses.append(phaseLabel)
        clauses.append("Table \(article)")
        return clauses.joined(separator: ". ") + ". " + Self.nameplateRedirect
    }

    /// Same rounding as the Toolbox amp readout for values in the motor tables.
    private static func amps(_ value: Double) -> String { quantity(value, unit: "A") }
    private static func volts(_ value: Double) -> String { quantity(value, unit: "V") }

    private static func quantity(_ value: Double, unit: String) -> String {
        guard value.isFinite else { return "—" }
        let magnitude = abs(value)
        if magnitude == 0 { return "0 \(unit)" }
        let decade = floor(log10(magnitude) / 3) * 3
        let clamped = min(12.0, max(-12.0, decade))
        let scaled = magnitude / pow(10, clamped)
        let prefix: String
        switch Int(clamped) {
        case 3: prefix = "k"
        case 0: prefix = ""
        case -3: prefix = "m"
        default: prefix = ""
        }
        let digits = scaled >= 100 ? 0 : (scaled >= 10 ? 1 : 2)
        let signed = value < 0 ? -scaled : scaled
        let body = trim(signed, digits: digits)
        return prefix.isEmpty ? "\(body) \(unit)" : "\(body) \(prefix)\(unit)"
    }

    private static func trim(_ value: Double, digits: Int) -> String {
        var text = String(format: "%.\(digits)f", locale: Locale(identifier: "en_US_POSIX"), value)
        if text.contains(".") {
            while text.hasSuffix("0") { text.removeLast() }
            if text.hasSuffix(".") { text.removeLast() }
        }
        return text
    }
}
